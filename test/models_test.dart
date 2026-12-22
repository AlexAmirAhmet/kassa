import 'package:flutter_test/flutter_test.dart';
import 'package:kassa/models.dart';

Op op(String type, List<Amt> amt, {String who = 'merdan', String? pur, int? due, Amt? spent, String? kind, String st = 'ok'}) =>
    Op(id: '${type}_${amt.length}_$who', t: 1000, by: 'merdan', who: who, type: type, amt: amt, pur: pur, due: due, spent: spent, kind: kind, st: st);

void main() {
  test('остаток по валютам, обмен и отмена', () {
    final d = AppData(ops: [
      op(T.open, [const Amt('TMT', 1000), const Amt('USD', 500)]),
      op(T.exch, [const Amt('USD', -100), const Amt('TMT', 1950)]),
      op(T.take, [const Amt('TMT', -300)], who: 'vepa', pur: 'Личное'),
      op(T.put, [const Amt('TMT', 99999)], st: 'cancelled'),
    ]);
    final b = d.balance();
    expect(b['TMT'], 1000 + 1950 - 300);
    expect(b['USD'], 400);
  });

  test('долг и подотчёт человека', () {
    final d = AppData(ops: [
      op(T.take, [const Amt('USD', -300)], who: 'vepa', pur: 'Личное', due: 10),
      op(T.ret, [const Amt('USD', 100)], who: 'vepa'),
      op(T.take, [const Amt('TMT', -2000)], who: 'mekan', pur: 'Подотчёт'),
      op(T.rep, [const Amt('TMT', 350)], who: 'mekan', spent: const Amt('TMT', 1650)),
    ]);
    final v = d.pstat('vepa', now: 20);
    expect(v.d['USD'], 200);
    expect(v.over, isTrue);
    final m = d.pstat('mekan');
    expect(m.v['TMT'], 0);
  });

  test('долг компании перед Азизом', () {
    final d = AppData(ops: [
      op(T.ceo, [const Amt('USD', 5000)], who: 'aziz', kind: 'Долг'),
      op(T.ceo, [const Amt('USD', -2000)], who: 'aziz', kind: 'Возврат долга'),
      op(T.ceo, [const Amt('USD', 700)], who: 'aziz', kind: 'Вклад'),
    ]);
    expect(d.oweCeo()['USD'], 3000);
  });

  test('сохранение и чтение', () {
    final d = AppData(ops: [op(T.take, [const Amt('TMT', -5)], who: 'vepa', pur: 'Личное', due: 99)]);
    final back = AppData.fromJson(d.toJson());
    expect(back.ops.single.due, 99);
    expect(back.people.length, 7);
    expect(back.balance()['TMT'], -5);
  });

  test('формат чисел', () {
    expect(fmtNum(1234567.5), '1\u00A0234\u00A0567,50');
    expect(money(-300, 'USD'), '−300 \$');
    expect(parseNum('1 250,5'), 1250.5);
  });

  test('обращения, отчёты и права сохраняются', () {
    final d = AppData(
      tickets: [Ticket(id: 't1', t: 1, who: 'azamat', topic: 'Вопрос', text: 'x')],
      reports: [Report(id: 'r1', t: 2, per: 'Неделя', s: 0, e: 1, c: 'ок')],
    );
    final b = AppData.fromJson(d.toJson());
    expect(b.tickets.single.who, 'azamat');
    expect(b.reports.single.c, 'ок');
    expect(b.person('serdar')!.rights, 'admin');
    expect(b.person('aziz')!.rights, 'ceo');
    expect(b.person('azamat')!.rights, 'employee');
    expect(Person.fromJson({'id': 'merdan', 'n': 'М'}).rights, 'treasurer');
  });
}
