import 'package:flutter/material.dart';

import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'emp_forms.dart';
import 'frame.dart';
import 'loan.dart' show ddmm, canLoan;

// Займы у коллег (сборка 42, демо «colleague-loans» утверждено 30.12): отдельно от кассы —
// сейф, журнал кассы и итоги отчётов их не видят. Возврат: «Вернул из сейфа» (одна запись «Из кассы»)
// или «Вернул сам» (займ закрывается, касса не меняется).

void openColLoans(BuildContext context) => Navigator.push(context, VRoute(builder: (_) => const ColLoansScreen()));

/// «1 000 ман» или «≈ 600 $», если в разных валютах; null — никому не должны.
String? colOwedTxt(AppData d) {
  final w = d.colOwed()..removeWhere((k, v) => v.abs() <= 0.004);
  if (w.isEmpty) return null;
  if (w.length == 1) return money(w.values.first, w.keys.first);
  return '≈ ${money(d.estUsd(w).roundToDouble(), 'USD')}';
}

String colWhat(Op o) {
  switch (o.type) {
    case T.sal:
      return [tx('Зарплата'), if ((o.month ?? '').isNotEmpty) tx(o.month!)].join(' · ');
    case T.ceo:
      return 'CEO';
    default:
      return tx(o.pur ?? '');
  }
}

String colStatus(AppData d, Op l) {
  if (l.clDone != null) return tx('вернул сам');
  if (d.loanLeft(l) <= 0) return tx('вернули из сейфа');
  if (l.lentBy != null && !l.lentAck) return txf('ждёт «Дал» от {0}', [d.lenderOf(l)]);
  final paid = d.loanPaid(l);
  return paid > 0.004 ? txf('не вернули · осталось {0}', [money(d.loanLeft(l), l.amt.first.c)]) : tx('не вернули');
}

class ColLoansScreen extends StatelessWidget {
  const ColLoansScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final d = store.data;
            final all = d.colLoans();
            final open = all.where(d.colOpen).toList()..sort((a, b) => a.t.compareTo(b.t));
            final closed = all.where((l) => !d.colOpen(l)).toList();
            final owed = colOwedTxt(d);
            return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
              const H1('Займы у коллег'),
              const Muted('Отдельно от кассы: сейф и журнал кассы их не видят.'),
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(border: Border.all(color: edgeC(c), width: edgeW(c)), borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Muted('Должны коллегам', size: 13),
                  Tx(owed ?? tx('ничего'), style: const TextStyle(fontSize: 22)),
                ]),
              ),
              if (all.isEmpty) const Padding(padding: EdgeInsets.only(top: 24), child: Center(child: Muted('Займов у коллег нет'))),
              for (final l in open) _LoanCard(l),
              if (closed.isNotEmpty) ...[
                const H2('Закрытые'),
                for (final l in closed.take(30)) _LoanCard(l),
              ],
              Align(alignment: Alignment.centerLeft, child: SheetBack(() => Navigator.pop(context))),
            ]);
          },
        ),
      );
}

class _LoanCard extends StatefulWidget {
  final Op l;
  const _LoanCard(this.l);
  @override
  State<_LoanCard> createState() => _LoanCardState();
}

class _LoanCardState extends State<_LoanCard> {
  bool busy = false;
  String err = '';

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      err = '';
    });
    try {
      await f();
    } catch (e) {
      err = saveErr(e);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = store.data, l = widget.l, me = store.me;
    final c = l.amt.first.c;
    final left = d.loanLeft(l);
    final open = d.colOpen(l);
    final borrower = l.type == T.ceo && l.via != null ? l.via! : l.who;
    final waitAck = l.lentBy != null && !l.lentAck;
    final st = colStatus(d, l);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: edgeC(context), width: edgeW(context)), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Tx(txf('{0} дал {1}', [d.lenderOf(l), d.nm(borrower)]), style: const TextStyle(fontSize: 15))),
          Tx(money(l.amt.first.a.abs(), c), style: const TextStyle(fontSize: 15)),
        ]),
        const SizedBox(height: 4),
        Muted([ddmm(l.t), colWhat(l), if (l.note.isNotEmpty) l.note, if (l.st == 'pend') tx('ждёт подтверждения менеджера')].where((x) => x.isNotEmpty).join(' · '), size: 12),
        const SizedBox(height: 6),
        Tx(st, style: TextStyle(fontSize: 13, color: open ? warnC(context) : muted(context))),
        if (waitAck && l.lentBy == me && open)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(onPressed: busy ? null : () => _run(() => store.lentAckOp(l)), child: const Tx('Подтверждаю: дал')),
          ),
        if (open && canLoan && l.st != 'pend') ...[
          const SizedBox(height: 8),
          const Muted('Когда отдали долг:', size: 12),
          const SizedBox(height: 4),
          OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    final probe = Op(id: 'probe', t: now(), by: me, who: me, type: T.lret, amt: [Amt(c, -left)]);
                    if (!await minusGuard(context, probe)) return;
                    await _run(() async => store.payLoan(l, Amt(c, left), minusWhy: probe.minusWhy));
                  },
            child: Tx(txf('Вернул из сейфа · {0}', [money(left, c)])),
          ),
          OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    final yes = await showDialog<bool>(
                      context: context,
                      builder: (dc) => AlertDialog(
                        title: const Tx('Вернул сам?'),
                        content: Tx(txf('Займ {0} у {1} закроется. Касса не меняется.', [money(left, c), d.lenderOf(l)])),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dc), child: const Tx('Отмена')),
                          FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Tx('Закрыть займ')),
                        ],
                      ),
                    );
                    if (yes == true) await _run(() => store.closeColLoan(l));
                  },
            child: const Tx('Вернул сам'),
          ),
        ],
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err, style: TextStyle(color: errC(context), fontSize: 13))),
      ]),
    );
  }
}
