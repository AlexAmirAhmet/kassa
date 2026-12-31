import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'sync.dart';

/// Данные кассы: в телефоне (JSON-файл) и на сервере (синхронизация).
class Store extends ChangeNotifier {
  AppData data = AppData();
  SyncState sync = SyncState();
  late Directory dir;
  bool loaded = false;
  bool syncing = false;
  int _syncStart = 0;
  bool? online; // null — ещё не проверяли
  String syncError = '';
  Timer? _timer, _debounce;
  final _gen = <String, int>{};

  File get _file => File('${dir.path}/kassa.json');
  File get _syncFile => File('${dir.path}/sync.json');
  Directory get photos => Directory('${dir.path}/photos');
  Directory get voice => Directory('${dir.path}/voice');
  bool get loggedIn => sync.token != null;

  /// Демо-режим: копия текущего положения дел, всё можно, ничего не уходит в учёт и не сохраняется.
  bool demo = false;
  String? _demoData;
  Set<String> _demoDirty = {}, _demoPhotos = {};

  /// Режим проверки: попытка что-то записать — окно «Это не ваша территория» (ставит интерфейс).
  static void Function()? onGuard;

  /// Тренажёр: после каждой записи в демо (commit или ответ «сервера» демо-комнаты).
  static void Function(String ev)? onDemoWrite;
  void touch() => notifyListeners();

  /// Режим проверки остановил запись: форма не закрывается и не пишет «Записано», окно «Это не ваша территория» ждёт «Понятно».
  bool _blocked = false;
  Future<void> _commitW() async {
    _blocked = false;
    await commit();
    if (_blocked) throw const Blocked();
  }

  void enterDemo() {
    if (demo) return;
    _demoData = jsonEncode(data.toJson());
    _demoDirty = {...sync.dirty};
    _demoPhotos = {...sync.photosUp};
    demo = true;
    apiDemo = true;
    apiDemoAnswer = _demoAnswer;
    notifyListeners();
  }

  /// Ответы «сервера» внутри демо-комнаты: всё только в телефоне, на сервер ничего не уходит.
  bool _demoMcpOn = true;
  Future<Map<String, dynamic>> _demoAnswer(String path, Map<String, dynamic> b) async {
    final r = await _demoAns(path, b);
    onDemoWrite?.call(path);
    return r;
  }

  Future<Map<String, dynamic>> _demoAns(String path, Map<String, dynamic> b) async {
    final id = 'demo${now()}';
    switch (path) {
      case '/api/invite':
        if (b['revoke'] == true) return {'ok': true};
        return {'login': (b['login'] ?? 'demo').toString().isEmpty ? 'demo' : b['login'], 'invite': 'DEMO-0000', 'exp': now() + 48 * 3600 * 1000};
      case '/api/adduser':
        return {'login': b['login'] ?? 'demo', 'code': '000000'};
      case '/api/xls/make':
        final s0 = (b['s'] as num).toInt(), e0 = (b['e'] as num).toInt();
        data.xls.add(Xls(id: id, kind: 'r', label: 'Демо-выгрузка', s: s0, e: e0, st: 'ok', t: now(), at: now()));
        notifyListeners();
        return {'id': id};
      case '/api/arch/put':
        data.arch.add(Arch(id: id, label: (b['label'] ?? '').toString(), name: (b['name'] ?? '').toString(), by: me, t: now()));
        notifyListeners();
        return {'id': id};
      case '/api/arch/del':
        data.arch.removeWhere((e) => e.id == b['id']);
        notifyListeners();
        return {'ok': true};
      case '/api/reset':
        data.ops.clear();
        data.rc.clear();
        data.tickets.clear();
        data.reports.clear();
        data.xls.clear();
        notifyListeners();
        return {'ok': true};
      case '/api/mcp':
        if (b.containsKey('on')) _demoMcpOn = b['on'] == true;
        return {'ready': true, 'on': _demoMcpOn, 'url': 'демо', 'last': 0};
      case '/api/crash':
      case '/api/push/reg':
        return {'ok': true};
    }
    throw ApiException(403, 'В демо это действие не выполняется');
  }

  Future<void> exitDemo() async {
    if (!demo) return;
    try {
      data = AppData.fromJson(jsonDecode(_demoData!) as Map);
    } catch (_) {
      await _reloadData();
    }
    sync
      ..dirty = _demoDirty
      ..photosUp = _demoPhotos;
    _gen.clear();
    _demoData = null;
    demo = false;
    apiDemo = false;
    notifyListeners();
    await syncNow(); // показать настоящее, включая записи других за это время
  }

  Future<void> _reloadData() async {
    data = AppData();
    if (await _file.exists()) {
      try {
        data = AppData.fromJson(jsonDecode(await _file.readAsString()) as Map);
      } catch (_) {}
    }
  }

  /// Передача должности: я передал (права на паузе) / я замещаю.
  bool get paused => loggedIn && data.handFrom != null && data.handFrom == (sync.person ?? me);
  bool get deputy => loggedIn && data.handTo != null && data.handTo == me;

  Future<void> handOver(String to, String? until, String note) async {
    data.hand = {'id': 'main', 'active': true, 'from': me, 'fromN': myName, 'to': to, 'toN': data.nm(to), 't0': now(), 'until': until, 'note': note.trim()};
    _mark('hand', 'main');
    await commit();
  }

  Future<void> handBack() async {
    final h = data.hand;
    if (h == null) return;
    data.hand = {...h, 'active': false, 't1': now()};
    _mark('hand', 'main');
    await commit();
  }

  /// Нужен ли вход по отпечатку (или PIN) при запуске.
  bool get needLock {
    final b = data.bio;
    if (b == 'off' || b == 'ask') return data.pin != null;
    if (serverConfigured && !loggedIn) return false;
    return true;
  }

  Future<void> setBio(String v) async {
    data.bio = v;
    await _save();
    notifyListeners();
  }

  /// Кто я и мои права. Без сервера телефон работает как терминал финансового менеджера.
  String get me => loggedIn ? (sync.as ?? sync.person ?? 'me') : 'me';
  bool get isAdmin => (sync.realRole ?? sync.role) == 'admin';
  bool get checking => sync.as != null;

  /// Роль по правам (на сервере решает она).
  String get role => loggedIn ? (sync.role ?? 'employee') : 'treasurer';
  bool get isTreasurer => role == 'treasurer';

  /// У финансового менеджера, CEO и администратора два пространства: своя роль и «Сотрудник».
  bool get hasSpaces => role != 'employee';
  bool get selfSpace => hasSpaces && sync.space == 'self';

  /// Какой интерфейс показывать сейчас.
  String get uiRole => selfSpace ? 'employee' : role;

  Future<void> setSpace(String s) async {
    sync.space = s;
    await _save();
    notifyListeners();
  }
  String get myName => data.nm(me);
  int now() => DateTime.now().millisecondsSinceEpoch;

  Future<void> load() async {
    dir = await getApplicationDocumentsDirectory();
    await loadXlsLong();
    if (await _file.exists()) {
      try {
        data = AppData.fromJson(jsonDecode(await _file.readAsString()) as Map);
      } catch (_) {
        await _file.copy('${dir.path}/kassa-broken-${DateTime.now().millisecondsSinceEpoch}.json');
        data = AppData();
      }
    }
    if (await _syncFile.exists()) {
      try {
        sync = SyncState.fromJson(jsonDecode(await _syncFile.readAsString()) as Map);
      } catch (_) {}
    }
    if (data.people.isEmpty) data.people = defaultPeople();
    loaded = true;
    apiDemoAnswer = _demoAnswer;
    cleanupClips();
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => syncNow());
    syncNow();
  }

  Future<void> _write(File f, Object json) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(f.path);
  }

  Future<void> _save() async {
    if (demo) return; // демо не сохраняется: при выходе стирается
    await _write(_file, data.toJson());
    await _write(_syncFile, sync.toJson());
  }

  Future<void> commit() async {
    if (demo) {
      notifyListeners();
      onDemoWrite?.call('commit');
      return;
    }
    if (checking && (sync.dirty.isNotEmpty || sync.photosUp.isNotEmpty)) {
      // Режим проверки — только просмотр: ничего не уходит, показываем как на сервере.
      _blocked = true;
      sync.dirty.clear();
      sync.photosUp.clear();
      _gen.clear();
      onGuard?.call();
      await viewAs(sync.as);
      return;
    }
    notifyListeners();
    await _save();
    if (loggedIn) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 800), syncNow);
    }
  }

  void _mark(String kind, String id) {
    final k = '$kind:$id';
    sync.dirty.add(k);
    _gen[k] = (_gen[k] ?? 0) + 1;
  }

  // ---------- PIN ----------
  static String hashPin(String pin) => sha256.convert(utf8.encode('kassa:$pin')).toString();
  bool checkPin(String pin) => data.pin == hashPin(pin);
  Future<void> setPin(String pin) async {
    data.pin = hashPin(pin);
    await commit();
  }

  Future<void> clearPin() async {
    data.pin = null;
    await commit();
  }

  // ---------- изменения ----------
  String newId() => 'o${DateTime.now().microsecondsSinceEpoch}';

  Future<void> addOp(Op o, {String? photoTmp}) async {
    o.rk ??= data.rates()['TMT']?.v; // курс момента записи (у сотрудника курсов нет — запомнит менеджер при подтверждении)
    await _attachPhoto(o, photoTmp);
    data.ops.add(o);
    _mark('op', o.id);
    await _commitW();
  }

  Future<void> _attachPhoto(Op o, String? photoTmp) async {
    if (photoTmp != null) {
      await photos.create(recursive: true);
      final dst = '${photos.path}/${o.id}.jpg';
      await File(photoTmp).copy(dst);
      if (await File(dst).length() > 350000) await shrinkPhoto(File(dst), side: 1280, quality: 60);
      o.photo = dst;
      if (loggedIn) sync.photosUp.add(o.id);
    }
  }

  // ---------- заявки ----------
  Future<void> confirmOp(Op o) async {
    o.rk ??= data.rates()['TMT']?.v;
    o.st = 'ok';
    o.q = null;
    o.log.add([now(), o.type == T.xfer ? '$myName: получил' : 'Подтвердил: $myName']);
    _mark('op', o.id);
    await commit();
  }

  /// Остаток сейфа сейчас. Менеджер, CEO и администратор видят все записи; сотруднику остаток присылает сервер,
  /// к нему добавляются свои записи, которые ещё не ушли на сервер.
  Map<String, double> safeNow() {
    if (role != 'employee' || data.sbal == null) return data.balance();
    final b = Map<String, double>.from(data.sbal!);
    for (final o in data.act) {
      if (o.lent || o.legacy || !sync.dirty.contains('op:${o.id}')) continue;
      for (final x in o.amt) {
        b[x.c] = (b[x.c] ?? 0) + x.a;
      }
    }
    return b;
  }

  /// Коллега подтверждает «Да, я дал» (сейф был закрыт, заняли у него).
  /// «Вернул сам» (сборка 42): займ у коллеги закрыт без сейфа — касса не меняется. Только финменеджер.
  Future<void> closeColLoan(Op o) async {
    if (!isTreasurer || !o.lent || o.clDone != null) return;
    o.clDone = now();
    o.log.add([now(), '$myName: долг коллеге вернули сами, касса не менялась']);
    _mark('op', o.id);
    await _commitW();
  }

  Future<void> lentAckOp(Op o) async {
    o.lentAck = true;
    o.log.add([now(), '$myName: да, я дал']);
    _mark('op', o.id);
    await commit();
  }

  Future<void> queryOp(Op o, String text) async {
    o.st = 'query';
    o.q = text;
    o.log.add([now(), 'На уточнении: $text']);
    _mark('op', o.id);
    await commit();
  }

  Future<void> fixOp(Op o, double v, String note) async {
    final useAmt = o.amt.isNotEmpty;
    final x = useAmt ? o.amt[0] : o.spent!;
    final old = x.a.abs();
    final nx = Amt(x.c, x.a < 0 ? -v : v);
    if (useAmt) {
      o.amt = [nx, ...o.amt.skip(1)];
    } else {
      o.spent = nx;
    }
    o.st = 'pend';
    o.q = null;
    o.log.add([now(), '${data.nm(o.who)}: исправил${old != v ? ', было ${money(old, x.c)}, стало ${money(v, x.c)}' : ''}${note.isNotEmpty ? ' — $note' : ''}']);
    _mark('op', o.id);
    await commit();
  }

  // ---------- обращения ----------
  Future<void> addTicket(String topic, String urg, String text) async {
    final t = Ticket(id: 't${DateTime.now().microsecondsSinceEpoch}', t: now(), who: me, topic: topic, urg: urg, text: text, log: [
      [now(), 'Отправлено администратору']
    ]);
    data.tickets.add(t);
    _mark('ticket', t.id);
    await commit();
  }

  Future<void> setTicket(Ticket t, String st, String reply) async {
    t.st = st;
    if (reply.isNotEmpty) t.reply = reply;
    t.log.add([now(), '$myName: ${st.toLowerCase()}${reply.isNotEmpty ? ' — $reply' : ''}']);
    _mark('ticket', t.id);
    await commit();
  }

  // ---------- отчёты CEO ----------
  Future<void> sendReport(String per, int s, int e, String c) async {
    final r = Report(id: 'r${DateTime.now().microsecondsSinceEpoch}', t: now(), per: per, s: s, e: e, c: c);
    data.reports.add(r);
    _mark('report', r.id);
    await commit();
  }

  Future<void> readReport(Report r) async {
    r.st = 'Прочитан';
    r.rt = now();
    _mark('report', r.id);
    await commit();
  }

  // ---------- люди ----------
  Future<void> approvePerson(Person p, bool ok) async {
    p.st = ok ? 'on' : 'rejected';
    _mark('person', p.id);
    await commit();
  }

  /// Лимит только в долларах; null — без лимита.
  Future<void> setLimit(Person p, double? usd) async {
    p.lim = usd == null ? null : {'USD': usd};
    _mark('person', p.id);
    await commit();
  }

  /// Оклад в месяц — задаёт CEO.
  /// Месячный лимит (ставит CEO): $ в месяц, с какого месяца (ГГГГММ), стартовый баланс $. null — убрать.
  Future<void> setMonthly(Person p, double? ml, int from, double start) async {
    p
      ..ml = ml
      ..mlFrom = ml == null ? null : from
      ..mlStart = ml == null ? 0 : start;
    _mark('person', p.id);
    await commit();
  }

  Future<void> setSalary(Person p, Amt? sal) async {
    p.sal = sal;
    _mark('person', p.id);
    await commit();
  }

  /// «Вернул остаток» по расходу компании: связанная запись «Положил».
  Future<Op> returnLeftover(Op o, double left) async {
    final ts = now();
    final r = Op(
      id: newId(),
      t: ts,
      by: me,
      who: o.who,
      type: T.put,
      amt: [Amt(o.amt.first.c, left)],
      note: 'Остаток по расходу',
      st: isTreasurer && !selfSpace ? (o.who == me ? 'self' : 'ok') : 'pend',
      src: 'Возврат',
      retOf: o.id,
      log: [
        [ts, 'Вернул остаток по расходу: $myName'],
      ],
    );
    data.ops.add(r);
    _mark('op', r.id);
    await _commitW();
    return r;
  }

  Future<void> editPerson(Person p, {String? name, String? pos, String? rights, String? st}) async {
    if (name != null && name.isNotEmpty) p.n = name;
    if (pos != null) p.r = pos;
    if (rights != null) p.rights = rights;
    if (st != null && p.st != 'wait') p.st = st;
    _mark('person', p.id);
    await commit();
  }

  /// «Связь»: администратор правит стартовый набор номеров (его видят все, пока не поменяют у себя),
  /// остальные — свою личную записную книжку (видна только им, хранится на сервере в их аккаунте).
  bool get editsStartSet => role == 'admin' && !checking;

  /// «Правила кассы»: прочитал.
  Future<void> ackRules() async {
    final p = data.person(me);
    if (p == null || demo) return;
    p.rulesAck = now();
    _mark('person', p.id);
    await commit();
  }

  Future<void> saveContacts(Person p, List<Contact> cn) async {
    p.cn = cn; // p может быть копией для экрана: обновляем и её
    if (editsStartSet) {
      final real = data.person(p.id) ?? p;
      real
        ..cn = cn
        ..cnT = now();
      _mark('person', real.id);
    } else {
      data.pcn[p.id] = cn;
      data.pcnT = now();
      _mark('pcn', me);
    }
    await commit();
  }

  /// Вернуть контакты человека к стартовому набору администратора.
  Future<void> resetContacts(Person p) async {
    data.pcn.remove(p.id);
    data.pcnT = now();
    _mark('pcn', me);
    final real = data.person(p.id);
    if (real != null) p.cn = real.cn;
    await commit();
  }

  // ---------- займ в кассу ----------
  /// Новый займ: деньги пришли в сейф, компания должна тому, кто дал.
  Future<Op> addLoan({required String lender, required String agreed, required Amt a, int? due, bool retAny = false, String note = '', String? photoTmp}) async {
    final ts = now();
    final o = Op(
      id: newId(),
      t: ts,
      by: me,
      who: me,
      type: T.loan,
      amt: [Amt(a.c, a.a.abs())],
      note: note,
      st: 'self',
      due: due,
      lender: lender,
      agreed: agreed.isEmpty ? null : agreed,
      retAny: retAny,
      log: [
        [ts, 'Записал: $myName'],
        [ts, 'Займ в кассу у $lender'],
      ],
    );
    await addOp(o, photoTmp: photoTmp);
    return o;
  }

  /// Возврат займа: сумма уходит из сейфа. В другой валюте — по курсу дня, в займе засчитывается leq.
  Future<Op> payLoan(Op loan, Amt a, {Amt? leq, String? minusWhy}) async {
    final ts = now();
    final o = Op(
      id: newId(),
      t: ts,
      by: me,
      who: me,
      type: T.lret,
      amt: [Amt(a.c, -a.a.abs())],
      st: 'self',
      loanOf: loan.id,
      leq: leq,
      minusWhy: minusWhy,
      log: [
        [ts, 'Записал: $myName'],
        [ts, 'Вернули по займу у ${data.lenderOf(loan)}'],
        if (minusWhy != null) [ts, 'Больше остатка: $minusWhy'],
      ],
    );
    await addOp(o);
    final left = data.loanLeft(loan);
    if (left <= 0.004) {
      loan.log.add([ts, 'Займ возвращён полностью: $myName']);
      _mark('op', loan.id);
      await _commitW();
    }
    return o;
  }

  /// Кто из CEO, менеджеров и администраторов сейчас на связи.
  Future<Set<String>> onlineNow() async {
    if (!loggedIn) return {};
    final j = await apiPost('/api/online', {}, token: sync.token, as: sync.as);
    return {for (final x in (j['on'] as List?) ?? []) x as String};
  }

  // ---------- диктофон ----------
  /// Перенести записи в папку приложения и привязать к операции (только этот телефон).
  Future<List<String>> _keepClips(String opId, List<String> tmp) async {
    await voice.create(recursive: true);
    final out = <String>[];
    for (var i = 0; i < tmp.length; i++) {
      final dst = '${voice.path}/${opId}_${DateTime.now().microsecondsSinceEpoch}_$i.m4a';
      await File(tmp[i]).copy(dst);
      out.add(dst);
    }
    return out;
  }

  /// «Не оформлено»: голос + сумма. Сразу уходит финменеджеру и меняет остаток.
  Future<void> addDraft(String type, Amt a, List<String> tmpClips) async {
    final t = now();
    final o = Op(id: newId(), t: t, by: me, who: me, type: type, amt: [a], st: 'draft', log: [
      [t, 'Голосовой черновик: записей ${tmpClips.length}'],
      [t, 'Отправлено: «не оформлено»']
    ]);
    if (type == T.take) {
      o.pur = 'цель не указана';
    } else {
      o.src = 'источник не указан';
    }
    data.clips[o.id] = await _keepClips(o.id, tmpClips);
    data.ops.add(o);
    _mark('op', o.id);
    await commit();
  }

  Future<void> addClips(Op o, List<String> tmpClips) async {
    data.clips[o.id] = [...(data.clips[o.id] ?? []), ...await _keepClips(o.id, tmpClips)];
    await commit();
  }

  /// Дооформить черновик: та же операция, теперь с целью, чеком и контекстом.
  Future<void> completeDraft(Op old, Op o, {String? photoTmp}) async {
    o
      ..id = old.id
      ..t = old.t
      ..log = [...old.log, [now(), 'Дооформил: $myName'], ...o.log.skip(1)];
    if (photoTmp != null) {
      await photos.create(recursive: true);
      final dst = '${photos.path}/${o.id}.jpg';
      await File(photoTmp).copy(dst);
      if (await File(dst).length() > 350000) await shrinkPhoto(File(dst), side: 1280, quality: 60);
      o.photo = dst;
      if (loggedIn) sync.photosUp.add(o.id);
    }
    final i = data.ops.indexWhere((x) => x.id == old.id);
    if (i >= 0) data.ops[i] = o;
    _mark('op', o.id);
    await commit();
  }

  /// Получатель подтверждает: «получил» (взяли для него).
  Future<void> ackOp(Op o) async {
    o.ack = true;
    o.log.add([now(), '$myName: получил']);
    _mark('op', o.id);
    await commit();
  }

  Future<void> remindOp(Op o) async {
    o.remind = true;
    o.log.add([now(), 'Напоминание от $myName: дооформить']);
    _mark('op', o.id);
    await commit();
  }

  /// Записи удаляются сами через 7 дней после утверждения (или отмены) операции.
  Future<void> cleanupClips() async {
    final limit = now() - 7 * 86400000;
    for (final id in data.clips.keys.toList()) {
      final o = data.ops.where((x) => x.id == id).firstOrNull;
      final done = o == null || o.st == 'ok' || o.st == 'self' || o.st == 'cancelled';
      final last = o == null || o.log.isEmpty ? 0 : (o.log.last[0] as num).toInt();
      if (done && last < limit) {
        for (final f in data.clips[id]!) {
          try {
            await File(f).delete();
          } catch (_) {}
        }
        data.clips.remove(id);
      }
    }
  }

  Future<void> deleteClips(String id) async {
    for (final f in data.clips[id] ?? <String>[]) {
      try {
        await File(f).delete();
      } catch (_) {}
    }
    data.clips.remove(id);
    await commit();
  }

  // ---------- отчёты Excel ----------
  Map<String, dynamic> get auto => Map<String, dynamic>.from((data.cfg['auto'] as Map?) ?? {'w': true, 'm': true, 'q': true, 'y': true, 'cn': 10, 'ct': '09:00'});

  Future<void> setAuto(Map<String, dynamic> a) async {
    data.cfg['auto'] = a;
    _mark('cfg', 'main');
    await commit();
  }

  Future<void> approveXls(Xls x) async {
    x.st = 'ok';
    x.at = now();
    _mark('xls', x.id);
    await commit();
    await syncNow(); // сервер сразу собирает файл
  }

  /// Разовая выгрузка за любые даты: сервер собирает Excel сразу.
  Future<String> makeXls(int s, int e) async {
    final j = await apiPost('/api/xls/make', {'s': s, 'e': e}, token: sync.token, as: sync.as);
    await syncNow();
    return j['id'] as String;
  }

  /// Скачать файл отчёта во временную папку: (путь, имя файла).
  /// Длинный текст в Excel (сборка 42): 'wrap' — в ячейке (по умолчанию), 'link' — ссылкой на лист «Комментарии».
  String xlsLong = 'wrap';
  File get _xlsLongFile => File('${dir.path}/xls_long.txt');
  Future<void> setXlsLong(String v) async {
    xlsLong = v == 'link' ? 'link' : 'wrap';
    notifyListeners();
    try {
      await _xlsLongFile.writeAsString(xlsLong);
    } catch (_) {}
  }

  Future<void> loadXlsLong() async {
    try {
      if (await _xlsLongFile.exists() && (await _xlsLongFile.readAsString()).trim() == 'link') xlsLong = 'link';
    } catch (_) {}
  }

  Future<(String, String)> fetchXls(String id) async {
    final j = await apiPost('/api/xls/get', {'id': id, 'long': xlsLong}, token: sync.token, as: sync.as);
    final name = (j['name'] as String?) ?? 'Vault.xlsx';
    final d = Directory('${dir.path}/xlsx');
    await d.create(recursive: true);
    final f = File('${d.path}/$name');
    await f.writeAsBytes(base64Decode(j['data'] as String), flush: true);
    return (f.path, name);
  }

  // ---------- архив до Vault ----------
  Future<void> archPut(String name, String label, List<int> bytes) async {
    await apiPost('/api/arch/put', {'name': name, 'label': label, 'data': base64Encode(bytes)}, token: sync.token, as: sync.as);
    await syncNow();
  }

  Future<(String, String)> archGet(Arch a) async {
    final j = await apiPost('/api/arch/get', {'id': a.id}, token: sync.token, as: sync.as);
    final d = Directory('${dir.path}/archive');
    await d.create(recursive: true);
    final f = File('${d.path}/${a.name.replaceAll('/', '_')}');
    await f.writeAsBytes(base64Decode(j['data'] as String), flush: true);
    return (f.path, a.name);
  }

  Future<void> archDel(Arch a) async {
    await apiPost('/api/arch/del', {'id': a.id}, token: sync.token, as: sync.as);
    data.arch.removeWhere((e) => e.id == a.id);
    await syncNow();
    notifyListeners();
  }

  // ---------- приглашения ----------
  bool get ceoApprove => data.cfg['ceoApprove'] == true;

  Future<void> setCeoApprove(bool v) async {
    data.cfg['ceoApprove'] = v;
    _mark('cfg', 'main');
    await commit();
  }

  /// Администратор: одноразовый код приглашения на 48 ч → (логин, код).
  Future<(String, String)> invite(Person p, String login) async {
    final j = await apiPost('/api/invite', {'person': p.id, 'login': login}, token: sync.token);
    return (j['login'] as String, j['invite'] as String);
  }

  Future<void> revokeInvite(Person p) => apiPost('/api/invite', {'person': p.id, 'revoke': true}, token: sync.token);

  /// Вход по приглашению: свой новый 6-значный код.
  Future<String?> loginInvite(String code, String pin) async {
    try {
      final j = await apiPost('/api/invite/use', {'invite': code, 'pin': pin});
      await _afterLogin(j);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Нет связи с сервером';
    }
  }

  /// Ручной курс к доллару (если обменов этой валюты не было). null — убрать.
  Future<void> setManualRate(String c, double? v) async {
    final r = Map<String, dynamic>.from((data.cfg['rates'] as Map?) ?? {});
    if (v == null) {
      r.remove(c);
    } else {
      final old = r[c] is Map ? r[c] as Map : null;
      r[c] = {'v': v, 't': now(), 'by': myName, if (old != null) 'pv': old['v'], if (old != null) 'pt': old['t'], if (old != null) 'pb': old['by']};
      if (c == 'TMT') {
        // история курса дня: последние 200 записей
        final log = [...((data.cfg['rateLog'] as List?) ?? []), {'t': now(), 'v': v, 'by': myName}];
        data.cfg['rateLog'] = log.length > 200 ? log.sublist(log.length - 200) : log;
      }
    }
    data.cfg['rates'] = r;
    _mark('cfg', 'main');
    await commit();
  }

  /// Зимняя тема (сборка 43, демо «Тишина и иней» утверждено 31.12): включает администратор, видят все.
  Map<String, dynamic> get snow => data.cfg['snow'] is Map ? Map<String, dynamic>.from(data.cfg['snow'] as Map) : const {};
  Future<void> setSnow({bool? on, int? sp, int? n, int? br, bool save = true}) async {
    final o = snow;
    data.cfg['snow'] = {
      'on': on ?? (o['on'] == true),
      'sp': (sp ?? (o['sp'] as num?)?.toInt() ?? 70).clamp(20, 250),
      'n': (n ?? (o['n'] as num?)?.toInt() ?? 40).clamp(10, 200),
      'br': (br ?? (o['br'] as num?)?.toInt() ?? 100).clamp(10, 100),
      'by': myName,
      't': now(),
    };
    if (!save) {
      notifyListeners();
      return;
    }
    _mark('cfg', 'main');
    await _commitW();
  }

  /// Частота обновлений (администратор): через сколько дней остальным приходит новая сборка; «сейчас» — всем сразу.
  Future<void> setUpdFreq(int days, {bool? now}) async {
    final old = data.cfg['upd'] is Map ? Map<String, dynamic>.from(data.cfg['upd'] as Map) : <String, dynamic>{};
    data.cfg['upd'] = {
      'd': days.clamp(0, 60),
      if (now == true) 'now': this.now() else if (now == null && old['now'] != null) 'now': old['now'],
      'by': myName,
      't': this.now(),
    };
    _mark('cfg', 'main');
    await _commitW();
  }

  /// Учётный курс для расчётной суммы — задаёт CEO.
  Future<void> setAcctRate(double? v) async {
    final old = data.cfg['acct'] is Map ? data.cfg['acct'] as Map : null;
    if (v == null) {
      data.cfg.remove('acct');
    } else {
      data.cfg['acct'] = {'v': v, 't': now(), 'by': myName, if (old != null) 'pv': old['v'], if (old != null) 'pt': old['t']};
    }
    _mark('cfg', 'main');
    await commit();
  }

  /// Сброс учёта на сервере (только администратор, слово СБРОС). Сервер сам делает копию.
  Future<String?> serverReset(String word) async {
    try {
      await apiPost('/api/reset', {'word': word}, token: sync.token);
      await syncNow();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Нет связи с сервером';
    }
  }

  /// Копия всей базы с сервера для телефона администратора: (имя файла, байты).
  Future<(String, List<int>)> backupGet() async {
    final j = await apiPost('/api/backup/get', {}, token: sync.token);
    return (j['name'] as String, base64Decode(j['data'] as String));
  }

  /// Текст падения приложения — на сервер (для коннектора Claude).
  Future<bool> sendCrash(String text, String build) async {
    if (!loggedIn || checking) return false;
    try {
      await apiPost('/api/crash', {'text': text, 'build': build}, token: sync.token);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Коннектор для Claude: состояние и выключатель (администратор).
  Future<Map<String, dynamic>> mcp([bool? on]) => apiPost('/api/mcp', {if (on != null) 'on': on}, token: sync.token);

  /// Адрес телефона для уведомлений (только своё, не в режиме проверки и не в демо).
  Future<void> pushReg(String token, String lang) async {
    if (!loggedIn || checking || demo) return;
    try {
      await apiPost('/api/push/reg', {'token': token, 'lang': lang}, token: sync.token);
    } catch (_) {}
  }

  /// Администратор выдаёт вход: сервер возвращает код один раз.
  Future<Map<String, dynamic>> createLogin(String person, String login) =>
      apiPost('/api/adduser', {'person': person, 'login': login}, token: sync.token, as: sync.as);

  Future<List<Map<String, dynamic>>> serverUsers() async {
    final j = await apiPost('/api/users', {}, token: sync.token, as: sync.as);
    return ((j['users'] as List?) ?? []).cast<Map<String, dynamic>>();
  }

  /// Фото чека с сервера, если на этом телефоне его нет.
  Future<String?> fetchPhoto(Op o) async {
    final dst = File('${photos.path}/${o.id}.jpg');
    if (await dst.exists()) return dst.path;
    if (!loggedIn) return null;
    final j = await apiPost('/api/photo/get', {'id': o.id}, token: sync.token, as: sync.as);
    await photos.create(recursive: true);
    await dst.writeAsBytes(base64Decode(j['data'] as String), flush: true);
    o.photo = dst.path;
    await _write(_file, data.toJson());
    notifyListeners();
    return dst.path;
  }

  Future<void> cancelOp(Op o, String reason) async {
    o.st = 'cancelled';
    o.log.add([DateTime.now().millisecondsSinceEpoch, 'Отменил $myName: $reason']);
    _mark('op', o.id);
    await commit();
  }

  /// Автор сам отменяет свою заявку, пока её не подтвердили. Остаётся в журнале.
  bool canCancelMine(Op o) => (o.who == me || o.via == me) && (o.st == 'pend' || o.st == 'query' || o.st == 'draft') && !(isTreasurer && !selfSpace);

  Future<void> cancelMine(Op o, String reason) async {
    o
      ..st = 'cancelled'
      ..why = reason;
    o.log.add([now(), 'Отменил автор ($myName): $reason']);
    _mark('op', o.id);
    await commit();
  }

  // ---------- исправление подтверждённого (сторно) ----------
  /// Финменеджер может исправить эту подтверждённую запись.
  bool canFix(Op o) => isTreasurer && !selfSpace && o.done && o.type != T.open && o.rev == null && o.fixedBy == null;

  /// Автор может попросить исправить свою подтверждённую запись.
  bool canAskFix(Op o) => loggedIn && (o.who == me || o.via == me) && o.done && o.type != T.open && o.rev == null && o.fixedBy == null && o.fixReq == null && !isTreasurer;

  Future<void> askFix(Op o, String why) async {
    o.fixReq = why;
    o.log.add([now(), '$myName просит исправить: $why']);
    _mark('op', o.id);
    await commit();
  }

  /// Сторно исходной записи и (если есть) исправленная запись. Без новой — «операции не было».
  Future<void> fixDone(Op orig, Op? nw, String why, {String? photoTmp}) async {
    final ts = now();
    if (nw != null) await _attachPhoto(nw, photoTmp);
    final ceo = data.inReport(orig.t) || (nw != null && data.inReport(nw.t));
    Amt? neg(Amt? x) => x == null ? null : Amt(x.c, -x.a);
    final s = Op(
      id: '${newId()}s',
      t: orig.t,
      by: me,
      who: orig.who,
      type: orig.type,
      amt: [for (final x in orig.amt) Amt(x.c, -x.a)],
      note: 'Сторно',
      st: ceo ? 'fixwait' : 'ok',
      pur: orig.pur,
      src: orig.src,
      dirn: orig.dirn,
      dealer: orig.dealer,
      dir: orig.dir,
      kind: orig.kind,
      month: orig.month,
      pay: orig.pay,
      spent: neg(orig.spent),
      pa: neg(orig.pa),
      ceoDebt: orig.ceoDebt,
      via: orig.via,
      ack: orig.ack,
      legacy: orig.legacy,
      lender: orig.lender,
      agreed: orig.agreed,
      loanOf: orig.loanOf,
      leq: neg(orig.leq),
      lentBy: orig.lentBy,
      lentAck: orig.lentAck,
      rev: orig.id,
      fixWhy: why,
      want: ceo ? 'ok' : null,
      log: [
        [ts, 'Сторно записал: $myName — $why'],
        if (ceo) [ts, 'Запись уже в отчёте: ждёт «да» CEO'],
      ],
    );
    if (nw != null) {
      nw
        ..fixOf = orig.id
        ..fixWhy = why
        ..legacy = orig.legacy;
      if (ceo) {
        nw.want = nw.st;
        nw.st = 'fixwait';
        nw.log.add([ts, 'Запись уже в отчёте: ждёт «да» CEO']);
      }
      data.ops.add(nw);
      _mark('op', nw.id);
    }
    data.ops.add(s);
    _mark('op', s.id);
    orig
      ..fixedBy = nw?.id ?? s.id
      ..fixReq = null;
    orig.log.add([ts, nw == null ? 'Операции не было — сторно ($myName): $why' : 'Исправлено ($myName): $why']);
    _mark('op', orig.id);
    await _commitW();
  }

  /// Пара записей исправления: сторно и новая (если есть).
  List<Op> fixPair(Op o) {
    final id = o.fixOf ?? o.rev ?? o.id;
    return data.ops.where((x) => x.rev == id || x.fixOf == id).toList();
  }

  /// CEO: «да» или «нет» исправлению после отчёта. Сервер сам меняет вторую запись и пересобирает Excel.
  Future<void> decideFix(Op o, bool yes) async {
    final ts = now();
    final id = o.fixOf ?? o.rev!;
    for (final x in fixPair(o).where((x) => x.st == 'fixwait')) {
      x.st = yes ? (x.want ?? 'ok') : 'cancelled';
      x.want = null;
      x.log.add([ts, yes ? 'CEO утвердил исправление: $myName' : 'CEO отклонил исправление: $myName']);
    }
    if (!yes) {
      final orig = data.op(id);
      if (orig != null) {
        orig.fixedBy = null;
        orig.log.add([ts, 'Исправление отклонено CEO']);
      }
    }
    _mark('op', o.id);
    await commit();
  }

  Future<void> addRecount(Map<String, double> fact) async {
    final r = Recount(DateTime.now().millisecondsSinceEpoch, fact, data.balance());
    data.rc.add(r);
    _mark('recount', r.id);
    await commit();
  }

  /// Начальный остаток. Если операции уже записаны, пересчёт сделан после них:
  /// стартовый остаток = пересчитано − уже записанное, и ставится раньше первой операции.
  static String _dd(int t) {
    final d = DateTime.fromMillisecondsSinceEpoch(t);
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  Future<void> start(Map<String, double> fact) async {
    final nowT = now();
    final cur = data.balance();
    final first = data.act.where((o) => o.type != T.open).fold<int?>(null, (m, o) => m == null || o.t < m ? o.t : m);
    final t = first == null ? nowT : first - 60000;
    final amt = <Amt>[];
    for (final c in {...fact.keys, ...cur.keys}) {
      final v = (fact[c] ?? 0) - (cur[c] ?? 0);
      if (v.abs() > 0.004) amt.add(Amt(c, v));
    }
    final o = Op(
      id: newId(),
      t: t,
      by: me,
      who: me,
      type: T.open,
      amt: amt,
      note: first == null ? 'После пересчёта сейфа' : 'По пересчёту ${_dd(nowT)} с учётом уже записанных операций',
      log: [
        [nowT, 'Записал: $myName']
      ],
    );
    final r = Recount(nowT, fact, Map.of(fact));
    data.ops.add(o);
    data.rc.add(r);
    _mark('op', o.id);
    _mark('recount', r.id);
    await commit();
  }

  Future<void> addPerson(String n, String r, {String rights = 'employee'}) async {
    final p = Person(id: 'u${DateTime.now().millisecondsSinceEpoch}', n: n, r: r, st: loggedIn ? 'wait' : 'on', rights: rights);
    data.people.add(p);
    _mark('person', p.id);
    await commit();
  }

  Future<void> setPersonSt(Person p, String st) async {
    p.st = st;
    _mark('person', p.id);
    await commit();
  }

  /// Сброс тестовых данных в телефоне. С сервером — только командой на сервере.
  Future<bool> resetTest() async {
    if (loggedIn) return false;
    data.ops.clear();
    data.rc.clear();
    sync.dirty.clear();
    if (await photos.exists()) await photos.delete(recursive: true);
    await commit();
    return true;
  }

  // ---------- сервер ----------
  Future<void> login(String login, String pin) async {
    final j = await apiPost('/api/login', {'login': login.trim().toLowerCase(), 'pin': pin.trim()});
    await _afterLogin(j);
  }

  Future<void> _afterLogin(Map j) async {
    final u = j['user'] as Map;
    final newLogin = u['login'] as String?;
    if (sync.lastLogin != null && sync.lastLogin != newLogin) {
      // На этом телефоне работал другой человек: его данные не показываем.
      data.ops.clear();
      data.rc.clear();
      data.tickets.clear();
      data.reports.clear();
      data.people = defaultPeople();
      data.cfg = {};
      data.xls.clear();
      data.arch.clear();
      data.pcn = {};
      data.pcnT = 0;
      data.hand = null;
      data.bio = null;
      sync.dirty.clear();
      sync.photosUp.clear();
      _gen.clear();
      if (await photos.exists()) await photos.delete(recursive: true);
    }
    // Отпечаток — по желанию: после входа спросим один раз.
    if (data.bio == null || data.bio == 'ask') data.bio = 'ask';
    sync
      ..lastLogin = newLogin
      ..as = null
      ..realRole = u['role'] as String?
      ..person = u['person'] as String?
      ..token = j['token'] as String
      ..login = u['login'] as String?
      ..name = u['name'] as String?
      ..role = u['role'] as String?
      ..epoch = null
      ..seq = 0
      ..space = 'work';
    await _save();
    notifyListeners();
    await syncNow();
  }

  /// Режим проверки: администратор смотрит глазами другого человека (null — вернуться к себе).
  Future<String?> viewAs(String? person) async {
    if (demo) await exitDemo();
    await syncNow();
    if (sync.dirty.isNotEmpty) return 'Сначала дождитесь отправки данных на сервер';
    data.ops.clear();
    data.rc.clear();
    data.tickets.clear();
    data.reports.clear();
    data.pcn = {};
    data.pcnT = 0;
    sync
      ..as = person
      ..seq = 0
      ..epoch = null;
    if (person == null) sync.role = sync.realRole;
    _gen.clear();
    await _save();
    notifyListeners();
    await syncNow();
    return null;
  }

  Future<void> logout() async {
    // Неотправленное остаётся в очереди и уйдёт после следующего входа.
    sync = SyncState()
      ..dirty = sync.dirty
      ..photosUp = sync.photosUp
      ..lastLogin = sync.lastLogin
      ..space = sync.space;
    online = null;
    await _save();
    notifyListeners();
  }

  void _apply(List docs) {
    for (final d in docs) {
      final kind = d['kind'], body = d['body'] as Map;
      if (kind == 'op') {
        final o = Op.fromJson(body);
        final local = '${photos.path}/${o.id}.jpg';
        if (File(local).existsSync()) o.photo = local;
        final i = data.ops.indexWhere((x) => x.id == o.id);
        if (i >= 0) {
          data.ops[i] = o;
        } else {
          data.ops.add(o);
        }
      } else if (kind == 'person') {
        final p = Person.fromJson(body);
        final i = data.people.indexWhere((x) => x.id == p.id);
        if (i >= 0) {
          data.people[i] = p;
        } else {
          data.people.add(p);
        }
      } else if (kind == 'ticket') {
        final t = Ticket.fromJson(body);
        final i = data.tickets.indexWhere((x) => x.id == t.id);
        if (i >= 0) {
          data.tickets[i] = t;
        } else {
          data.tickets.add(t);
        }
      } else if (kind == 'report') {
        final r = Report.fromJson(body);
        final i = data.reports.indexWhere((x) => x.id == r.id);
        if (i >= 0) {
          data.reports[i] = r;
        } else {
          data.reports.add(r);
        }
      } else if (kind == 'arch') {
        final x = Arch.fromJson(body);
        data.arch.removeWhere((e) => e.id == x.id);
        if (!x.del) data.arch.add(x);
      } else if (kind == 'xls') {
        final x = Xls.fromJson(body);
        final i = data.xls.indexWhere((e) => e.id == x.id);
        if (i >= 0) {
          data.xls[i] = x;
        } else {
          data.xls.add(x);
        }
      } else if (kind == 'cfg') {
        data.cfg = Map<String, dynamic>.from(body)..remove('id');
      } else if (kind == 'hand') {
        data.hand = Map<String, dynamic>.from(body);
      } else if (kind == 'pcn') {
        // Моя записная книжка: старая копия с сервера не затирает свежую правку в телефоне.
        final t = (body['t'] as num?)?.toInt() ?? 0;
        if (body['id'] == me && t >= data.pcnT) {
          data.pcn = AppData.pcnFrom(body['m']);
          data.pcnT = t;
        }
      } else if (kind == 'recount') {
        final r = Recount.fromJson(body);
        final i = data.rc.indexWhere((x) => x.id == r.id);
        if (i >= 0) {
          data.rc[i] = r;
        } else {
          data.rc.add(r);
        }
      }
    }
    data.rc.sort((a, b) => a.t.compareTo(b.t));
  }

  Map<String, dynamic>? _body(String key) {
    final i = key.indexOf(':');
    final kind = key.substring(0, i), id = key.substring(i + 1);
    switch (kind) {
      case 'op':
        for (final o in data.ops) {
          if (o.id == id) return {'kind': kind, 'id': id, 'body': o.toJson()};
        }
        break;
      case 'person':
        for (final p in data.people) {
          if (p.id == id) return {'kind': kind, 'id': id, 'body': p.toJson()};
        }
        break;
      case 'recount':
        for (final r in data.rc) {
          if (r.id == id) return {'kind': kind, 'id': id, 'body': r.toJson()};
        }
        break;
      case 'ticket':
        for (final t in data.tickets) {
          if (t.id == id) return {'kind': kind, 'id': id, 'body': t.toJson()};
        }
        break;
      case 'report':
        for (final r in data.reports) {
          if (r.id == id) return {'kind': kind, 'id': id, 'body': r.toJson()};
        }
        break;
      case 'cfg':
        return {'kind': kind, 'id': id, 'body': {...data.cfg, 'id': id}};
      case 'hand':
        final h = data.hand;
        return h == null ? null : {'kind': kind, 'id': id, 'body': h};
      case 'pcn':
        return {'kind': kind, 'id': id, 'body': {'id': id, 't': data.pcnT, 'm': data.pcnJson()}};
      case 'xls':
        for (final x in data.xls) {
          if (x.id == id) return {'kind': kind, 'id': id, 'body': x.toJson()};
        }
        break;
    }
    return null;
  }

  /// Первый вход на этом телефоне: забрать с сервера, дослать своё, чего там нет.
  Future<void> _first() async {
    final j = await apiPost('/api/sync', {'since': 0, 'docs': []}, token: sync.token, as: sync.as);
    final docs = (j['docs'] as List?) ?? [];
    final have = docs.map((d) => '${d['kind']}:${d['id']}').toSet();
    for (final o in data.ops) {
      if (!have.contains('op:${o.id}')) _mark('op', o.id);
    }
    for (final r in data.rc) {
      if (!have.contains('recount:${r.id}')) _mark('recount', r.id);
    }
    for (final t in data.tickets) {
      if (!have.contains('ticket:${t.id}')) _mark('ticket', t.id);
    }
    for (final r in data.reports) {
      if (!have.contains('report:${r.id}')) _mark('report', r.id);
    }
    _apply(docs);
    sync
      ..epoch = j['epoch'] as String?
      ..seq = (j['seq'] as num).toInt();
  }

  Future<void> syncNow() async {
    if (!loaded || !serverConfigured || !loggedIn || demo) return;
    // если прошлая синхронизация почему-то не закончилась за 3 минуты — не ждём её вечно
    if (syncing && DateTime.now().millisecondsSinceEpoch - _syncStart < 180000) return;
    syncing = true;
    _syncStart = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    try {
      if (sync.epoch == null) await _first();
      final sent = <String, int>{};
      final docs = <Map<String, dynamic>>[];
      for (final k in sync.dirty.toList()) {
        final b = _body(k);
        sent[k] = _gen[k] ?? 0;
        if (b != null) docs.add(b);
      }
      final j = await apiPost('/api/sync', {'since': sync.seq, 'docs': docs}, token: sync.token, as: sync.as);
      final epoch = j['epoch'] as String?;
      if (epoch != null && sync.epoch != null && epoch != sync.epoch) {
        // На сервере сбросили тестовые данные: начинаем с чистого листа.
        data.ops.clear();
        data.rc.clear();
        data.tickets.clear();
        data.reports.clear();
        data.xls.clear();
        data.arch.clear();
        data.people.clear();
        sync.dirty.clear();
        sync.photosUp.clear();
        _gen.clear();
        if (await photos.exists()) await photos.delete(recursive: true);
        final all = await apiPost('/api/sync', {'since': 0, 'docs': []}, token: sync.token, as: sync.as);
        _apply((all['docs'] as List?) ?? []);
        sync
          ..epoch = epoch
          ..seq = (all['seq'] as num).toInt();
      } else {
        final docs = (j['docs'] as List?) ?? [];
        _apply(docs);
        final back = docs.map((d) => '${d['kind']}:${d['id']}').toSet();
        for (final rj in (j['rejected'] as List?) ?? []) {
          final k = '${rj['kind']}:${rj['id']}';
          if (back.contains(k)) continue;
          // Сервер не принял и своей версии нет — убираем у себя.
          final id = rj['id'];
          switch (rj['kind']) {
            case 'op':
              data.ops.removeWhere((x) => x.id == id);
            case 'person':
              data.people.removeWhere((x) => x.id == id);
            case 'ticket':
              data.tickets.removeWhere((x) => x.id == id);
            case 'report':
              data.reports.removeWhere((x) => x.id == id);
            case 'recount':
              data.rc.removeWhere((x) => x.id == id);
          }
        }
        if (j.containsKey('snow')) {
          if (j['snow'] is Map) {
            data.cfg['snow'] = Map<String, dynamic>.from(j['snow'] as Map);
          } else {
            data.cfg.remove('snow');
          }
        }
        if (j.containsKey('upd')) {
          if (j['upd'] is Map) {
            data.cfg['upd'] = Map<String, dynamic>.from(j['upd'] as Map);
          } else {
            data.cfg.remove('upd');
          }
        }
        if (j['bal'] is Map) data.sbal = (j['bal'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
        final u = j['user'] as Map?;
        if (u != null) {
          sync.role = u['role'] as String? ?? sync.role;
          if (sync.as == null) {
            sync
              ..name = u['name'] as String? ?? sync.name
              ..person = u['person'] as String? ?? sync.person
              ..realRole = u['role'] as String? ?? sync.realRole;
          }
        }
        for (final e in sent.entries) {
          if ((_gen[e.key] ?? 0) == e.value) sync.dirty.remove(e.key);
        }
        sync
          ..epoch = epoch ?? sync.epoch
          ..seq = (j['seq'] as num).toInt();
      }
      for (final id in sync.photosUp.toList()) {
        final f = File('${photos.path}/$id.jpg');
        if (!await f.exists()) {
          sync.photosUp.remove(id);
          continue;
        }
        try {
          await apiPost('/api/photo/put', {'id': id, 'data': base64Encode(await f.readAsBytes())}, token: sync.token, as: sync.as);
          sync.photosUp.remove(id); // из очереди — только когда сервер подтвердил приём
        } on ApiException catch (e) {
          // Фото остаётся в телефоне и в очереди. Слишком большое — дожимаем и пробуем снова.
          if (e.code == 413) await shrinkPhoto(f);
        }
      }
      sync.lastOk = DateTime.now().millisecondsSinceEpoch;
      await cleanupClips();
      online = true;
      syncError = '';
      await _save();
    } on ApiException catch (e) {
      online = true;
      syncError = e.message;
      if (e.code == 401) {
        sync.token = null;
        await _save();
      }
    } catch (_) {
      online = false;
      syncError = 'Нет связи с сервером';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// Дожать фото чека: меньше по размеру и качеству, текст остаётся читаемым.
  static Future<void> shrinkPhoto(File f, {int side = 1000, int quality = 50}) async {
    try {
      final src = img.decodeImage(await f.readAsBytes());
      if (src == null) return;
      final big = src.width > src.height ? src.width : src.height;
      final out = big > side ? img.copyResize(src, width: src.width >= src.height ? side : null, height: src.height > src.width ? side : null) : src;
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsBytes(img.encodeJpg(out, quality: quality), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }
}

final store = Store();

/// Запись остановлена в режиме проверки (ничего не ушло).
class Blocked implements Exception {
  const Blocked();
  @override
  String toString() => '';
}
