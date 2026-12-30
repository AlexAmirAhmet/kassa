import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassa/models.dart';
import 'package:kassa/store.dart';
import 'package:kassa/ui/common.dart';
import 'package:kassa/ui/lent_pick.dart';

// Сборка 42: займы у коллег отдельно от кассы; суммы с пробелами при вводе.

TextEditingValue _type(String s) => GroupDigits().formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length)));

void main() {
  test('суммы с пробелами: 1 000, 25 000, 1 250 000, копейки через запятую', () {
    expect(_type('1000').text, '1 000');
    expect(_type('25000').text, '25 000');
    expect(_type('1250000').text, '1 250 000');
    expect(_type('1250,5').text, '1 250,5');
    expect(_type('1250.5').text, '1 250,5');
    expect(_type('999').text, '999');
    expect(_type('18,5').text, '18,5');
    expect(_type('1 0 0 0 0').text, '10 000');
    expect(parseNum(_type('1250000').text), 1250000);
    expect(parseNum(_type('1250,5').text), 1250.5);
    expect(numIn(25000), '25 000');
    expect(_type('25000').selection.baseOffset, 6);
  });

  test('займ у коллеги: сейф не меняется, долг коллегам, «Вернул из сейфа» и «Вернул сам»', () {
    final d = AppData(people: [Person(id: 'me', n: 'Сердар'), Person(id: 'az', n: 'Азамат')], ops: [
      Op(id: 'o', t: 1, by: 'me', who: 'me', type: T.open, amt: const [Amt('TMT', 858)]),
      Op(id: 'c1', t: 2, by: 'me', who: 'me', type: T.sal, amt: const [Amt('TMT', -1000)], cl: true, lender: 'Айлар', st: 'ok'),
      Op(id: 'c2', t: 3, by: 'me', who: 'me', type: T.take, pur: 'Расход компании', amt: const [Amt('TMT', -300)], cl: true, lentBy: 'az', st: 'ok'),
    ]);
    expect(d.balance()['TMT'], 858);
    expect(d.colLoans().length, 2);
    expect(d.colOwed()['TMT'], 1300);
    expect(d.loans(), isEmpty, reason: 'займы у коллег — не «Займ в кассу»');
    expect(d.inJournal(d.op('c1')!), isFalse, reason: 'в журнал кассы не попадает');
    expect(d.lenderOf(d.op('c1')!), 'Айлар');
    expect(d.lenderOf(d.op('c2')!), 'Азамат');
    d.ops.add(Op(id: 'r1', t: 4, by: 'me', who: 'me', type: T.lret, loanOf: 'c2', amt: const [Amt('TMT', -300)], st: 'self'));
    expect(d.colOpen(d.op('c2')!), isFalse);
    expect(d.balance()['TMT'], 558, reason: 'вернул из сейфа — сейф уменьшился');
    d.op('c1')!.clDone = 5;
    expect(d.colOpen(d.op('c1')!), isFalse);
    expect(d.colOwed()['TMT'] ?? 0, 0);
    expect(d.balance()['TMT'], 558, reason: 'вернул сам — касса не меняется');
    final back = Op.fromJson(d.op('c1')!.toJson());
    expect(back.cl && back.lent && back.clDone == 5 && back.lender == 'Айлар', isTrue);
  });

  test('«Занял у коллеги»: имя руками или человек из Vault, у себя нельзя, без имени нельзя', () {
    store.data = AppData(people: [Person(id: 'me', n: 'Сердар'), Person(id: 'az', n: 'Азамат')]);
    Op mk() => Op(id: 'x', t: 1, by: 'me', who: 'me', type: T.sal, amt: const [Amt('TMT', -1000)]);
    expect(LentPick.applyName(mk(), '  '), 'Напишите, у кого заняли');
    expect(LentPick.applyName(mk(), 'сердар'), 'Нельзя занять у самого себя');
    final a = mk();
    expect(LentPick.applyName(a, 'азамат'), isNull);
    expect(a.lentBy, 'az');
    expect(a.cl, isTrue);
    final b = mk();
    expect(LentPick.applyName(b, 'Айлар'), isNull);
    expect(b.lentBy, isNull);
    expect(b.lender, 'Айлар');
    final ex = Op(id: 'y', t: 1, by: 'me', who: 'me', type: T.take, pur: 'Обмен', amt: const [Amt('USD', -100)]);
    expect(LentPick.applyName(ex, 'Айлар'), isNotNull, reason: 'на обмен — только из сейфа');
    final put = Op(id: 'z', t: 1, by: 'me', who: 'me', type: T.put, amt: const [Amt('TMT', 100)]);
    expect(LentPick.fits(put), isFalse);
  });
}
