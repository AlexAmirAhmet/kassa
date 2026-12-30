import 'i18n_core.dart';

// Данные и расчёты кассы. Без Flutter, чтобы легко тестировать.

const curLabels = {'TMT': 'ман', 'USD': r'$', 'RUB': '₽', 'EUR': '€'};

/// Валюты в поле суммы: листаются свайпом в этом порядке.
const kCurs = ['TMT', 'USD', 'RUB', 'EUR'];
String cl(String c) => tx(curLabels[c] ?? c);

String fmtNum(double v) {
  final r = (v.abs() * 100).round();
  final ip = r ~/ 100;
  final frac = r % 100;
  final s = ip.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('\u00A0');
    b.write(s[i]);
  }
  if (frac != 0) b.write(',${frac.toString().padLeft(2, '0')}');
  return b.toString();
}

String money(double a, String c, {bool sign = false}) {
  final pre = a < -0.004 ? '−' : (sign && a > 0.004 ? '+' : '');
  return '$pre${fmtNum(a)} ${cl(c)}';
}

double? parseNum(String s) {
  final t = s.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}

bool nz(Map<String, double> m) => m.values.any((v) => v.abs() > 0.004);

String debtTxt(Map<String, double> m) => m.entries
    .where((e) => e.value.abs() > 0.004)
    .map((e) => money(e.value, e.key))
    .join(' · ');

void _add(Map<String, double> m, String c, double a) => m[c] = (m[c] ?? 0) + a;

class Amt {
  final String c;
  final double a;
  const Amt(this.c, this.a);
  Map<String, dynamic> toJson() => {'c': c, 'a': a};
  static Amt fromJson(Map m) => Amt(m['c'] as String, (m['a'] as num).toDouble());
}

/// Типы операций.
class T {
  static const open = 'open'; // стартовый остаток
  static const take = 'take'; // взял
  static const put = 'put'; // положил
  static const ret = 'ret'; // вернул личный долг
  static const rep = 'rep'; // отчёт по подотчёту
  static const exch = 'exch'; // обмен
  static const xfer = 'xfer'; // приём из другой кассы
  static const ceo = 'ceo'; // движение CEO
  static const sal = 'sal'; // зарплата / аванс
  static const loan = 'loan'; // займ в кассу: компания взяла в долг у человека или организации
  static const lret = 'lret'; // возврат займа (часть или всё)
  static const names = {
    take: 'Из кассы',
    put: 'В кассу',
    exch: 'Обмен',
    xfer: 'Из другой кассы',
    ret: 'Возврат долга',
    rep: 'Отчёт по чеку',
    ceo: 'CEO',
    sal: 'Зарплата',
    loan: 'Займ в кассу',
    lret: 'Возврат займа',
  };
  static const titles = {
    take: 'Из кассы',
    put: 'В кассу',
    ret: 'Возврат долга',
    rep: 'Отчёт по подотчёту',
    exch: 'Обмен валюты',
    xfer: 'Приём из другой кассы',
    ceo: 'Движение CEO',
    sal: 'Зарплата или аванс',
    loan: 'Займ в кассу',
    lret: 'Возврат займа',
  };
  static const hints = {
    take: 'личное, подотчёт, расход компании',
    put: 'выручка, возврат, прочее',
    exch: 'валюта у доллариста',
    xfer: 'передача из другого сейфа',
    ret: 'личного займа',
    rep: 'по подотчётным деньгам',
    ceo: 'дал или забрал',
    sal: 'из сейфа или лично CEO',
  };
}

const purposes = ['Личное', 'Подотчёт', 'Расход компании', 'Для другого'];

/// Слова «В кассу / Из кассы» (сборка 33): как цель показывается людям. В данных — прежние значения.
const purTitles = {'Личное': 'Себе в долг', 'Расход компании': 'Расходы компании', 'Обмен': 'На обмен'};
String purTitle(String? p) => purTitles[p] ?? (p ?? '');
const srcTitles = {'Возврат': 'Остаток с работы', 'Прочее': 'Другое', 'Обмен': 'С обмена'};
String srcTitle(String? s) => srcTitles[s] ?? (s ?? '');
const directions = ['Мойка', 'Вулканизация', 'Кофейня', 'Столовая', 'Магазин масла', 'Замена масла', 'ВЭД', 'Агентство'];
const months = ['Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь', 'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь'];
const statusNames = {'ok': 'подтверждено', 'self': 'самоподтверждение', 'cancelled': 'отменено', 'pend': 'ждёт подтверждения', 'query': 'на уточнении', 'draft': 'не оформлено', 'fixwait': 'исправление ждёт CEO'};
const rightsNames = {'employee': 'Сотрудник', 'treasurer': 'Финансовый менеджер', 'ceo': 'CEO', 'admin': 'Администратор'};

/// Особый «кто» для приёма из другой кассы.
const kOtherSafe = 'xsafe';
const kOtherSafeName = 'Другая касса';

class Op {
  String id;
  int t;
  String by;
  String who;
  String type;
  List<Amt> amt;
  String note;
  String st;
  String? pur;
  int? due;
  String? src;
  String? dirn;
  String? dealer;
  String? dir; // in / out
  String? kind;
  String? month;
  String? pay; // safe / ceo
  Amt? spent;
  Amt? pa;
  bool ceoDebt;
  String? photo;
  String? q; // комментарий финансового менеджера «на уточнении»
  bool remind; // финменеджер напомнил дооформить черновик
  String? via; // кто взял физически, если взял для другого
  bool ack; // получатель подтвердил, что получил
  String? why; // причина отмены автором
  List<Item> items; // «Контекст»: что купили и почём
  bool legacy; // долг перенесён из старого учёта: сейф не меняет
  String? rev; // сторно: обратная запись к операции с этим номером
  String? fixOf; // исправленная запись вместо операции с этим номером
  String? fixedBy; // эту операцию исправили: номер новой записи
  String? fixWhy; // причина исправления
  String? fixReq; // автор просит исправить: причина
  String? want; // какой статус будет после «да» CEO
  String? retOf; // возврат остатка по расходу с этим номером
  String? salOf; // ЗП сверх оклада: долг к зарплате с этим номером
  String? xOf; // вернул с обмена: к записи «взял на обмен» с этим номером
  double? rk; // курс ман за 1 $ в момент записи (для долгов в $ и истории)
  String? lender; // займ: у кого заняли (имя или организация, вручную)
  String? agreed; // займ: кто договорился (вручную)
  bool retAny; // займ: можно вернуть в другой валюте по курсу дня
  String? loanOf; // возврат займа: к займу с этим номером
  Amt? leq; // возврат займа в другой валюте: сколько это в валюте займа (по курсу дня)
  String? dep; // запись сделал замещающий менеджера: кого он замещал (ставит сервер)
  String? lentBy; // сейф был закрыт, деньги дал коллега (номер человека): сейф не меняет, компания должна ему
  bool lentAck; // коллега подтвердил «Да, я дал»
  bool cl; // займ у коллеги (сборка 42): деньги дал не сейф; имя — lentBy (из Vault) или lender (вписали руками)
  int? clDone; // «Вернул сам»: займ закрыт без сейфа
  String? minusWhy; // менеджер записал больше остатка: причина
  List<List<dynamic>> log;

  Op({
    required this.id,
    required this.t,
    required this.by,
    required this.who,
    required this.type,
    this.amt = const [],
    this.note = '',
    this.st = 'ok',
    this.pur,
    this.due,
    this.src,
    this.dirn,
    this.dealer,
    this.dir,
    this.kind,
    this.month,
    this.pay,
    this.spent,
    this.pa,
    this.ceoDebt = false,
    this.photo,
    this.q,
    this.remind = false,
    this.via,
    this.ack = false,
    this.why,
    this.legacy = false,
    this.rev,
    this.fixOf,
    this.fixedBy,
    this.fixWhy,
    this.fixReq,
    this.want,
    this.retOf,
    this.salOf,
    this.xOf,
    this.rk,
    this.lender,
    this.agreed,
    this.retAny = false,
    this.loanOf,
    this.leq,
    this.lentBy,
    this.lentAck = false,
    this.cl = false,
    this.clDone,
    this.minusWhy,
    List<Item>? items,
    List<List<dynamic>>? log,
  })  : log = log ?? [],
        items = items ?? [];

  bool get active => st != 'cancelled' && st != 'fixwait';

  /// Подтверждённая запись (её можно исправить только сторно).
  bool get done => st == 'ok' || st == 'self';

  /// На ком числится: взял для другого — на взявшем, пока получатель не подтвердил.
  String get owner => via != null && via != who && !ack ? via! : who;

  /// Ждёт, что получатель подтвердит «получил».
  /// Занял у коллеги, сейф был закрыт: остаток сейфа эта запись не меняет.
  bool get lent => lentBy != null || cl;

  /// Ждёт, что коллега подтвердит «Да, я дал».
  bool get waitLent => lentBy != null && !lentAck && rev == null && fixedBy == null && active;

  bool get waitAck => via != null && via != who && !ack && type != T.ceo && rev == null && fixedBy == null && st != 'cancelled';

  Map<String, dynamic> toJson() => {
        'id': id,
        't': t,
        'by': by,
        'who': who,
        'type': type,
        'amt': amt.map((e) => e.toJson()).toList(),
        'note': note,
        'st': st,
        if (pur != null) 'pur': pur,
        if (due != null) 'due': due,
        if (src != null) 'src': src,
        if (dirn != null) 'dirn': dirn,
        if (dealer != null) 'dealer': dealer,
        if (dir != null) 'dir': dir,
        if (kind != null) 'kind': kind,
        if (month != null) 'month': month,
        if (pay != null) 'pay': pay,
        if (spent != null) 'spent': spent!.toJson(),
        if (pa != null) 'pa': pa!.toJson(),
        if (ceoDebt) 'ceoDebt': true,
        if (photo != null) 'photo': photo,
        if (q != null) 'q': q,
        if (remind) 'remind': true,
        if (via != null) 'via': via,
        if (ack) 'ack': true,
        if (why != null) 'why': why,
        if (legacy) 'legacy': true,
        if (rev != null) 'rev': rev,
        if (fixOf != null) 'fixOf': fixOf,
        if (fixedBy != null) 'fixedBy': fixedBy,
        if (fixWhy != null) 'fixWhy': fixWhy,
        if (fixReq != null) 'fixReq': fixReq,
        if (want != null) 'want': want,
        if (retOf != null) 'retOf': retOf,
        if (salOf != null) 'salOf': salOf,
        if (xOf != null) 'xOf': xOf,
        if (rk != null) 'rk': rk,
        if (lender != null) 'lender': lender,
        if (agreed != null) 'agreed': agreed,
        if (retAny) 'retAny': true,
        if (loanOf != null) 'loanOf': loanOf,
        if (leq != null) 'leq': leq!.toJson(),
        if (dep != null) 'dep': dep,
        if (lentBy != null) 'lentBy': lentBy,
        if (lentAck) 'lentAck': true,
        if (cl) 'cl': true,
        if (clDone != null) 'clDone': clDone,
        if (minusWhy != null) 'minusWhy': minusWhy,
        if (items.isNotEmpty) 'items': items.map((e) => e.toJson()).toList(),
        'log': log,
      };

  static Op fromJson(Map m) => Op(
        id: m['id'] as String,
        t: (m['t'] as num).toInt(),
        by: m['by'] as String,
        who: m['who'] as String,
        type: m['type'] as String,
        amt: ((m['amt'] as List?) ?? []).map((e) => Amt.fromJson(e as Map)).toList(),
        note: (m['note'] ?? '') as String,
        st: (m['st'] ?? 'ok') as String,
        pur: m['pur'] as String?,
        due: (m['due'] as num?)?.toInt(),
        src: m['src'] as String?,
        dirn: m['dirn'] as String?,
        dealer: m['dealer'] as String?,
        dir: m['dir'] as String?,
        kind: m['kind'] as String?,
        month: m['month'] as String?,
        pay: m['pay'] as String?,
        spent: m['spent'] == null ? null : Amt.fromJson(m['spent'] as Map),
        pa: m['pa'] == null ? null : Amt.fromJson(m['pa'] as Map),
        ceoDebt: m['ceoDebt'] == true,
        photo: m['photo'] as String?,
        q: m['q'] as String?,
        remind: m['remind'] == true,
        via: m['via'] as String?,
        ack: m['ack'] == true,
        why: m['why'] as String?,
        legacy: m['legacy'] == true,
        rev: m['rev'] as String?,
        fixOf: m['fixOf'] as String?,
        fixedBy: m['fixedBy'] as String?,
        fixWhy: m['fixWhy'] as String?,
        fixReq: m['fixReq'] as String?,
        want: m['want'] as String?,
        retOf: m['retOf'] as String?,
        salOf: m['salOf'] as String?,
        xOf: m['xOf'] as String?,
        rk: (m['rk'] as num?)?.toDouble(),
        lender: m['lender'] as String?,
        agreed: m['agreed'] as String?,
        retAny: m['retAny'] == true,
        loanOf: m['loanOf'] as String?,
        leq: m['leq'] is Map ? Amt.fromJson(m['leq'] as Map) : null,
        lentBy: m['lentBy'] as String?,
        lentAck: m['lentAck'] == true,
        cl: m['cl'] == true,
        clDone: (m['clDone'] as num?)?.toInt(),
        minusWhy: m['minusWhy'] as String?,
        items: ((m['items'] as List?) ?? []).map((e) => Item.fromJson(e as Map)).toList(),
        log: ((m['log'] as List?) ?? []).map((e) => List<dynamic>.from(e as List)).toList(),
      )..dep = m['dep'] as String?;
}

/// Контакт для вкладки «Связь». tel — номер; wa/tg — «1»/«2» (номер телефона) или ник @; imo — без значения.
class Contact {
  String t; // tel / wa / tg / imo / oth
  String v;
  bool pin;
  Contact(this.t, [this.v = '', this.pin = true]);
  Map<String, dynamic> toJson() => {'t': t, 'v': v, 'pin': pin};
  static Contact fromJson(Map m) => Contact((m['t'] ?? 'oth') as String, (m['v'] ?? '') as String, m['pin'] == true);
}

class Person {
  String id;
  String n;
  String r;
  String st; // on / off / wait / rejected
  String rights;
  Map<String, double>? lim;
  Amt? sal; // оклад в месяц, задаёт CEO
  List<Contact> cn; // «Связь»: телефоны и мессенджеры
  int cnT; // когда контакты меняли: старая копия карточки их не затрёт
  int? rulesAck; // когда прочитал «Правила кассы»
  // Месячный лимит вместо зарплаты (ставит CEO, 28.12): $ в месяц, с какого месяца (ГГГГММ), стартовый баланс $.
  double? ml;
  int? mlFrom;
  double mlStart;
  Person({required this.id, required this.n, this.r = '', this.st = 'on', this.lim, this.sal, String? rights, List<Contact>? cn, this.cnT = 0, this.rulesAck, this.ml, this.mlFrom, this.mlStart = 0})
      : rights = rights ?? 'employee',
        cn = cn ?? [];

  /// Телефоны по порядку: «1», «2».
  List<String> get phones => [for (final c in cn) if (c.t == 'tel' && c.v.trim().isNotEmpty) c.v.trim()];

  /// Лимит в долларах (старые лимиты по валютам: берём только доллары).
  double? get limUsd => lim?['USD'];
  Map<String, dynamic> toJson() => {'id': id, 'n': n, 'r': r, 'st': st, 'rights': rights, if (lim != null) 'lim': lim, if (sal != null) 'sal': {'c': sal!.c, 'a': sal!.a}, 'cn': [for (final c in cn) c.toJson()], 'cnT': cnT, if (rulesAck != null) 'rulesAck': rulesAck, 'ml': ml, if (mlFrom != null) 'mlFrom': mlFrom, if (mlStart != 0) 'mlStart': mlStart};
  static Person fromJson(Map m) => Person(
        id: m['id'] as String,
        n: m['n'] as String,
        r: (m['r'] ?? '') as String,
        st: (m['st'] ?? 'on') as String,
        rights: m['rights'] as String?,
        lim: m['lim'] == null ? null : (m['lim'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble())),
        sal: m['sal'] is Map ? Amt((m['sal'] as Map)['c'] as String, ((m['sal'] as Map)['a'] as num).toDouble()) : null,
        cn: m['cn'] is List ? [for (final x in m['cn'] as List) if (x is Map) Contact.fromJson(x)] : null,
        cnT: (m['cnT'] as num?)?.toInt() ?? 0,
        rulesAck: (m['rulesAck'] as num?)?.toInt(),
        ml: (m['ml'] as num?)?.toDouble(),
        mlFrom: (m['mlFrom'] as num?)?.toInt(),
        mlStart: (m['mlStart'] as num?)?.toDouble() ?? 0,
      );
}

class Recount {
  int t;
  Map<String, double> fact;
  Map<String, double> calc;
  String id;
  Recount(this.t, this.fact, this.calc, {String? id}) : id = id ?? 'r$t';
  Map<String, dynamic> toJson() => {'id': id, 't': t, 'fact': fact, 'calc': calc};
  static Map<String, double> _m(dynamic v) =>
      ((v as Map?) ?? {}).map((k, x) => MapEntry(k as String, (x as num).toDouble()));
  static Recount fromJson(Map m) => Recount((m['t'] as num).toInt(), _m(m['fact']), _m(m['calc']), id: m['id'] as String?);
  Map<String, double> get diff {
    final d = <String, double>{};
    for (final c in fact.keys) {
      final x = fact[c]! - (calc[c] ?? 0);
      if (x.abs() > 0.004) d[c] = x;
    }
    return d;
  }
}

class Ticket {
  String id, who, topic, urg, text, st;
  int t;
  String? reply;
  List<List<dynamic>> log;
  Ticket({required this.id, required this.t, required this.who, required this.topic, this.urg = 'Обычно', this.text = '', this.st = 'Отправлено', this.reply, List<List<dynamic>>? log})
      : log = log ?? [];
  Map<String, dynamic> toJson() => {'id': id, 't': t, 'who': who, 'topic': topic, 'urg': urg, 'text': text, 'st': st, if (reply != null) 'reply': reply, 'log': log};
  static Ticket fromJson(Map m) => Ticket(
        id: m['id'] as String,
        t: (m['t'] as num?)?.toInt() ?? 0,
        who: (m['who'] ?? '') as String,
        topic: (m['topic'] ?? 'Вопрос') as String,
        urg: (m['urg'] ?? 'Обычно') as String,
        text: (m['text'] ?? '') as String,
        st: (m['st'] ?? 'Отправлено') as String,
        reply: m['reply'] as String?,
        log: ((m['log'] as List?) ?? []).map((e) => List<dynamic>.from(e as List)).toList(),
      );
}

/// Отчёт финансового менеджера для CEO за период.
class Report {
  String id, per, c, st;
  int t, s, e;
  int? rt;
  Report({required this.id, required this.t, required this.per, required this.s, required this.e, this.c = '', this.st = 'Отправлен', this.rt});
  Map<String, dynamic> toJson() => {'id': id, 't': t, 'per': per, 's': s, 'e': e, 'c': c, 'st': st, if (rt != null) 'rt': rt};
  static Report fromJson(Map m) => Report(
        id: m['id'] as String,
        t: (m['t'] as num?)?.toInt() ?? 0,
        per: (m['per'] ?? '') as String,
        s: (m['s'] as num?)?.toInt() ?? 0,
        e: (m['e'] as num?)?.toInt() ?? 0,
        c: (m['c'] ?? '') as String,
        st: (m['st'] ?? 'Отправлен') as String,
        rt: (m['rt'] as num?)?.toInt(),
      );
}

/// Пункт «Контекста»: что купили и сколько стоило (в валюте операции).
class Item {
  String n;
  double a;
  Item(this.n, this.a);
  Map<String, dynamic> toJson() => {'n': n, 'a': a};
  static Item fromJson(Map m) => Item((m['n'] ?? '') as String, (m['a'] as num?)?.toDouble() ?? 0);
}

/// Файл из старого учёта (архив до Vault): хранится на сервере, в учёт не попадает.
class Arch {
  String id, label, name, by;
  int size, t;
  bool del;
  Arch({required this.id, required this.label, required this.name, this.by = '', this.size = 0, this.t = 0, this.del = false});
  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'name': name, 'by': by, 'size': size, 't': t, if (del) 'del': true};
  static Arch fromJson(Map m) => Arch(
        id: m['id'] as String,
        label: (m['label'] ?? '') as String,
        name: (m['name'] ?? '') as String,
        by: (m['by'] ?? '') as String,
        size: (m['size'] as num?)?.toInt() ?? 0,
        t: (m['t'] as num?)?.toInt() ?? 0,
        del: m['del'] == true,
      );
}

/// Отчёт Excel на сервере (автоотчёт или разовая выгрузка).
class Xls {
  String id, kind, label, st;
  int s, e, t;
  int? at;
  int v; // версия: 2 и дальше — пересобран после исправления
  bool old; // есть новая версия
  Xls({required this.id, required this.kind, required this.label, required this.s, required this.e, this.st = 'wait', this.t = 0, this.at, this.v = 1, this.old = false});
  Map<String, dynamic> toJson() => {'id': id, 'kind': kind, 'label': label, 's': s, 'e': e, 'st': st, 't': t, if (at != null) 'at': at, if (v > 1) 'v': v, if (old) 'old': true};
  static Xls fromJson(Map m) => Xls(
        id: m['id'] as String,
        kind: (m['kind'] ?? '') as String,
        label: (m['label'] ?? '') as String,
        s: (m['s'] as num?)?.toInt() ?? 0,
        e: (m['e'] as num?)?.toInt() ?? 0,
        st: (m['st'] ?? 'wait') as String,
        t: (m['t'] as num?)?.toInt() ?? 0,
        at: (m['at'] as num?)?.toInt(),
        v: (m['v'] as num?)?.toInt() ?? 1,
        old: m['old'] == true,
      );
}

class PStat {
  final Map<String, double> d; // личный долг
  final Map<String, double> v; // подотчёт без отчёта
  final bool over;
  final Map<String, double> x; // взял на обмен и ещё не вернул
  PStat(this.d, this.v, this.over, [Map<String, double>? x]) : x = x ?? {};
}

/// Люди задаются в приложении (на сервере); в коде имён нет.
List<Person> defaultPeople() => [];

class AppData {
  List<Person> people;
  List<Op> ops;
  List<Recount> rc;
  List<Ticket> tickets;
  List<Report> reports;
  String? pin;

  /// Настройки с сервера: ручные курсы и т.п. (документ cfg:main).
  Map<String, dynamic> cfg;
  List<Xls> xls;
  List<Arch> arch;

  /// Голосовые записи к операциям: только в этом телефоне, на сервер не уходят.
  Map<String, List<String>> clips;

  /// «Связь»: моя личная записная книжка (человек → его контакты у меня). Видна только мне.
  Map<String, List<Contact>> pcn;
  int pcnT;

  /// Передача должности менеджера (документ hand:main с сервера).
  Map<String, dynamic>? hand;

  /// Вход по отпечатку на этом телефоне: null — как раньше (включён), on, off, ask — спросить после входа.
  String? bio;

  /// Остаток сейфа по данным сервера (сотрудник не видит чужие записи — считает сервер).
  Map<String, double>? sbal;
  AppData({List<Person>? people, List<Op>? ops, List<Recount>? rc, List<Ticket>? tickets, List<Report>? reports, this.pin, Map<String, dynamic>? cfg, List<Xls>? xls, List<Arch>? arch, Map<String, List<String>>? clips, Map<String, List<Contact>>? pcn, this.pcnT = 0, this.hand, this.bio, this.sbal})
      : people = people ?? defaultPeople(),
        ops = ops ?? [],
        rc = rc ?? [],
        tickets = tickets ?? [],
        reports = reports ?? [],
        cfg = cfg ?? {},
        xls = xls ?? [],
        arch = arch ?? [],
        clips = clips ?? {},
        pcn = pcn ?? {};

  Map<String, dynamic> toJson() => {
        'v': 1,
        'people': people.map((e) => e.toJson()).toList(),
        'ops': ops.map((e) => e.toJson()).toList(),
        'rc': rc.map((e) => e.toJson()).toList(),
        'tickets': tickets.map((e) => e.toJson()).toList(),
        'reports': reports.map((e) => e.toJson()).toList(),
        if (pin != null) 'pin': pin,
        'cfg': cfg,
        'xls': xls.map((e) => e.toJson()).toList(),
        'arch': arch.map((e) => e.toJson()).toList(),
        'clips': clips,
        'pcn': pcnJson(),
        'pcnT': pcnT,
        if (hand != null) 'hand': hand,
        if (bio != null) 'bio': bio,
        if (sbal != null) 'sbal': sbal,
      };

  /// Действует ли передача должности (по последний день включительно).
  bool get handActive {
    final h = hand;
    if (h == null || h['active'] != true) return false;
    final u = h['until'] as String?;
    if (u == null || u.isEmpty) return true;
    final d = DateTime.tryParse(u);
    if (d == null) return false;
    return DateTime.now().isBefore(DateTime(d.year, d.month, d.day).add(const Duration(days: 1)));
  }

  String? get handFrom => handActive ? hand!['from'] as String? : null;
  String? get handTo => handActive ? hand!['to'] as String? : null;

  Map<String, dynamic> pcnJson() => pcn.map((k, v) => MapEntry(k, [for (final c in v) c.toJson()]));

  static Map<String, List<Contact>> pcnFrom(dynamic m) => m is Map
      ? m.map((k, v) => MapEntry(k as String, [for (final x in (v is List ? v : const [])) if (x is Map) Contact.fromJson(x)]))
      : <String, List<Contact>>{};

  /// Контакты человека у меня: моя записная книжка, иначе стартовый набор администратора.
  List<Contact> contactsOf(Person p) => pcn[p.id] ?? p.cn;

  static AppData fromJson(Map m) => AppData(
        people: ((m['people'] as List?) ?? []).map((e) => Person.fromJson(e as Map)).toList(),
        ops: ((m['ops'] as List?) ?? []).map((e) => Op.fromJson(e as Map)).toList(),
        rc: ((m['rc'] as List?) ?? []).map((e) => Recount.fromJson(e as Map)).toList(),
        tickets: ((m['tickets'] as List?) ?? []).map((e) => Ticket.fromJson(e as Map)).toList(),
        reports: ((m['reports'] as List?) ?? []).map((e) => Report.fromJson(e as Map)).toList(),
        pin: m['pin'] as String?,
        cfg: Map<String, dynamic>.from((m['cfg'] as Map?) ?? {}),
        xls: ((m['xls'] as List?) ?? []).map((e) => Xls.fromJson(e as Map)).toList(),
        arch: ((m['arch'] as List?) ?? []).map((e) => Arch.fromJson(e as Map)).toList(),
        clips: ((m['clips'] as Map?) ?? {}).map((k, v) => MapEntry(k as String, List<String>.from(v as List))),
        pcn: pcnFrom(m['pcn']),
        pcnT: (m['pcnT'] as num?)?.toInt() ?? 0,
        hand: m['hand'] is Map ? Map<String, dynamic>.from(m['hand'] as Map) : null,
        bio: m['bio'] as String?,
        sbal: m['sbal'] is Map ? (m['sbal'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble())) : null,
      );

  Iterable<Op> get act => ops.where((o) => o.active);

  List<Op> sorted() => ops.toList()..sort((a, b) => b.t.compareTo(a.t));

  String nm(String id) {
    if (id == kOtherSafe) return tx(kOtherSafeName);
    if (id == 'me') return tx('Я');
    for (final p in people) {
      if (p.id == id) return p.n;
    }
    return id;
  }

  /// Люди по иерархии: CEO → администратор → финансовый менеджер → сотрудники по алфавиту.
  static const _rank = {'ceo': 0, 'admin': 1, 'treasurer': 2, 'employee': 3};
  List<Person> ranked([Iterable<Person>? src]) => (src ?? people).toList()
    ..sort((a, b) {
      final r = (_rank[a.rights] ?? 9).compareTo(_rank[b.rights] ?? 9);
      return r != 0 ? r : a.n.toLowerCase().compareTo(b.n.toLowerCase());
    });

  /// Кого показывать в карточке операции.
  String whoName(Op o) {
    if (o.type == T.xfer) return kOtherSafeName;
    if (o.type == T.loan) return o.lender ?? '';
    if (o.type == T.lret) {
      final l = op(o.loanOf);
      return l == null ? '' : lenderOf(l);
    }
    return nm(o.who);
  }

  /// Первый активный человек с этими правами (например, CEO).
  Person? firstWith(String rights) {
    for (final p in people) {
      if (p.rights == rights && p.st == 'on') return p;
    }
    return null;
  }

  Person? person(String id) {
    for (final p in people) {
      if (p.id == id) return p;
    }
    return null;
  }

  Op? op(String? id) {
    if (id == null) return null;
    for (final o in ops) {
      if (o.id == id) return o;
    }
    return null;
  }

  /// Операцию исправили, и исправление уже действует.
  bool voided(Op o) => o.fixedBy != null && (op(o.fixedBy)?.active ?? false);

  /// Журнал (просьба ребят 28.12): только то, что меняет сумму в сейфе. Исправленная запись — последним вариантом.
  bool inJournal(Op o) =>
      o.active && (o.st == 'ok' || o.st == 'self') && o.rev == null && !voided(o) && !o.legacy && !o.lent && o.amt.isNotEmpty;

  /// «История изменений»: ошибочные исходные записи и их сторно, отменённые, «занял у коллеги», старые долги.
  /// Ждущие подтверждения и на уточнении — во вкладке «Заявки», сюда не попадают.
  bool inHistory(Op o) => !inJournal(o) && !const ['pend', 'query', 'draft', 'fixwait'].contains(o.st);

  /// Запись уже попала в отчёт CEO или в утверждённый Excel — исправление только с «да» CEO.
  bool inReport(int t) => reports.any((r) => r.s <= t && t <= r.e) || xls.any((x) => x.st == 'ok' && x.kind != 'r' && x.s <= t && t <= x.e);

  /// Исправление, которое ждёт CEO (новая запись или сторно без новой).
  List<Op> fixWaiting() => sorted().where((o) => o.st == 'fixwait' && (o.fixOf != null || (o.rev != null && op(o.rev)?.fixedBy == o.id))).toList();

  /// Просьбы авторов исправить подтверждённое.
  List<Op> fixRequests() => sorted().where((o) => o.fixReq != null && o.fixedBy == null && o.done).toList();

  // ---------- остаток расхода ----------
  /// Сколько осталось от «Расхода компании» после Контекста (0 — всё расписано или Контекста нет).
  double leftover(Op o) {
    if (o.type != T.take || o.pur != 'Расход компании' || o.items.isEmpty || o.amt.isEmpty || !o.active) return 0;
    final sum = o.items.fold<double>(0, (t, it) => t + it.a);
    final left = o.amt.first.a.abs() - sum;
    return left > 0.004 ? left : 0;
  }

  /// Возвраты остатка по этому расходу.
  List<Op> returnsOf(Op o) => ops.where((x) => x.retOf == o.id && x.active).toList();

  double returned(Op o) => returnsOf(o).fold<double>(0, (t, x) => t + (x.amt.isEmpty ? 0 : x.amt.first.a));

  /// Расходы, по которым остаток ещё не вернули.
  List<Op> leftoverOpen() => sorted().where((o) => leftover(o) - returned(o) > 0.004 && o.fixedBy == null).toList();

  // ---------- оклад ----------
  /// Месяц, за который ЗП: номер года*12+месяц (декабрьская ЗП, выданная в январе, — прошлый год).
  int salKey(Op o) => salKeyFor(o.t, o.month);

  int salKeyFor(int t, String? month) {
    final d = DateTime.fromMillisecondsSinceEpoch(t);
    final m = months.indexOf(month ?? '');
    if (m < 0) return d.year * 12 + d.month - 1;
    final y = m > d.month - 1 + 1 ? d.year - 1 : d.year;
    return y * 12 + m;
  }

  /// Перевод суммы между валютами по текущему курсу (null — курса нет).
  double? conv(double a, String from, String to) {
    if (from == to) return a;
    final r = rates();
    final kf = r[from], kt = r[to];
    if (kf == null || kt == null || kf.v <= 0) return null;
    return a / kf.v * kt.v;
  }

  /// Сколько ЗП человек получил за месяц, в валюте оклада (null — не перевести по курсу).
  double? salTaken(String who, int key, String cur, {String? except}) {
    var t = 0.0;
    for (final o in ops) {
      if (o.type != T.sal || o.who != who || !o.active || o.id == except || salKey(o) != key) continue;
      final x = o.pay == 'ceo' ? o.pa : (o.amt.isEmpty ? null : o.amt.first);
      if (x == null) continue;
      final v = conv(x.a.abs(), x.c, cur);
      if (v == null) return null;
      t += v;
    }
    return t;
  }

  /// Люди, получившие ЗП в этом месяце без оклада.
  List<Person> salNoOklad() {
    final now = DateTime.now();
    final key = now.year * 12 + now.month - 1;
    final ids = {for (final o in ops) if (o.type == T.sal && o.active && salKey(o) == key) o.who};
    return people.where((p) => ids.contains(p.id) && p.sal == null).toList();
  }

  Map<String, double> balance({int? until}) {
    final b = <String, double>{};
    for (final o in act) {
      if (until != null && o.t > until) continue;
      if (o.legacy) continue; // старый долг: деньги ушли до Vault, остаток уже их учитывает
      if (o.lent) continue; // деньги дал коллега, сейф был закрыт: остаток не меняется
      for (final x in o.amt) {
        _add(b, x.c, x.a);
      }
    }
    return b;
  }

  /// Что станет с остатком после записи: валюты, которые уйдут в минус (валюта → остаток после).
  static Map<String, double> minusAfter(Map<String, double> bal, Op o) {
    final out = <String, double>{};
    if (o.lent || o.legacy) return out;
    final after = Map<String, double>.from(bal);
    for (final x in o.amt) {
      _add(after, x.c, x.a);
    }
    for (final x in o.amt) {
      final v = after[x.c] ?? 0;
      if (x.a < 0 && v < -0.004) out[x.c] = v;
    }
    return out;
  }

  /// Когда остаток по валюте ушёл в минус и после какой записи (для красной плашки CEO). null — минуса нет.
  ({Op op, double before, double after})? minusSince(String cur) {
    final list = act.where((o) => !o.legacy && !o.lent && o.amt.any((x) => x.c == cur)).toList()..sort((a, b) => a.t.compareTo(b.t));
    var v = 0.0;
    ({Op op, double before, double after})? hit;
    for (final o in list) {
      final was = v;
      for (final x in o.amt) {
        if (x.c == cur) v += x.a;
      }
      if (v < -0.004 && was >= -0.004) hit = (op: o, before: was, after: v);
      if (v >= -0.004) hit = null;
    }
    return v < -0.004 ? hit : null;
  }

  // ---------- месячный лимит (ставит CEO) ----------
  /// Есть ли у человека месячный лимит: тогда «себе» — не долг, а списание с баланса.
  bool hasMl(String id) {
    final p = person(id);
    return p != null && p.ml != null && p.ml! > 0 && p.mlFrom != null;
  }

  static int _ym(int t) {
    final d = DateTime.fromMillisecondsSinceEpoch(t);
    return d.year * 100 + d.month;
  }

  static int _ymStart(int ym) => DateTime(ym ~/ 100, ym % 100).millisecondsSinceEpoch;

  /// Взятое «себе» в $: манаты — по курсу дня выдачи (o.rk), если его нет — по нынешнему.
  double _selfUsd(Op o, Map<String, Rate> r) {
    var u = 0.0;
    for (final x in o.amt) {
      final k = x.c == 'USD' ? 1.0 : (x.c == 'TMT' && o.rk != null && o.rk! > 0 ? o.rk! : r[x.c]?.v);
      if (k != null && k > 0) u += x.a / k;
    }
    return u;
  }

  /// Месячный лимит по шагам: (запись, баланс до, баланс после). 1-го числа каждого месяца на баланс приходит лимит.
  /// Учитываются «себе в долг» и «вернул долг» с месяца, с которого считаем.
  List<(Op, double, double)> mlSteps(String id, {int? now}) {
    final p = person(id);
    if (p == null || !hasMl(id)) return [];
    final r = rates();
    final start = _ymStart(p.mlFrom!);
    final until = now ?? 8640000000000000;
    final list = act.where((o) => o.owner == id && o.t >= start && o.t <= until && ((o.type == T.take && o.pur == 'Личное') || o.type == T.ret)).toList()
      ..sort((a, b) => a.t.compareTo(b.t));
    var bal = p.mlStart, ym = p.mlFrom!;
    bal += p.ml!;
    final out = <(Op, double, double)>[];
    for (final o in list) {
      final oym = _ym(o.t);
      while (ym < oym) {
        ym = ym % 100 == 12 ? (ym ~/ 100 + 1) * 100 + 1 : ym + 1;
        bal += p.ml!;
      }
      final was = bal;
      bal += _selfUsd(o, r);
      out.add((o, was, bal));
    }
    return out;
  }

  /// Баланс месячного лимита сейчас, $: плюс — остаток, минус — долг. null — лимита нет.
  double? mlBal(String id, {int? now}) {
    final p = person(id);
    if (p == null || !hasMl(id)) return null;
    final steps = mlSteps(id, now: now);
    var bal = steps.isEmpty ? p.mlStart + p.ml! : steps.last.$3;
    var ym = steps.isEmpty ? p.mlFrom! : _ym(steps.last.$1.t);
    if (steps.isEmpty) ym = p.mlFrom!;
    final cur = _ym(now ?? DateTime.now().millisecondsSinceEpoch);
    if (cur < p.mlFrom!) return p.mlStart;
    while (ym < cur) {
      ym = ym % 100 == 12 ? (ym ~/ 100 + 1) * 100 + 1 : ym + 1;
      bal += p.ml!;
    }
    return bal;
  }

  /// Как запись «себе» делится: в пределах баланса — «заработная плата», сверх — «долг сверх лимита», $.
  (double, double)? mlSplit(Op o) {
    if (!hasMl(o.owner) || o.type != T.take || o.pur != 'Личное') return null;
    for (final s in mlSteps(o.owner)) {
      if (s.$1.id != o.id) continue;
      final took = s.$2 - s.$3;
      final within = took <= 0 ? 0.0 : (s.$2 <= 0 ? 0.0 : (s.$2 >= took ? took : s.$2));
      return (within, took - within);
    }
    return null;
  }

  PStat pstat(String id, {int? now}) {
    final d = <String, double>{}, v = <String, double>{}, xm = <String, double>{};
    var overdue = false;
    final n = now ?? DateTime.now().millisecondsSinceEpoch;
    for (final o in act.where((o) => o.owner == id)) {
      if (o.type == T.take && o.pur == 'Личное') {
        for (final x in o.amt) {
          _add(d, x.c, -x.a);
        }
        if (o.due != null && o.due! < n) overdue = true;
      }
      if (o.type == T.ret) {
        for (final x in o.amt) {
          _add(d, x.c, -x.a);
        }
      }
      if (o.type == T.take && o.pur == 'Подотчёт') {
        for (final x in o.amt) {
          _add(v, x.c, -x.a);
        }
      }
      if (o.type == T.rep) {
        for (final x in o.amt) {
          _add(v, x.c, -x.a);
        }
        if (o.spent != null) _add(v, o.spent!.c, -o.spent!.a);
      }
      if (o.type == T.take && o.pur == 'Обмен' && exchReturn(o) == null) {
        for (final x in o.amt) {
          _add(xm, x.c, -x.a);
        }
      }
    }
    final b = mlBal(id, now: now);
    if (b != null) {
      // Месячный лимит: «себе» списывается с баланса, долг — только то, что сверх (в $).
      d
        ..clear()
        ..addAll({if (b < -0.004) 'USD': -b});
      overdue = false;
    }
    final over = overdue && d.values.any((a) => a > 0.004);
    return PStat(d, v, over, xm);
  }

  // ---------- обмен через человека ----------
  /// Возврат с обмена к записи «взял на обмен».
  Op? exchReturn(Op take) {
    for (final o in ops) {
      if (o.xOf == take.id && o.active) return o;
    }
    return null;
  }

  /// Взятое на обмен и ещё не возвращённое.
  List<Op> openExch([String? who]) =>
      act.where((o) => o.type == T.take && o.pur == 'Обмен' && (who == null || o.owner == who) && exchReturn(o) == null).toList()..sort((a, b) => a.t.compareTo(b.t));

  /// Курс сделки (ман за 1 \$) для возврата с обмена; null — не обмен ман ↔ \$.
  double? dealRate(Op ret) {
    if (ret.xOf == null) return null;
    final take = ops.where((o) => o.id == ret.xOf).firstOrNull;
    if (take == null || take.amt.isEmpty || ret.amt.isEmpty) return null;
    final a = take.amt.first, b = ret.amt.first;
    final u = a.c == 'USD' ? a.a.abs() : (b.c == 'USD' ? b.a.abs() : 0.0);
    final z = a.c == 'TMT' ? a.a.abs() : (b.c == 'TMT' ? b.a.abs() : 0.0);
    if (u <= 0 || z <= 0) return null;
    return z / u;
  }

  // ---------- займ в кассу ----------
  /// Все займы (новые сверху).
  /// Сюда же «Занял у коллеги»: компания должна коллеге, возврат — как по займу.
  List<Op> loans() => sorted().where((o) => o.type == T.loan && o.active && o.rev == null && !voided(o)).toList();

  /// Займы у коллег (сборка 42): отдельно от кассы — сейф и журнал кассы их не видят.
  List<Op> colLoans() => sorted().where((o) => o.lent && o.active && o.rev == null && !voided(o) && o.fixedBy == null).toList();

  /// Займ у коллеги ещё не отдали.
  bool colOpen(Op l) => l.clDone == null && loanLeft(l) > 0;

  /// Сколько компания должна коллегам, по валютам.
  Map<String, double> colOwed() {
    final w = <String, double>{};
    for (final l in colLoans().where(colOpen)) {
      _add(w, l.amt.first.c, loanLeft(l));
    }
    return w;
  }

  /// У кого заняли: для займа — как вписали, для коллеги — его имя.
  String lenderOf(Op l) => l.lentBy != null ? nm(l.lentBy!) : (l.lender ?? '');

  /// Возвраты по займу (старые сверху).
  List<Op> loanPays(Op l) => act.where((o) => o.type == T.lret && o.loanOf == l.id && o.rev == null && !voided(o)).toList()..sort((a, b) => a.t.compareTo(b.t));

  /// Сколько возвращено в валюте займа: возврат в другой валюте записан с суммой в валюте займа (leq).
  double loanPaid(Op l) => loanPays(l).fold<double>(0, (t, o) => t + (o.leq != null && o.leq!.c == l.amt.first.c ? o.leq!.a.abs() : (o.amt.isEmpty || o.amt.first.c != l.amt.first.c ? 0 : o.amt.first.a.abs())));

  /// Сколько осталось вернуть (0 — займ закрыт).
  double loanLeft(Op l) {
    if (l.amt.isEmpty || l.clDone != null) return 0;
    final left = l.amt.first.a.abs() - loanPaid(l);
    return left > 0.004 ? left : 0;
  }

  bool loanOverdue(Op l, {int? now}) => l.due != null && loanLeft(l) > 0 && l.due! < (now ?? DateTime.now().millisecondsSinceEpoch);

  /// Открытые займы: компания должна.
  List<Op> loansOpen() => loans().where((l) => loanLeft(l) > 0).toList();

  /// Сколько компания должна по займам, по валютам.
  Map<String, double> loansOwed() {
    final w = <String, double>{};
    for (final l in loansOpen()) {
      _add(w, l.amt.first.c, loanLeft(l));
    }
    return w;
  }

  /// Сколько компания должна CEO.
  Map<String, double> oweCeo() {
    final w = <String, double>{};
    for (final o in act) {
      if (o.type == T.ceo && (o.kind == 'Долг' || o.kind == 'Возврат долга')) {
        for (final x in o.amt) {
          _add(w, x.c, x.a);
        }
      }
      if (o.type == T.sal && o.pay == 'ceo' && o.ceoDebt && o.pa != null) _add(w, o.pa!.c, o.pa!.a);
    }
    return w;
  }

  /// Курсы к доллару: последний обмен с долларом, иначе ручной курс (cfg.rates).
  Map<String, Rate> rates() {
    final r = <String, Rate>{'USD': const Rate(1, 0, 'base')};
    final ex = act.where((o) => (o.type == T.exch || (o.xOf != null && o.done)) && o.rev == null && !voided(o)).toList()..sort((a, b) => a.t.compareTo(b.t));
    for (final o in ex) {
      if (o.xOf != null) {
        final k = dealRate(o);
        if (k != null) r['TMT'] = Rate(k, o.t, 'exch');
        continue;
      }
      Amt? u, z;
      for (final x in o.amt) {
        if (x.c == 'USD') {
          u = x;
        } else {
          z = x;
        }
      }
      if (u != null && z != null && u.a != 0) r[z.c] = Rate((z.a / u.a).abs(), o.t, 'exch');
    }
    final man = (cfg['rates'] as Map?) ?? {};
    // Курс дня от менеджера: действует, если вписан позже последнего обмена.
    man.forEach((c, v) {
      if (v is! Map) return;
      final k = (v['v'] as num?)?.toDouble();
      final t = (v['t'] as num?)?.toInt() ?? 0;
      if (k == null || k <= 0) return;
      final ex = r[c];
      if (ex == null || ex.src != 'exch' || t > ex.t) r[c as String] = Rate(k, t, 'manual');
    });
    return r;
  }

  /// Сумма по валютам в долларах; валюты без курса пропускаются.
  double toUsd(Map<String, double> m, [Map<String, Rate>? rs]) {
    final r = rs ?? rates();
    var t = 0.0;
    m.forEach((c, a) {
      final k = r[c];
      if (k != null && k.v > 0) t += a / k.v;
    });
    return t;
  }

  /// Валюты без курса к доллару (их нет в общей сумме).
  List<String> noRate(Map<String, double> m) {
    final r = rates();
    return m.entries.where((e) => e.value.abs() > 0.004 && !r.containsKey(e.key)).map((e) => e.key).toList();
  }

  /// Сколько человек держит у себя (личный долг + подотчёт), в долларах.
  /// На руках в \$: манаты — по курсу дня, когда их брали (средний по взятому), а не по сегодняшнему.
  double heldUsd(String id) {
    final s = pstat(id);
    final m = <String, double>{};
    for (final x in [s.d, s.v, s.x]) {
      x.forEach((c, a) {
        if (a > 0) _add(m, c, a);
      });
    }
    final r = rates();
    final k = takeRate(id);
    if (k != null) r['TMT'] = Rate(k, 0, 'take');
    return toUsd(m, r);
  }

  /// Средний курс (ман за 1 \$), по которому человек брал манаты; null — не брал или курс неизвестен.
  double? takeRate(String id) {
    var a = 0.0, u = 0.0;
    for (final o in act.where((o) => o.owner == id && o.type == T.take)) {
      final k = o.rk;
      if (k == null || k <= 0) continue;
      for (final x in o.amt) {
        if (x.c == 'TMT' && x.a < 0) {
          a += -x.a;
          u += -x.a / k;
        }
      }
    }
    return u > 0 ? a / u : null;
  }

  // ---------- курсы: учётный и история ----------
  /// Учётный курс CEO для расчётной суммы; null — не задан.
  Rate? acctRate() {
    final m = cfg['acct'];
    if (m is! Map) return null;
    final v = (m['v'] as num?)?.toDouble();
    if (v == null || v <= 0) return null;
    return Rate(v, (m['t'] as num?)?.toInt() ?? 0, 'acct');
  }

  /// Курсы для расчётной суммы: манат — по учётному курсу, если он задан.
  Map<String, Rate> estRates() {
    final r = rates();
    final a = acctRate();
    if (a != null) r['TMT'] = a;
    return r;
  }

  /// Расчётная сумма в \$ (оценка, не факт).
  double estUsd(Map<String, double> m) => toUsd(m, estRates());

  /// История курса дня: вписанные менеджером и обмены, по времени. (время, курс, кто или «обмен»)
  List<(int, double, String)> rateLog() {
    final out = <(int, double, String)>[];
    final log = cfg['rateLog'];
    if (log is List) {
      for (final x in log) {
        if (x is Map && x['v'] is num && x['t'] is num) out.add(((x['t'] as num).toInt(), (x['v'] as num).toDouble(), (x['by'] ?? '') as String));
      }
    }
    for (final o in act.where((o) => (o.type == T.exch || (o.xOf != null && o.done)) && o.rev == null && !voided(o))) {
      double? k;
      if (o.xOf != null) {
        k = dealRate(o);
      } else {
        Amt? u, z;
        for (final x in o.amt) {
          if (x.c == 'USD') {
            u = x;
          } else if (x.c == 'TMT') {
            z = x;
          }
        }
        if (u != null && z != null && u.a != 0) k = (z.a / u.a).abs();
      }
      if (k != null) out.add((o.t, k, o.xOf != null ? 'обмен · ${nm(o.who)}' : 'обмен'));
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return out;
  }

  List<String> dealers() {
    final s = <String>{};
    for (final o in ops) {
      if (o.dealer != null && o.dealer!.isNotEmpty && o.dealer != 'без имени') s.add(o.dealer!);
    }
    return s.toList();
  }

  String title(Op o) {
    var t = _title(o);
    if (o.via != null && o.via != o.who) t = txf('{0} · через {1}', [t, nm(o.via!)]);
    if (o.rev != null) return txf('Сторно: {0}', [t]);
    if (o.fixOf != null) return t + tx(' · исправление');
    return t;
  }

  String _title(Op o) {
    final w = nm(o.who);
    switch (o.type) {
      case T.open:
        return tx('Стартовый остаток');
      case T.take:
        return txf('{0} · из кассы · {1}', [w, tx(purTitle(o.pur))]);
      case T.put:
        return txf('{0} · в кассу · {1}', [w, tx(srcTitle(o.src))]) + (o.dirn != null ? ' · ${tx(o.dirn!)}' : '');
      case T.ret:
        return txf('{0} вернул долг', [w]);
      case T.rep:
        return txf('{0} · отчёт по подотчёту', [w]);
      case T.exch:
        return txf('Обмен у {0} · {1}', [o.dealer, rateTxt(o.amt[0], o.amt[1])]);
      case T.xfer:
        return tx('Передача из другой кассы');
      case T.ceo:
        return txf('{0} · {1} · {2}', [w, tx(o.dir == 'in' ? 'в кассу' : 'из кассы'), tx(o.kind ?? '')]);
      case T.sal:
        return txf('{0} · {1} за {2}', [w, tx(o.kind ?? '').toLowerCase(), tx(o.month ?? '').toLowerCase()]) + (o.pay == 'ceo' ? tx(' · лично от CEO') : '');
      case T.loan:
        return txf('Займ в кассу · {0}', [o.lender ?? '']);
      case T.lret:
        final ln = op(o.loanOf);
        return txf(ln != null && ln.lent ? 'Возврат займа коллеге · {0}' : 'Возврат займа · {0}', [ln == null ? '' : lenderOf(ln)]);
    }
    return o.type;
  }

  /// Сводка за период для отчёта.
  Summary summary(int s, int e) {
    final st = <String, double>{}, inn = <String, double>{}, out = <String, double>{}, end = <String, double>{};
    for (final o in act) {
      if (o.t > e) continue;
      for (final x in o.amt) {
        _add(end, x.c, x.a);
        if (o.t < s || o.type == T.open) {
          _add(st, x.c, x.a);
        } else if (o.type != T.exch) {
          if (x.a > 0) {
            _add(inn, x.c, x.a);
          } else {
            _add(out, x.c, x.a);
          }
        }
      }
    }
    final list = act.where((o) => o.t >= s && o.t <= e && o.type != T.open).toList()..sort((a, b) => b.t.compareTo(a.t));
    final took = <String, Map<String, double>>{};
    for (final o in list.where((o) => o.type == T.take || o.type == T.sal)) {
      for (final x in o.amt) {
        _add(took.putIfAbsent(o.who, () => {}), x.c, -x.a);
      }
    }
    return Summary(st, inn, out, end, list, took);
  }
}

String rateTxt(Amt g, Amt r) {
  final k = (r.a / g.a).abs();
  final v = k >= 1 ? k : 1 / k;
  final s = numTxt(v);
  return k >= 1 ? '1 ${cl(g.c)} = $s ${cl(r.c)}' : '1 ${cl(r.c)} = $s ${cl(g.c)}';
}

/// Число без лишних нулей: 18 → «18», 19,5 → «19,5».
String numTxt(double v) {
  final r = (v * 1000).round() / 1000;
  if (r == r.roundToDouble()) return r.round().toString();
  return r.toString().replaceAll('.', ',');
}

class Rate {
  final double v; // сколько единиц валюты за 1 $
  final int t;
  final String src; // exch / manual / base
  const Rate(this.v, this.t, this.src);
}

class Summary {
  final Map<String, double> st, inn, out, end;
  final List<Op> ops;
  final Map<String, Map<String, double>> took;
  Summary(this.st, this.inn, this.out, this.end, this.ops, this.took);
}
