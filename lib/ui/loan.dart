import '../i18n.dart';
import 'dart:io';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';
import 'emp_forms.dart';

// Займ в кассу (утверждённое демо 25.12): компания берёт в долг, возвращает частями.
// На главной только кнопка; список займов — здесь и строкой в «Заявки» → «Сводка».

String ddmm(int t) => '${two(dt(t).day)}.${two(dt(t).month)}';

/// «1 200 $» или «≈ 1 900 $», если займы в разных валютах.
String loansOwedTxt(AppData d) {
  final w = d.loansOwed()..removeWhere((k, v) => v.abs() <= 0.004);
  if (w.isEmpty) return tx('ничего');
  if (w.length == 1) return money(w.values.first, w.keys.first);
  return '≈ ${money(d.estUsd(w).roundToDouble(), 'USD')}';
}

/// Займы может записывать и возвращать только финансовый менеджер (в своём пространстве).
bool get canLoan => store.isTreasurer && !store.selfSpace;

void openLoans(BuildContext context) => Navigator.push(context, VRoute(builder: (_) => const LoanScreen()));

class LoanScreen extends StatelessWidget {
  const LoanScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Займ в кассу')),
        body: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final d = store.data;
            final open = d.loansOpen()..sort((a, b) => a.t.compareTo(b.t));
            final closed = d.loans().where((l) => d.loanLeft(l) <= 0).toList();
            return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              if (canLoan)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: () => Navigator.push(context, VRoute(builder: (_) => const NewLoanScreen())),
                  icon: const Icon(Icons.add),
                  label: const Tx('Новый займ'),
                ),
              const H2('Открытые займы'),
              if (open.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Muted('Открытых займов нет')),
              for (final l in open)
                LineRow(
                  onTap: () => Navigator.push(context, VRoute(builder: (_) => LoanCardScreen(l.id))),
                  left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Tx(d.lenderOf(l), style: const TextStyle(fontSize: 16)),
                    if (l.lent) Muted(txf('занял {0} · сейф был закрыт', [d.nm(l.who)]), size: 13),
                    _dueLine(context, l, short: true),
                  ]),
                  right: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Tx(money(d.loanLeft(l), l.amt.first.c), style: const TextStyle(fontSize: 16)),
                    Muted(txf('из {0}', [fmtNum(l.amt.first.a.abs())]), size: 13),
                  ]),
                ),
              for (final l in closed)
                LineRow(
                  onTap: () => Navigator.push(context, VRoute(builder: (_) => LoanCardScreen(l.id))),
                  left: Muted(txf('{0} · закрыт', [d.lenderOf(l)])),
                  right: Muted(money(l.amt.first.a.abs(), l.amt.first.c)),
                ),
            ]);
          },
        ),
      );
}

/// «просрочен · до 20.12» жёлтым, «до 10.01» или «без срока».
Widget _dueLine(BuildContext c, Op l, {bool short = false}) {
  final d = store.data;
  if (l.due == null) return const Muted('без срока', size: 13);
  if (d.loanOverdue(l)) return Tx(short ? txf('просрочен · до {0}', [ddmm(l.due!)]) : txf('срок прошёл: {0}', [ddmm(l.due!)]), style: TextStyle(fontSize: 13, color: warnC(c)));
  return Muted(short ? txf('до {0}', [ddmm(l.due!)]) : txf('вернуть до {0}', [ddmm(l.due!)]), size: 13);
}

// ---------------- Новый займ ----------------
class NewLoanScreen extends StatefulWidget {
  const NewLoanScreen({super.key});
  @override
  State<NewLoanScreen> createState() => _NewLoanScreenState();
}

class _NewLoanScreenState extends State<NewLoanScreen> {
  final who = TextEditingController(), by = TextEditingController(), a = TextEditingController(), note = TextEditingController();
  String cur = 'USD', dueT = 'none', ret = 'same', err = '';
  DateTime due = DateTime.now().add(const Duration(days: 14));
  String? photo;
  bool saving = false;

  Future<void> _save() async {
    final n = parseNum(a.text) ?? 0;
    if (who.text.trim().isEmpty) return setState(() => err = tx('Укажите, у кого заняли'));
    if (n <= 0) return setState(() => err = tx('Введите сумму'));
    setState(() => saving = true);
    try {
      await store.addLoan(
        lender: who.text.trim(),
        agreed: by.text.trim(),
        a: Amt(cur, n),
        due: dueT == 'date' ? DateTime(due.year, due.month, due.day, 23, 59).millisecondsSinceEpoch : null,
        retAny: ret == 'any',
        note: note.text.trim(),
        photoTmp: photo,
      );
    } catch (e) {
      return setState(() {
        saving = false;
        err = txf('Не удалось сохранить: {0}', [e]);
      });
    }
    if (!mounted) return;
    Navigator.pop(context);
    toast(context, 'Займ записан');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Новый займ')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
          const FieldLabel('У кого заняли'),
          TextField(controller: who, textCapitalization: TextCapitalization.words, decoration: InputDecoration(hintText: tx('имя или организация')), onChanged: (_) => err.isEmpty ? null : setState(() => err = '')),
          const FieldLabel('Кто договорился'),
          TextField(controller: by, textCapitalization: TextCapitalization.words, decoration: InputDecoration(hintText: tx('имя'))),
          AmountField(a, cur, (v) => setState(() => cur = v)),
          const FieldLabel('Срок возврата'),
          Chips(opts: const ['none', 'date'], value: dueT, label: (k) => k == 'none' ? tx('Без срока') : tx('До даты'), onSel: (v) => setState(() => dueT = v)),
          if (dueT == 'date')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: () async {
                  final x = await showDatePicker(context: context, initialDate: due, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 3650)));
                  if (x != null) setState(() => due = x);
                },
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Tx('${two(due.day)}.${two(due.month)}.${due.year}'),
              ),
            ),
          const FieldLabel('Возвращать'),
          Chips(opts: const ['same', 'any'], value: ret, label: (k) => k == 'same' ? tx('В той же валюте') : tx('Можно в другой, по курсу дня'), onSel: (v) => setState(() => ret = v)),
          const FieldLabel('Контекст'),
          TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('на что, условия'))),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () async {
                final p = await pickCheck(context);
                if (p != null) setState(() => photo = p);
              },
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: Tx(photo == null ? 'Фото расписки' : 'Фото добавлено'),
            ),
          ),
          if (photo != null) Padding(padding: const EdgeInsets.only(top: 8), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(photo!), height: 140, width: double.infinity, fit: BoxFit.cover))),
          if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(err, style: TextStyle(color: errC(context)))),
          const SizedBox(height: 14),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: saving ? null : _save, child: Tx(saving ? 'Сохраняю…' : 'Записать займ')),
        ]),
      );
}

// ---------------- Карточка займа ----------------
class LoanCardScreen extends StatefulWidget {
  final String id;
  const LoanCardScreen(this.id, {super.key});
  @override
  State<LoanCardScreen> createState() => _LoanCardScreenState();
}

class _LoanCardScreenState extends State<LoanCardScreen> {
  final pay = TextEditingController();
  String? pc; // валюта возврата
  String err = '';
  bool saving = false;

  Future<void> _pay(Op l, double v, String c) async {
    final d = store.data, lc = l.amt.first.c;
    Amt? leq;
    if (c != lc) {
      final x = d.conv(v, c, lc);
      if (x == null) return setState(() => err = tx('Нет курса дня: впишите курс на главной'));
      leq = Amt(lc, double.parse(x.toStringAsFixed(2)));
    }
    final probe = Op(id: 'probe', t: now(), by: store.me, who: store.me, type: T.lret, amt: [Amt(c, -v)]);
    if (!await minusGuard(context, probe)) return;
    setState(() => saving = true);
    try {
      await store.payLoan(l, Amt(c, v), leq: leq, minusWhy: probe.minusWhy);
    } catch (e) {
      return setState(() {
        saving = false;
        err = txf('Не удалось сохранить: {0}', [e]);
      });
    }
    if (!mounted) return;
    pay.clear();
    setState(() {
      saving = false;
      err = '';
    });
    toast(context, d.loanLeft(l) <= 0 ? 'Займ закрыт полностью' : 'Возврат записан');
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final d = store.data;
          final l = d.op(widget.id);
          if (l == null || l.amt.isEmpty) return Scaffold(appBar: AppBar(), body: const Center(child: Muted('Займ не найден')));
          final lc = l.amt.first.c, rest = d.loanLeft(l);
          final c = pc ?? lc;
          final restIn = c == lc ? rest : (d.conv(rest, lc, c) ?? 0);
          final info = [ddmm(l.t), if (l.lent) txf('занял {0} · сейф был закрыт', [d.nm(l.who)]), if (l.lent) (l.lentAck ? tx('коллега подтвердил: дал') : tx('коллега ещё не подтвердил')), if (l.agreed != null) txf('договорился {0}', [l.agreed]), if (l.note.isNotEmpty) l.note].join(' · ');
          Widget hist(Op o, bool taken) => LineRow(
                onTap: () => showOpSheet(context, o),
                left: Row(children: [
                  Icon(taken ? Icons.south_west : Icons.north_east, size: 18, color: taken ? const Color(0xFF4FBF7F) : const Color(0xFFEF6B6B)),
                  const SizedBox(width: 8),
                  Expanded(child: Tx(txf(taken ? '{0} · взяли' : '{0} · вернули', [ddmm(o.t)]))),
                ]),
                right: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Tx(money(taken ? o.amt.first.a.abs() : -o.amt.first.a.abs(), o.amt.first.c, sign: true)),
                  if (o.leq != null) Muted(txf('засчитано {0}', [money(o.leq!.a.abs(), o.leq!.c)]), size: 12),
                ]),
              );
          return Scaffold(
            appBar: AppBar(title: Tx(txf('Займ · {0}', [d.lenderOf(l)]))),
            body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
              Muted(info),
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(money(rest, lc), style: TextStyle(fontSize: 32, fontWeight: kThin)))),
                const SizedBox(width: 8),
                Muted(txf('осталось из {0}', [fmtNum(l.amt.first.a.abs())])),
              ]),
              const SizedBox(height: 4),
              Wrap(children: [
                _dueLine(context, l),
                Muted(' · ${l.retAny ? tx('можно в другой валюте по курсу дня') : tx('возврат в той же валюте')}', size: 13),
              ]),
              const H2('История'),
              hist(l, true),
              for (final p in d.loanPays(l)) hist(p, false),
              if (rest > 0 && canLoan) ...[
                const FieldLabel('Вернуть часть'),
                MoneyField(pay, c, (v) => setState(() => pc = v), curs: l.retAny ? [lc, for (final x in kCurs) if (x != lc) x] : [lc], onChanged: (_) => err.isEmpty ? null : setState(() => err = '')),
                if (l.retAny && c != lc) Padding(padding: const EdgeInsets.only(top: 6), child: Muted(txf('Остаток в {0} по курсу дня ≈ {1}', [cl(c), fmtNum(restIn)]), size: 13)),
                if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Tx(err, style: TextStyle(color: errC(context)))),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                      onPressed: saving
                          ? null
                          : () {
                              final v = parseNum(pay.text) ?? 0;
                              if (v <= 0) return setState(() => err = tx('Введите сумму'));
                              if (v > restIn + 0.5) return setState(() => err = txf('Больше остатка: {0}', [money(restIn, c)]));
                              _pay(l, v, c);
                            },
                      child: const Tx('Вернуть часть'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                      onPressed: saving ? null : () => _pay(l, double.parse(rest.toStringAsFixed(2)), lc),
                      child: FittedBox(child: Tx(txf('Вернуть всё · {0}', [money(rest, lc)]))),
                    ),
                  ),
                ]),
              ] else if (rest <= 0)
                const Padding(padding: EdgeInsets.only(top: 12), child: Muted('Займ закрыт полностью')),
            ]),
          );
        },
      );
}
