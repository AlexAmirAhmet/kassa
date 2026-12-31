import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kassa/models.dart';
import 'package:kassa/store.dart';
import 'package:kassa/sync.dart';
import 'package:kassa/trainer.dart';

// «Прохожие» (сборка 41): проходим задания тренажёра всех ролей так, как их сделает человек, правильно и с ошибкой.
// Проверяем: тренажёр говорит «Верно» только на правильное, ничего не висит, остаток считается,
// после демо всё как было и на сервер ничего не ушло.

int _n = 0;
Op op(String type, List<Amt> a, {String who = 'me', String? pur, String? src, String note = '', String? dir}) =>
    Op(id: 'w${_n++}', t: DateTime.now().millisecondsSinceEpoch, by: 'me', who: who, type: type, amt: a, pur: pur, src: src, note: note, dir: dir);

typedef Act = Future<void> Function(AppData d);

void main() {
  final good = <String, Act>{
    'e1': (d) => store.addOp(op(T.take, [const Amt('TMT', -200)], pur: 'Расход компании', note: 'бензин')),
    'e2': (d) => store.addOp(op(T.take, [const Amt('TMT', -500)], pur: 'Личное')),
    'e3': (d) => store.addOp(op(T.ret, [const Amt('USD', 50)])),
    'e4': (d) => store.addOp(op(T.take, [const Amt('TMT', -300)], pur: 'Подотчёт', note: 'запчасти')),
    'e5': (d) => store.addOp(op(T.take, [const Amt('TMT', -150)], pur: 'Расход компании', note: 'мойка')..lentBy = 'p2'),
    'e6': (d) => store.returnLeftover(d.op('tr_e6')!, 40),
    'e7': (d) => store.addOp(op(T.sal, [const Amt('TMT', -1000)])),
    'e8': (d) => store.addOp(op(T.take, [const Amt('USD', -100)], pur: 'Обмен')),
    'e9': (d) => store.addOp(op(T.put, [const Amt('TMT', 1800)], src: 'Обмен')..xOf = 'tr_e9'),
    'e10': (d) => store.addOp(op(T.ceo, [const Amt('TMT', -200)], who: 'ceo', dir: 'out')..via = 'me'),
    'e11': (d) => store.ackOp(d.op('tr_e11')!),
    'e12': (d) => store.completeDraft(d.op('tr_e12')!, op(T.take, [const Amt('TMT', -100)], pur: 'Расход компании', note: 'бензин')),
    'e13': (d) => store.fixOp(d.op('tr_e13')!, 300, 'шины для Паджеро'),
    'e14': (d) => store.askFix(d.op('tr_e14')!, 'брал 20, а не 200'),
    'e15': (d) => store.addTicket('Вопрос', 'Обычно', 'непонятно'),
    'e16': (d) => store.addOp(op(T.sal, [const Amt('TMT', -1000)])
      ..cl = true
      ..lender = 'Айлар'),
    'm19': (d) => store.payLoan(d.op('tr_m19')!, const Amt('TMT', 300)),
    'm20': (d) => store.closeColLoan(d.op('tr_m20')!),
    'm1': (d) => store.addOp(op(T.put, [const Amt('TMT', 1200)], src: 'Выручка')),
    'm2': (d) => store.addOp(op(T.ceo, [const Amt('TMT', 5000)], who: 'ceo', dir: 'in')),
    'm3': (d) => store.addOp(op(T.ret, [const Amt('USD', 50)], who: 'p2')),
    'm4': (d) => store.addOp(op(T.take, [const Amt('TMT', -400)], pur: 'Расход компании', note: 'запчасти')),
    'm5': (d) => store.addOp(op(T.sal, [const Amt('TMT', -2000)], who: 'p2')),
    'm6': (d) => store.addOp(op(T.take, [const Amt('TMT', -150)], pur: 'Расход компании', who: 'p2', note: 'бензин')),
    'm7': (d) => store.addOp(op(T.exch, [const Amt('USD', -100), const Amt('TMT', 1800)])),
    'm8': (d) => store.setManualRate('TMT', 18.5),
    'm9': (d) => store.addOp(op(T.loan, [const Amt('USD', 1000)])..lender = 'Ахмет'),
    'm10': (d) => store.payLoan(d.op('tr_m10')!, const Amt('USD', 500)),
    'm11': (d) => store.confirmOp(d.op('tr_m11')!),
    'm12': (d) => store.queryOp(d.op('tr_m12')!, 'На что 300 ман?'),
    'm13': (d) => store.remindOp(d.op('tr_m13')!),
    'm14': (d) => store.fixDone(d.op('tr_m14')!, op(T.take, [const Amt('TMT', -50)], pur: 'Расход компании', note: 'кран'), 'сумма'),
    'm15': (d) => store.fixDone(d.op('tr_m15')!, null, 'дубль'),
    'm16': (d) => store.addRecount({'TMT': 0}),
    'm17': (d) => store.makeXls(0, DateTime.now().millisecondsSinceEpoch),
    'm18': (d) => store.handOver('p2', null, 'отпуск'),
    'c4': (d) => store.approvePerson(d.person('tr_c4')!, true),
    'c5': (d) => store.setMonthly(d.person('p2')!, 750, 202702, 0),
    'c6': (d) => store.setAcctRate(18),
    'a7': (d) => store.setSnow(on: true, sp: 50),
    'a1': (d) => store.editPerson(d.person('p2')!, pos: 'Водитель'),
    'a2': (d) => apiPost('/api/invite', {'person': 'p2'}),
    'a3': (d) => store.setTicket(d.tickets.firstWhere((t) => t.id == 'tr_a3'), 'Решено', 'кнопка внизу'),
  };
  // Ошибки, которые делают люди: тренажёр должен сказать «Не совсем так».
  final bad = <String, Act>{
    'e1': (d) => store.addOp(op(T.take, [const Amt('TMT', -200)], pur: 'Подотчёт', note: 'бензин')),
    'e2': (d) => store.addOp(op(T.take, [const Amt('USD', -500)], pur: 'Личное')),
    'e3': (d) => store.addOp(op(T.take, [const Amt('USD', -50)], pur: 'Личное')),
    'e4': (d) => store.addOp(op(T.take, [const Amt('TMT', -300)], pur: 'Расход компании', note: 'запчасти')),
    'e5': (d) => store.addOp(op(T.take, [const Amt('TMT', -150)], pur: 'Расход компании', note: 'мойка')),
    'e6': (d) => store.returnLeftover(d.op('tr_e6')!, 30),
    'e8': (d) => store.addOp(op(T.take, [const Amt('TMT', -100)], pur: 'Обмен')),
    'e9': (d) => store.addOp(op(T.put, [const Amt('TMT', 1700)], src: 'Обмен')..xOf = 'tr_e9'),
    'e12': (d) => store.completeDraft(d.op('tr_e12')!, op(T.take, [const Amt('TMT', -100)], pur: 'Личное')),
    'e16': (d) => store.addOp(op(T.sal, [const Amt('TMT', -1000)])),
    'm19': (d) => store.closeColLoan(d.op('tr_m19')!),
    'm20': (d) => store.payLoan(d.op('tr_m20')!, const Amt('TMT', 200)),
    'm3': (d) => store.addOp(op(T.ret, [const Amt('USD', 50)])),
    'm6': (d) => store.addOp(op(T.take, [const Amt('TMT', -150)], pur: 'Расход компании', note: 'бензин')),
    'm7': (d) => store.addOp(op(T.exch, [const Amt('USD', -100), const Amt('TMT', 1700)])),
    'm8': (d) => store.setManualRate('TMT', 18),
    'm11': (d) => store.queryOp(d.op('tr_m11')!, 'а чек?'),
    'm14': (d) => store.fixDone(d.op('tr_m14')!, null, 'сумма'),
    'm15': (d) => store.fixDone(d.op('tr_m15')!, op(T.take, [const Amt('TMT', -20)], pur: 'Расход компании'), 'дубль'),
    'c4': (d) => store.approvePerson(d.person('tr_c4')!, false),
    'a7': (d) => store.setSnow(on: true, sp: 90),
    'c5': (d) => store.setMonthly(d.person('p2')!, 700, 202702, 0),
    'c6': (d) => store.setAcctRate(17),
  };

  setUpAll(() {
    Store.onDemoWrite = trainer.onWrite;
    store.data = AppData(people: [
      Person(id: 'me', n: 'Я', rights: 'treasurer'),
      Person(id: 'p2', n: 'Коллега'),
      Person(id: 'ceo', n: 'Руководитель', rights: 'ceo'),
    ], ops: [
      Op(id: 'start', t: 1, by: 'me', who: 'me', type: T.open, amt: const [Amt('TMT', 20000), Amt('USD', 3000)]),
    ]);
  });

  for (final role in ['employee', 'treasurer', 'ceo', 'admin']) {
    test('прохожий: тренажёр, роль $role — правильно и с ошибкой', () async {
      final before = jsonEncode(AppData.fromJson(jsonDecode(jsonEncode(store.data.toJson())) as Map).toJson());
      final dirty0 = {...store.sync.dirty};
      store.enterDemo();
      trainer.role = role;
      final ts = trainer.tasks;
      expect(ts, isNotEmpty);
      for (final t in ts) {
        if (t.quiz) {
          expect(t.options.length, greaterThan(1), reason: t.id);
          expect(t.answer, inInclusiveRange(0, t.options.length - 1), reason: t.id);
          expect(t.explain, isNotEmpty, reason: t.id);
          expect(trainer.answer(t, t.answer), isTrue);
          expect(trainer.answer(t, (t.answer + 1) % t.options.length), isFalse);
          continue;
        }
        final g = good[t.id];
        if (g == null) fail('нет прохожего для ${t.id}');
        trainer.start(t);
        expect(trainer.verdict, isNull, reason: '${t.id}: до записи вердикта нет');
        await g(store.data).timeout(const Duration(seconds: 5));
        expect(trainer.verdict, isNotNull, reason: '${t.id}: тренажёр не заметил запись');
        expect(trainer.verdict, isEmpty, reason: '${t.id}: правильно, а сказал ${trainer.verdict}');
        final b = bad[t.id];
        if (b != null) {
          trainer.start(t);
          await b(store.data).timeout(const Duration(seconds: 5));
          expect(trainer.verdict, isNotNull, reason: '${t.id}: ошибку не заметил');
          expect(trainer.verdict, isNotEmpty, reason: '${t.id}: ошибка, а сказал «Верно»');
        }
        // Остаток считается и не ломается ни на одном шаге.
        for (final v in store.data.balance().values) {
          expect(v.isFinite, isTrue, reason: t.id);
        }
      }
      trainer.stop();
      await store.exitDemo();
      expect(store.demo, isFalse);
      expect(jsonEncode(store.data.toJson()), before, reason: 'после демо данные не как были');
      expect(store.sync.dirty, dirty0, reason: 'из демо что-то ушло бы на сервер');
    });
  }

  test('прохожий: вне демо тренажёр молчит и ничего не меняет', () async {
    trainer.stop();
    trainer.onWrite('commit');
    expect(trainer.verdict, isNull);
  });
}
