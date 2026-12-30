import 'package:flutter_test/flutter_test.dart';
import 'package:kassa/i18n_core.dart';
import 'package:kassa/i18n_data.dart';
import 'package:kassa/link.dart';
import 'package:kassa/models.dart';

Op op(String type, List<Amt> amt, {String who = 'fm', String? pur, int? due, Amt? spent, String? kind, String st = 'ok'}) =>
    Op(id: '${type}_${amt.length}_$who', t: 1000, by: 'fm', who: who, type: type, amt: amt, pur: pur, due: due, spent: spent, kind: kind, st: st);

void main() {
  test('остаток по валютам, обмен и отмена', () {
    final d = AppData(ops: [
      op(T.open, [const Amt('TMT', 1000), const Amt('USD', 500)]),
      op(T.exch, [const Amt('USD', -100), const Amt('TMT', 1950)]),
      op(T.take, [const Amt('TMT', -300)], who: 'emp2', pur: 'Личное'),
      op(T.put, [const Amt('TMT', 99999)], st: 'cancelled'),
    ]);
    final b = d.balance();
    expect(b['TMT'], 1000 + 1950 - 300);
    expect(b['USD'], 400);
  });

  test('долг и подотчёт человека', () {
    final d = AppData(ops: [
      op(T.take, [const Amt('USD', -300)], who: 'emp2', pur: 'Личное', due: 10),
      op(T.ret, [const Amt('USD', 100)], who: 'emp2'),
      op(T.take, [const Amt('TMT', -2000)], who: 'emp3', pur: 'Подотчёт'),
      op(T.rep, [const Amt('TMT', 350)], who: 'emp3', spent: const Amt('TMT', 1650)),
    ]);
    final v = d.pstat('emp2', now: 20);
    expect(v.d['USD'], 200);
    expect(v.over, isTrue);
    final m = d.pstat('emp3');
    expect(m.v['TMT'], 0);
  });

  test('долг компании перед CEO', () {
    final d = AppData(ops: [
      op(T.ceo, [const Amt('USD', 5000)], who: 'boss', kind: 'Долг'),
      op(T.ceo, [const Amt('USD', -2000)], who: 'boss', kind: 'Возврат долга'),
      op(T.ceo, [const Amt('USD', 700)], who: 'boss', kind: 'Вклад'),
    ]);
    expect(d.oweCeo()['USD'], 3000);
  });

  test('сохранение и чтение', () {
    final d = AppData(ops: [op(T.take, [const Amt('TMT', -5)], who: 'emp2', pur: 'Личное', due: 99)]);
    final back = AppData.fromJson(d.toJson());
    expect(back.ops.single.due, 99);
    expect(back.people.length, 0);
    expect(back.balance()['TMT'], -5);
  });

  test('формат чисел', () {
    expect(fmtNum(1234567.5), '1\u00A0234\u00A0567,50');
    expect(money(-300, 'USD'), '−300 \$');
    expect(parseNum('1 250,5'), 1250.5);
  });

  test('обращения, отчёты и права сохраняются', () {
    final d = AppData(
      people: [Person(id: 'adm', n: 'A', rights: 'admin'), Person(id: 'emp', n: 'E')],
      tickets: [Ticket(id: 't1', t: 1, who: 'emp', topic: 'Вопрос', text: 'x')],
      reports: [Report(id: 'r1', t: 2, per: 'Неделя', s: 0, e: 1, c: 'ок')],
    );
    final b = AppData.fromJson(d.toJson());
    expect(b.tickets.single.who, 'emp');
    expect(b.reports.single.c, 'ок');
    expect(b.person('adm')!.rights, 'admin');
    expect(b.person('emp')!.rights, 'employee');
    expect(Person.fromJson({'id': 'x', 'n': 'М'}).rights, 'employee');
    expect(b.firstWith('admin')!.id, 'adm');
  });

  test('курсы и сумма в долларах', () {
    final d = AppData(ops: [
      op(T.open, [const Amt('TMT', 1950), const Amt('USD', 100), const Amt('RUB', 8000)]),
      op(T.exch, [const Amt('USD', -100), const Amt('TMT', 1950)]),
    ], cfg: {
      'rates': {'RUB': {'v': 80, 't': 1}, 'TMT': {'v': 1, 't': 1}}
    });
    final r = d.rates();
    expect(r['TMT']!.v, 19.5);
    expect(r['TMT']!.src, 'exch');
    expect(r['RUB']!.src, 'manual');
    // 3900 ман / 19,5 = 200 $, 0 $, 8000 ₽ / 80 = 100 $
    expect(d.toUsd(d.balance()).round(), 300);
    expect(numTxt(18.0), '18');
    expect(numTxt(19.5), '19,5');
    expect(rateTxt(const Amt('USD', -100), const Amt('TMT', 1800)), '1 \$ = 18 ман');
  });

  test('лимит в долларах: сколько человек держит', () {
    final d = AppData(people: [Person(id: 'e', n: 'E', lim: {'USD': 300, 'TMT': 5000})], ops: [
      op(T.exch, [const Amt('USD', -100), const Amt('TMT', 2000)]),
      op(T.take, [const Amt('TMT', -2000)], who: 'e', pur: 'Личное'),
      op(T.take, [const Amt('USD', -50)], who: 'e', pur: 'Подотчёт'),
    ]);
    expect(d.person('e')!.limUsd, 300);
    expect(d.heldUsd('e').round(), 150);
  });

  test('черновик диктофона, отчёты Excel и записи сохраняются', () {
    final d = AppData(
      ops: [Op(id: 'd1', t: 1, by: 'e', who: 'e', type: T.take, amt: [const Amt('USD', -50)], st: 'draft', remind: true)],
      xls: [Xls(id: 'w-1', kind: 'w', label: 'Неделя', s: 1, e: 2)],
      clips: {'d1': ['/x/a.m4a']},
    );
    final b = AppData.fromJson(d.toJson());
    expect(b.ops.single.st, 'draft');
    expect(b.ops.single.remind, isTrue);
    expect(b.balance()['USD'], -50); // «не оформлено» сразу меняет остаток
    expect(b.xls.single.st, 'wait');
    expect(b.clips['d1'], ['/x/a.m4a']);
    expect(statusNames['draft'], 'не оформлено');
  });

  test('взял для другого: долг на взявшем, пока получатель не подтвердил', () {
    final o = Op(id: 'f', t: 1, by: 'a', who: 'b', via: 'a', type: T.take, pur: 'Личное', amt: [const Amt('USD', -100)]);
    final d = AppData(ops: [o]);
    expect(d.pstat('a').d['USD'], 100);
    expect(d.pstat('b').d['USD'], isNull);
    o.ack = true;
    expect(d.pstat('b').d['USD'], 100);
    expect(d.pstat('a').d['USD'], isNull);
    expect(d.title(o).contains('через'), isTrue);
  });

  test('люди по иерархии', () {
    final d = AppData(people: [
      Person(id: 'e2', n: 'Яков'),
      Person(id: 't', n: 'Борис', rights: 'treasurer'),
      Person(id: 'e1', n: 'Алим'),
      Person(id: 'a', n: 'Вера', rights: 'admin'),
      Person(id: 'c', n: 'Глеб', rights: 'ceo'),
    ]);
    expect(d.ranked().map((p) => p.id).toList(), ['c', 'a', 't', 'e1', 'e2']);
  });

  test('старый долг не меняет сейф; контекст сохраняется', () {
    final o = Op(id: 'l', t: 1, by: 'f', who: 'e', type: T.take, pur: 'Личное', st: 'ok', legacy: true, amt: [const Amt('USD', -70)]);
    final k = Op(id: 'k', t: 2, by: 'e', who: 'e', type: T.take, pur: 'Подотчёт', amt: [const Amt('TMT', -100)], items: [Item('химия', 60), Item('тряпки', 30)]);
    final d = AppData.fromJson(AppData(ops: [o, k]).toJson());
    expect(d.balance()['USD'], isNull);
    expect(d.pstat('e').d['USD'], 70);
    expect(d.ops.last.items.length, 2);
    expect(d.ops.last.items.first.n, 'химия');
  });

  test('сторно: обратная запись гасит исходную, ждущее CEO не считается', () {
    final o = Op(id: 'o', t: 10, by: 'f', who: 'e', type: T.take, pur: 'Личное', st: 'ok', amt: [const Amt('USD', -500)], fixedBy: 'n');
    final s = Op(id: 's', t: 10, by: 'f', who: 'e', type: T.take, pur: 'Личное', st: 'ok', amt: [const Amt('USD', 500)], rev: 'o');
    final n = Op(id: 'n', t: 10, by: 'f', who: 'e', type: T.take, pur: 'Личное', st: 'ok', amt: [const Amt('USD', -50)], fixOf: 'o');
    final d = AppData.fromJson(AppData(ops: [o, s, n]).toJson());
    expect(d.balance()['USD'], -50);
    expect(d.pstat('e').d['USD'], 50);
    expect(d.voided(d.op('o')!), isTrue);
    expect(d.title(d.op('s')!).startsWith('Сторно'), isTrue);
    d.op('s')!.st = 'fixwait';
    d.op('n')!.st = 'fixwait';
    expect(d.balance()['USD'], -500);
    expect(d.voided(d.op('o')!), isFalse);
    expect(d.fixWaiting().map((x) => x.id), ['n']);
  });

  test('сторно обмена не меняет курс; отчёт закрывает период', () {
    final e = Op(id: 'e', t: 5, by: 'f', who: 'f', type: T.exch, st: 'ok', amt: [const Amt('USD', -100), const Amt('TMT', 1950)], fixedBy: 'r');
    final r = Op(id: 'r', t: 5, by: 'f', who: 'f', type: T.exch, st: 'ok', amt: [const Amt('USD', 100), const Amt('TMT', -1950)], rev: 'e');
    final d = AppData(ops: [e, r], reports: [Report(id: 'p', t: 9, per: 'x', s: 1, e: 6)]);
    expect(d.rates()['TMT'], isNull);
    expect(d.inReport(5), isTrue);
    expect(d.inReport(7), isFalse);
    expect(rateTxt(r.amt[0], r.amt[1]).contains('-'), isFalse);
  });

  test('переводы: подстановки и все языки', () {
    appLang = 'en';
    expect(tx('Главная'), 'Home');
    expect(txf('Версия {0} · сборка {1}', ['1.0', 24]), 'Version 1.0 · build 24');
    appLang = 'tk';
    expect(tx('Главная'), 'Baş sahypa');
    appLang = 'uz';
    expect(tx('Нет такого'), 'Нет такого');
    appLang = 'ru';
    expect(tx('Главная'), 'Главная');
    expect(kTr['en']!.length, kTr['tk']!.length);
    expect(kTr['en']!.length, kTr['uz']!.length);
  });

  test('остаток расхода и возврат', () {
    final e = Op(id: 'e', t: 10, by: 'a', who: 'a', type: T.take, pur: 'Расход компании', st: 'ok', amt: [const Amt('TMT', -1800)], items: [Item('Печь', 900), Item('Меси', 700)]);
    final d = AppData(ops: [e]);
    expect(d.leftover(e), 200);
    expect(d.leftoverOpen().length, 1);
    d.ops.add(Op(id: 'r', t: 11, by: 'a', who: 'a', type: T.put, src: 'Возврат', st: 'pend', amt: [const Amt('TMT', 200)], retOf: 'e'));
    expect(d.returned(e), 200);
    expect(d.leftoverOpen(), isEmpty);
    expect(d.balance()['TMT'], -1600);
  });

  test('оклад: ЗП за месяц в валюте оклада', () {
    final t = DateTime(2026, 12, 20).millisecondsSinceEpoch;
    final d = AppData(people: [Person(id: 'e', n: 'E', sal: const Amt('TMT', 5000))], ops: [
      Op(id: 's1', t: t, by: 'f', who: 'e', type: T.sal, kind: 'Аванс', month: 'Декабрь', pay: 'safe', st: 'ok', amt: [const Amt('TMT', -2000)]),
      Op(id: 's2', t: t, by: 'f', who: 'e', type: T.sal, kind: 'Зарплата', month: 'Ноябрь', pay: 'safe', st: 'ok', amt: [const Amt('TMT', -5000)]),
    ]);
    expect(d.salTaken('e', d.salKeyFor(t, 'Декабрь'), 'TMT'), 2000);
    expect(d.salKeyFor(DateTime(2027, 1, 3).millisecondsSinceEpoch, 'Декабрь'), d.salKeyFor(t, 'Декабрь'));
    expect(d.salNoOklad(), isEmpty);
    expect(Person.fromJson(d.people.first.toJson()).sal!.a, 5000);
  });

  test('связь: контакты человека, номера 1 и 2', () {
    final p = Person(id: 'a', n: 'A', cn: [Contact('tel', '+993 61 00-00-01'), Contact('wa', '1'), Contact('tel', '+99362000002', false), Contact('tg', '@aziz')]);
    final q = Person.fromJson(p.toJson());
    expect(q.cn.length, 4);
    expect(q.phones, ['+993 61 00-00-01', '+99362000002']);
    expect(phoneOf(q, '1'), '+993 61 00-00-01');
    expect(phoneOf(q, '3'), isNull);
    expect(digits(phoneOf(q, '2')!), '99362000002');
    expect(q.cn[2].pin, isFalse);
    expect(Person.fromJson({'id': 'b', 'n': 'B'}).cn, isEmpty);
  });

  test('обмен через человека: висит, закрывается, курс сделки', () {
    final take = Op(id: 'x1', t: 100, by: 'e', who: 'e', type: T.take, amt: [const Amt('USD', -100)], pur: 'Обмен', st: 'ok', rk: 18);
    final d = AppData(ops: [op(T.open, [const Amt('USD', 1000)]), take]);
    expect(d.openExch('e').length, 1);
    expect(d.pstat('e').x['USD'], 100);
    final back = Op(id: 'x2', t: 200, by: 'e', who: 'e', type: T.put, amt: [const Amt('TMT', 1830)], src: 'Обмен', xOf: 'x1', st: 'pend');
    d.ops.add(back);
    expect(d.openExch('e'), isEmpty);
    expect(d.pstat('e').x.values.every((v) => v.abs() < 0.001), isTrue);
    expect(d.dealRate(back), closeTo(18.3, 0.001));
    expect(d.balance()['USD'], 900);
    expect(d.balance()['TMT'], 1830);
    // пока менеджер не подтвердил, курс сделки не становится курсом дня
    expect(d.rates()['TMT'], isNull);
    back.st = 'ok';
    expect(d.rates()['TMT']!.v, closeTo(18.3, 0.001));
  });

  test('расчётная сумма по учётному курсу, курс дня её не трогает', () {
    final d = AppData(ops: [op(T.open, [const Amt('USD', 1050), const Amt('TMT', 9000)])], cfg: {
      'rates': {'TMT': {'v': 20, 't': 5}},
      'acct': {'v': 18, 't': 1},
    });
    expect(d.estUsd(d.balance()), closeTo(1550, 0.01));
    d.cfg['rates'] = {'TMT': {'v': 25, 't': 6}};
    expect(d.estUsd(d.balance()), closeTo(1550, 0.01));
    d.cfg.remove('acct');
    expect(d.estUsd(d.balance()), closeTo(1050 + 9000 / 25, 0.01));
  });

  test('долг в манатах в \$ — по курсу дня выдачи', () {
    final t = Op(id: 't1', t: 100, by: 'e', who: 'e', type: T.take, amt: [const Amt('TMT', -3400)], pur: 'Личное', st: 'ok', rk: 17);
    final d = AppData(ops: [t], cfg: {'rates': {'TMT': {'v': 13, 't': 5}}});
    expect(d.heldUsd('e'), closeTo(200, 0.01));
  });

  test('история курса: вписанные и обмены по времени', () {
    final d = AppData(ops: [op(T.exch, [const Amt('USD', -100), const Amt('TMT', 1810)])], cfg: {
      'rateLog': [
        {'t': 500, 'v': 17.8, 'by': 'Мердан'},
        {'t': 2000, 'v': 18.3, 'by': 'Мердан'},
      ],
    });
    final log = d.rateLog();
    expect(log.map((x) => x.$2).toList(), [17.8, 18.1, 18.3]);
  });

  test('карточка человека: отметка времени контактов сохраняется', () {
    final p = Person(id: 'a', n: 'A', cn: [Contact('tel', '1')], cnT: 77);
    expect(Person.fromJson(p.toJson()).cnT, 77);
    expect(Person.fromJson({'id': 'b', 'n': 'B'}).cnT, 0);
  });

  test('займ в кассу: остаток, возврат частями и в другой валюте, закрытие', () {
    final l = Op(id: 'L1', t: 1000, by: 'fm', who: 'fm', type: T.loan, amt: [const Amt('USD', 2000)], st: 'self', lender: 'Ахмет', due: 5000, retAny: true);
    final p1 = Op(id: 'P1', t: 2000, by: 'fm', who: 'fm', type: T.lret, amt: [const Amt('USD', -800)], st: 'self', loanOf: 'L1');
    final p2 = Op(id: 'P2', t: 3000, by: 'fm', who: 'fm', type: T.lret, amt: [const Amt('TMT', -3600)], st: 'self', loanOf: 'L1', leq: const Amt('USD', 200));
    final d = AppData(ops: [op(T.open, [const Amt('USD', 100)]), l, p1, p2]);
    expect(d.balance()['USD'], 100 + 2000 - 800);
    expect(d.balance()['TMT'], -3600);
    expect(d.loanLeft(l), 1000);
    expect(d.loansOwed(), {'USD': 1000});
    expect(d.loanOverdue(l, now: 6000), isTrue);
    expect(d.loanOverdue(l, now: 4000), isFalse);
    expect(d.whoName(p1), 'Ахмет');
    expect(d.pstat('fm').d.isEmpty, isTrue); // займ не личный долг менеджера
    final back = Op.fromJson(p2.toJson());
    expect(back.leq?.a, 200);
    expect(Op.fromJson(l.toJson()).lender, 'Ахмет');
    d.ops.add(Op(id: 'P3', t: 4000, by: 'fm', who: 'fm', type: T.lret, amt: [const Amt('USD', -1000)], st: 'self', loanOf: 'L1'));
    expect(d.loanLeft(l), 0);
    expect(d.loansOpen(), isEmpty);
    expect(d.loanOverdue(l, now: 9000), isFalse);
  });

  test('Связь: личная записная книжка поверх стартового набора', () {
    final boss = Person(id: 'boss', n: 'B', cn: [Contact('tel', '+99361')]);
    final d = AppData(people: [boss]);
    expect(d.contactsOf(boss).first.v, '+99361');
    d.pcn['boss'] = [Contact('tel', '+99365'), Contact('wa', '1')];
    expect(d.contactsOf(boss).length, 2);
    final back = AppData.fromJson(d.toJson());
    expect(back.contactsOf(back.people.first).first.v, '+99365');
  });

  test('отменённая запись не ждёт «получил»', () {
    final o = Op(id: 'x', t: 1, by: 'a', who: 'b', via: 'a', type: T.take, pur: 'Личное', st: 'cancelled');
    expect(o.waitAck, isFalse);
  });

  test('занял у коллеги: сейф не меняется, компания должна коллеге, возврат уменьшает остаток', () {
    final d = AppData(ops: [
      op(T.open, [const Amt('TMT', 468)]),
      Op(id: 'l1', t: 2000, by: 'az', who: 'az', type: T.take, pur: 'Расход компании', lentBy: 'md', amt: [const Amt('TMT', -850)], st: 'ok'),
    ]);
    expect(d.balance()['TMT'], 468);
    // сборка 42: займы у коллег — отдельный раздел, не «Займ в кассу»
    expect(d.loansOpen(), isEmpty);
    expect(d.colLoans().where(d.colOpen).map((l) => l.id), ['l1']);
    expect(d.colOwed()['TMT'], 850);
    expect(d.lenderOf(d.op('l1')!), 'md');
    d.ops.add(Op(id: 'p1', t: 3000, by: 'md', who: 'md', type: T.lret, loanOf: 'l1', amt: [const Amt('TMT', -400)], st: 'self'));
    expect(d.balance()['TMT'], 68);
    expect(d.loanLeft(d.op('l1')!), 450);
    // сторно «занял у коллеги» тоже не трогает сейф
    d.ops.add(Op(id: 'l1s', t: 2000, by: 'md', who: 'az', type: T.take, lentBy: 'md', rev: 'l1', amt: [const Amt('TMT', 850)], st: 'ok'));
    d.op('l1')!.fixedBy = 'l1s';
    expect(d.balance()['TMT'], 68);
    expect(d.colLoans(), isEmpty);
  });

  test('защита от минуса: что уйдёт в минус и после какой записи', () {
    final bal = {'TMT': 468.0, 'USD': 300.0};
    final big = Op(id: 'b', t: 1, by: 'a', who: 'a', type: T.take, amt: [const Amt('TMT', -850)]);
    expect(AppData.minusAfter(bal, big), {'TMT': -382.0});
    expect(AppData.minusAfter(bal, Op(id: 'c', t: 1, by: 'a', who: 'a', type: T.take, amt: [const Amt('TMT', -468)])), isEmpty);
    expect(AppData.minusAfter(bal, Op(id: 'e', t: 1, by: 'a', who: 'a', type: T.exch, amt: [const Amt('USD', -100), const Amt('TMT', 1800)])), isEmpty);
    expect(AppData.minusAfter(bal, Op(id: 'g', t: 1, by: 'a', who: 'a', type: T.take, lentBy: 'z', amt: [const Amt('TMT', -9999)])), isEmpty);
    final d = AppData(ops: [
      Op(id: 'o', t: 1, by: 'a', who: 'a', type: T.open, amt: [const Amt('TMT', 1343)]),
      Op(id: 'x1', t: 2, by: 'a', who: 'a', type: T.take, amt: [const Amt('TMT', -6000)]),
      Op(id: 'x2', t: 3, by: 'a', who: 'a', type: T.put, amt: [const Amt('TMT', 5800)]),
      Op(id: 'x3', t: 4, by: 'a', who: 'a', type: T.take, amt: [const Amt('TMT', -875)]),
      Op(id: 'x4', t: 5, by: 'a', who: 'a', type: T.take, amt: [const Amt('TMT', -850)]),
    ]);
    final m = d.minusSince('TMT');
    expect(m?.op.id, 'x4');
    expect(m?.before, 268);
    expect(m?.after, -582);
    d.ops.add(Op(id: 'x5', t: 6, by: 'a', who: 'a', type: T.exch, amt: [const Amt('USD', -50), const Amt('TMT', 900)]));
    expect(d.minusSince('TMT'), isNull);
  });

  test('месячный лимит: остаток переходит, перебор — долг, его покрывает новый лимит', () {
    int t(int y, int m) => DateTime(y, m, 10).millisecondsSinceEpoch;
    final d = AppData(people: [Person(id: 'q', n: 'Q', ml: 750, mlFrom: 202701)], ops: [
      Op(id: 'a', t: t(2027, 1), by: 'q', who: 'q', type: T.take, pur: 'Личное', amt: [const Amt('USD', -600)], st: 'ok'),
      Op(id: 'b', t: t(2027, 2), by: 'q', who: 'q', type: T.take, pur: 'Личное', amt: [const Amt('TMT', -18 * 1150)], st: 'ok')..rk = 18,
    ]);
    expect(d.mlBal('q', now: t(2027, 1)), 150);
    expect(d.mlBal('q', now: t(2027, 2)), closeTo(-250, 0.01));
    expect(d.mlBal('q', now: t(2027, 3)), closeTo(500, 0.01));
    expect(d.pstat('q', now: t(2027, 2)).d['USD'], closeTo(250, 0.01));
    final sb = d.mlSplit(d.op('b')!)!;
    expect(sb.$1, closeTo(900, 0.01));
    expect(sb.$2, closeTo(250, 0.01));
  });
}
