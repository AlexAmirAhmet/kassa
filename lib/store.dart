import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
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
  bool? online; // null — ещё не проверяли
  String syncError = '';
  Timer? _timer, _debounce;
  final _gen = <String, int>{};

  File get _file => File('${dir.path}/kassa.json');
  File get _syncFile => File('${dir.path}/sync.json');
  Directory get photos => Directory('${dir.path}/photos');
  bool get loggedIn => sync.token != null;

  Future<void> load() async {
    dir = await getApplicationDocumentsDirectory();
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
    await _write(_file, data.toJson());
    await _write(_syncFile, sync.toJson());
  }

  Future<void> commit() async {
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

  // ---------- изменения ----------
  String newId() => 'o${DateTime.now().microsecondsSinceEpoch}';

  Future<void> addOp(Op o, {String? photoTmp}) async {
    if (photoTmp != null) {
      await photos.create(recursive: true);
      final dst = '${photos.path}/${o.id}.jpg';
      await File(photoTmp).copy(dst);
      o.photo = dst;
    }
    data.ops.add(o);
    _mark('op', o.id);
    await commit();
  }

  Future<void> cancelOp(Op o, String reason) async {
    o.st = 'cancelled';
    o.log.add([DateTime.now().millisecondsSinceEpoch, 'Отменил ${sync.name ?? 'Мердан'}: $reason']);
    _mark('op', o.id);
    await commit();
  }

  Future<void> addRecount(Map<String, double> fact) async {
    final r = Recount(DateTime.now().millisecondsSinceEpoch, fact, data.balance());
    data.rc.add(r);
    _mark('recount', r.id);
    await commit();
  }

  Future<void> start(Map<String, double> fact) async {
    final t = DateTime.now().millisecondsSinceEpoch;
    final o = Op(
      id: newId(),
      t: t,
      by: 'merdan',
      who: 'merdan',
      type: T.open,
      amt: fact.entries.where((e) => e.value.abs() > 0.004).map((e) => Amt(e.key, e.value)).toList(),
      note: 'После пересчёта сейфа',
      log: [
        [t, 'Записал: Мердан']
      ],
    );
    final r = Recount(t, fact, Map.of(fact));
    data.ops.add(o);
    data.rc.add(r);
    _mark('op', o.id);
    _mark('recount', r.id);
    await commit();
  }

  Future<void> addPerson(String n, String r) async {
    final p = Person(id: 'u${DateTime.now().millisecondsSinceEpoch}', n: n, r: r, lim: {'USD': 300, 'TMT': 3000});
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
    final u = j['user'] as Map;
    sync
      ..token = j['token'] as String
      ..login = u['login'] as String?
      ..name = u['name'] as String?
      ..role = u['role'] as String?
      ..epoch = null
      ..seq = 0;
    await _save();
    notifyListeners();
    await syncNow();
  }

  Future<void> logout() async {
    sync = SyncState();
    online = null;
    await _save();
    notifyListeners();
  }

  void _apply(List docs) {
    for (final d in docs) {
      final kind = d['kind'], body = d['body'] as Map;
      if (kind == 'op') {
        final o = Op.fromJson(body);
        final i = data.ops.indexWhere((x) => x.id == o.id);
        if (i >= 0) {
          o.photo ??= data.ops[i].photo;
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
    }
    return null;
  }

  /// Первый вход на этом телефоне: забрать с сервера, дослать своё, чего там нет.
  Future<void> _first() async {
    final j = await apiPost('/api/sync', {'since': 0, 'docs': []}, token: sync.token);
    final docs = (j['docs'] as List?) ?? [];
    final have = docs.map((d) => '${d['kind']}:${d['id']}').toSet();
    final serverHasPeople = docs.any((d) => d['kind'] == 'person');
    for (final o in data.ops) {
      if (!have.contains('op:${o.id}')) _mark('op', o.id);
    }
    for (final r in data.rc) {
      if (!have.contains('recount:${r.id}')) _mark('recount', r.id);
    }
    if (!serverHasPeople) {
      for (final p in data.people) {
        _mark('person', p.id);
      }
    }
    _apply(docs);
    sync
      ..epoch = j['epoch'] as String?
      ..seq = (j['seq'] as num).toInt();
  }

  Future<void> syncNow() async {
    if (!loaded || !serverConfigured || !loggedIn || syncing) return;
    syncing = true;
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
      final j = await apiPost('/api/sync', {'since': sync.seq, 'docs': docs}, token: sync.token);
      final epoch = j['epoch'] as String?;
      if (epoch != null && sync.epoch != null && epoch != sync.epoch) {
        // На сервере сбросили тестовые данные: начинаем с чистого листа.
        data.ops.clear();
        data.rc.clear();
        data.people.clear();
        sync.dirty.clear();
        _gen.clear();
        if (await photos.exists()) await photos.delete(recursive: true);
        final all = await apiPost('/api/sync', {'since': 0, 'docs': []}, token: sync.token);
        _apply((all['docs'] as List?) ?? []);
        if (data.people.isEmpty) {
          data.people = defaultPeople();
          for (final p in data.people) {
            _mark('person', p.id);
          }
        }
        sync
          ..epoch = epoch
          ..seq = (all['seq'] as num).toInt();
      } else {
        _apply((j['docs'] as List?) ?? []);
        for (final e in sent.entries) {
          if ((_gen[e.key] ?? 0) == e.value) sync.dirty.remove(e.key);
        }
        sync
          ..epoch = epoch ?? sync.epoch
          ..seq = (j['seq'] as num).toInt();
      }
      sync.lastOk = DateTime.now().millisecondsSinceEpoch;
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

  @override
  void dispose() {
    _timer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }
}

final store = Store();
