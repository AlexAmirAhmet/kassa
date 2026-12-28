import 'dart:math' as math;

import '../i18n.dart';
import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';
import 'loan.dart';
import 'roles.dart';
import 'tabs.dart';

// Обзор CEO: без имён, только события и суммы. Имена — по нажатию.

const _day = 86400000;
const _wd = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];

Color curColor(BuildContext c, String cur) {
  final dark = Theme.of(c).brightness == Brightness.dark;
  switch (cur) {
    case 'TMT':
      return dark ? const Color(0xFF338CED) : const Color(0xFF257DE0);
    case 'USD':
      return dark ? const Color(0xFF00A888) : const Color(0xFF00B894);
    case 'RUB':
      return dark ? const Color(0xFFE76624) : const Color(0xFFF47230);
    default:
      return muted(c);
  }
}

/// Название валюты для подписи: «Доллары», «Манаты».
String curWord(String c) => tx(const {'USD': 'Доллары', 'TMT': 'Манаты', 'RUB': 'Рубли', 'EUR': 'Евро'}[c] ?? c);

String usd(double v) => '${v < -0.5 ? '−' : ''}${fmtNum(v.abs().roundToDouble())} \$';

int _sod(int t) {
  final d = dt(t);
  return DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
}

/// Долги по видам: личные, подотчёт, просроченные. Каждый — список (человек, $, по валютам).
class DebtGroups {
  final personal = <(Person, double, Map<String, double>)>[];
  final advance = <(Person, double, Map<String, double>)>[];
  final overdue = <(Person, double, Map<String, double>)>[];
  static double sum(List<(Person, double, Map<String, double>)> l) => l.fold(0.0, (a, r) => a + r.$2);

  DebtGroups(AppData d, Map<String, Rate> r) {
    Map<String, double> pos(Map<String, double> m) => {for (final e in m.entries) if (e.value > 0.004) e.key: e.value};
    for (final p in d.people) {
      final s = d.pstat(p.id);
      final dd = pos(s.d), vv = pos(s.v);
      final du = d.toUsd(dd, r), vu = d.toUsd(vv, r);
      if (du > 0.5) personal.add((p, du, dd));
      if (vu > 0.5) advance.add((p, vu, vv));
      if (s.over && du > 0.5) overdue.add((p, du, dd));
    }
    for (final l in [personal, advance, overdue]) {
      l.sort((a, b) => b.$2.compareTo(a.$2));
    }
  }
}

class CeoHomeTab extends StatefulWidget {
  final VoidCallback toReports;
  const CeoHomeTab({super.key, required this.toReports});
  @override
  State<CeoHomeTab> createState() => _CeoHomeTabState();
}

class _CeoHomeTabState extends State<CeoHomeTab> {
  String? sel, minusOpen;
  int? lineI, weekI;

  void _peopleSheet(String title, List<(Person, double, Map<String, double>)> l, {bool red = false}) {
    sheet(
      context,
      (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tx(title, style: const TextStyle(fontSize: 22)),
        const SizedBox(height: 8),
        if (l.isEmpty) const Muted('Нет'),
        for (final (p, u, m) in l)
          LineRow(
            onTap: () {
              Navigator.pop(c);
              showPersonSheet(context, p);
            },
            left: TwoLine(p.n, debtTxt(m)),
            right: Tx(usd(u), style: TextStyle(color: red ? errC(c) : null)),
          ),
      ]),
    );
  }

  void _opsSheet(String title, List<Op> l) {
    sheet(
      context,
      (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tx(title, style: const TextStyle(fontSize: 22)),
        const SizedBox(height: 8),
        if (l.isEmpty) const Muted('Нет'),
        for (final o in l) OpTile(o),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final r = d.estRates(); // расчётная сумма — по учётному курсу CEO (если задан)
    final b = d.balance();
    final tot = d.toUsd(b, r);
    final parts = <(String, double)>[
      for (final e in b.entries)
        if (e.value > 0.004 && r[e.key] != null) (e.key, e.value / r[e.key]!.v),
    ]..sort((x, y) => y.$2.compareTo(x.$2));
    final psum = parts.fold(0.0, (a, p) => a + p.$2);
    final noRate = d.noRate(b);
    final g = DebtGroups(d, r);
    final dsum = DebtGroups.sum(g.personal) + DebtGroups.sum(g.advance);
    final owe = d.oweCeo();
    final oweU = d.toUsd(owe, r);
    final pend = d.sorted().where((o) => o.st == 'pend' || o.st == 'query').toList(); // неоформленные — забота менеджера, CEO их не считает
    final mineP = pend.where((o) => o.who == store.me).length;
    final q = pend.where((o) => o.st == 'query').toList();
    final unread = d.reports.where((x) => x.st == 'Отправлен').toList()..sort((a, b) => a.t.compareTo(b.t));
    final wait = d.people.where((p) => p.st == 'wait').length;
    final rc = d.rc.isEmpty ? null : d.rc.last;
    final ov = DebtGroups.sum(g.overdue);

    final acct = d.acctRate();
    final today = d.rateLog().where((x) => DateUtils.isSameDay(DateTime.fromMillisecondsSinceEpoch(x.$1), DateTime.now())).toList();
    final dayRate = d.rates()['TMT'];
    final acctM = d.cfg['acct'] is Map ? d.cfg['acct'] as Map : null;
    final acctPv = (acctM?['pv'] as num?)?.toDouble();
    final acctToday = acct != null && acctPv != null && acctPv > 0 && DateUtils.isSameDay(DateTime.fromMillisecondsSinceEpoch(acct.t), DateTime.now());
    final acctEffect = acctToday ? tot - d.toUsd(b, {...r, 'TMT': Rate(acctPv ?? 1, 0, 'acct')}) : 0.0;

    final att = <(Color, String, String, VoidCallback?)>[
      if (unread.isNotEmpty) (accent(context), 'Новый отчёт', unread.last.per, () => reportSheet(context, unread.last)),
      if (ov > 0.5) (errC(context), 'Просроченные возвраты', '${g.overdue.length} · ${usd(ov)}', () => _peopleSheet('Просроченные возвраты', g.overdue, red: true)),
      if (rc != null && rc.diff.isNotEmpty) (errC(context), 'Расхождение при пересчёте', when(rc.t), null),
      if (q.isNotEmpty) (warnC(context), 'На уточнении', '${q.length}', () => _opsSheet('На уточнении', q)),
      // «Не оформлено (диктофон)» CEO не показываем: это забота менеджера
      if (wait > 0) (accent(context), 'Новые люди ждут утверждения', '$wait', () => push(context, const ApproveScreen())),
      if (d.loansOpen().any(d.loanOverdue)) (warnC(context), 'Займ: срок возврата прошёл', loansOwedTxt(d), () => openLoans(context)),
      if (d.fixWaiting().isNotEmpty) (warnC(context), 'Исправление после отчёта', txf('{0} · ждёт вашего «да»', [d.fixWaiting().length]), () => _opsSheet('Исправления после отчёта', d.fixWaiting())),
    ];

    final sp = sel == null ? null : parts.where((p) => p.$1 == sel).firstOrNull;
    final neg = tot < -0.5;
    // Валюты в минусе (сборка 38): не пропадают, проценты при минусе не показываем.
    final minus = [for (final e in b.entries) if (e.value < -0.004) e.key];
    final noPct = minus.isNotEmpty;
    final mins = [for (final c in minus) (c, d.minusSince(c))];
    final last = [...d.rc.map((x) => (x.t, '')), ...d.act.where((o) => o.type == T.open).map((o) => (o.t, d.nm(o.who)))]..sort((a, b) => a.$1.compareTo(b.$1));
    final center1 = sp == null ? '≈ ${neg ? '−' : ''}${fmtNum(tot.roundToDouble())}' : fmtNum((b[sp.$1] ?? 0).roundToDouble());
    final center2 = sp == null
        ? tx('всё вместе в долларах')
        : sp.$1 == 'USD'
            ? '\$ · ${(sp.$2 / psum * 100).round()}%'
            : '${cl(sp.$1)} ≈ ${usd(sp.$2)} · ${(sp.$2 / psum * 100).round()}%';

    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const Padding(padding: EdgeInsets.only(bottom: 4), child: Muted('В сейфе сейчас', size: 14)),
      // ---- круг: состав сейфа по валютам в $ ----
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          flex: 11,
          child: AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(builder: (c, box) {
              final size = box.maxWidth;
              return GestureDetector(
                onTapUp: (e) {
                  final o = e.localPosition - Offset(size / 2, size / 2);
                  final rr = o.distance / (size / 2);
                  if (rr < 0.55 || rr > 1.05 || psum <= 0) {
                    setState(() => sel = null);
                    return;
                  }
                  var a = math.atan2(o.dy, o.dx) + math.pi / 2;
                  if (a < 0) a += 2 * math.pi;
                  var acc = 0.0;
                  for (final p in parts) {
                    acc += p.$2 / psum * 2 * math.pi;
                    if (a <= acc) {
                      setState(() => sel = sel == p.$1 ? null : p.$1);
                      return;
                    }
                  }
                },
                child: Stack(alignment: Alignment.center, children: [
                  CustomPaint(
                    size: Size.square(size),
                    painter: _Donut([for (final p in parts) (p.$2 / (psum == 0 ? 1 : psum), curColor(context, p.$1), p.$1 == sel)], sel != null, Theme.of(context).scaffoldBackgroundColor),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: size * 0.2),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      FittedBox(child: Tx(center1, style: TextStyle(fontSize: 30, fontWeight: kThin, height: 1.1, color: neg && sp == null ? errC(context) : null))),
                      FittedBox(child: Muted(center2, size: 12)),
                    ]),
                  ),
                ]),
              );
            }),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          flex: 10,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (c, u) in parts)
              InkWell(
                onTap: () => setState(() => sel = sel == c ? null : c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(width: 12, height: 12, margin: const EdgeInsets.only(top: 5, right: 8), decoration: BoxDecoration(color: curColor(context, c), borderRadius: BorderRadius.circular(4))),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Muted(curWord(c), size: 12),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Tx('${fmtNum((b[c] ?? 0).roundToDouble())} ${cl(c)}', style: TextStyle(fontSize: 17, fontWeight: kMid, color: sel == c ? accent(context) : null)),
                        ),
                        if (!noPct) Muted('${c == 'USD' ? '' : '≈ ${usd(u)} · '}${(u / (psum == 0 ? 1 : psum) * 100).round()}%', size: 12),
                      ]),
                    ),
                  ]),
                ),
              ),
            for (final c in noRate.where((c) => (b[c] ?? 0) > 0.004))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(width: 12, height: 12, margin: const EdgeInsets.only(top: 5, right: 8), decoration: BoxDecoration(border: Border.all(color: muted(context)), borderRadius: BorderRadius.circular(4))),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Tx('${fmtNum((b[c] ?? 0).roundToDouble())} ${cl(c)}', style: TextStyle(fontSize: 17, fontWeight: kMid))),
                      Muted('курс не задан', size: 12),
                    ]),
                  ),
                ]),
              ),
            for (final c in minus)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(width: 12, height: 12, margin: const EdgeInsets.only(top: 21, right: 8), decoration: BoxDecoration(border: Border.all(color: errC(context), width: 2), borderRadius: BorderRadius.circular(4))),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Muted(curWord(c), size: 12),
                      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Tx(money(b[c] ?? 0, c), style: TextStyle(fontSize: 17, fontWeight: kMid, color: errC(context)))),
                      Tx('в минусе, в круге не показаны', style: TextStyle(fontSize: 12, color: errC(context))),
                    ]),
                  ),
                ]),
              ),
            if (parts.isEmpty && minus.isEmpty && noRate.every((c) => (b[c] ?? 0) <= 0.004)) const Muted('В сейфе пусто'),
          ]),
        ),
      ]),
      if (neg && mins.every((m) => m.$2 == null)) Padding(padding: const EdgeInsets.only(top: 6), child: Tx('В сейфе меньше нуля — проверьте, введён ли начальный остаток.', style: TextStyle(color: errC(context), fontSize: 13))),
      InkWell(
        onTap: dayRate == null ? null : () => sheet(context, (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Tx('Курс дня', style: TextStyle(fontSize: 22)), const SizedBox(height: 8), ...rateHistoryRows(c, todayOnly: false)])),
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 2),
          child: Muted(
            acct != null
                ? txf('По записям в приложении · учётный курс {0} с {1}', [numTxt(acct.v), day(acct.t)])
                : dayRate != null
                    ? txf('По записям в приложении · пересчитано по курсу {0} ({1}) ›', [numTxt(dayRate.v), dayRate.t > 0 ? when(dayRate.t) : ''])
                    : 'По записям в приложении · курс дня не задан',
            size: 12,
          ),
        ),
      ),
      if (acctToday)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Muted(txf('Учётный курс сегодня изменён: {0} → {1} · расчётная сумма {2}', [numTxt(acctPv ?? 0), numTxt(acct?.v ?? 0), '${acctEffect >= 0 ? '+' : '−'}${usd(acctEffect.abs())}']), size: 12),
        ),
      if (dayRate != null && today.length >= 2) Muted(txf('Курс дня сегодня: {0} → {1} · изменений: {2}', [numTxt(today.first.$2), numTxt(today.last.$2), today.length]), size: 12),
      Muted(last.isEmpty ? 'Пересчёта сейфа ещё не было' : (last.last.$2.isEmpty ? txf('Последний пересчёт сейфа: {0}', [when(last.last.$1)]) : txf('Последний пересчёт сейфа: {0} · {1}', [when(last.last.$1), last.last.$2])), size: 12),
      for (final (c, m) in mins)
        if (m != null) _minusBanner(context, c, m),
      if (noRate.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Muted(txf('Нет курса для: {0} — не входят в общую сумму', [noRate.map(cl).join(', ')]), size: 12)),
      const SizedBox(height: 12),
      // ---- три цифры: строки с подписями (утверждённое демо 27.12) ----
      _sumRow(context, 'Должны сейфу', 'люди взяли в долг или под отчёт', usd(dsum), () => _peopleSheet('Должны сейфу', [...g.personal, ...g.advance])),
      _sumRow(context, 'Компания должна вам', 'ваши деньги, вложенные в кассу в долг', usd(oweU), () => _opsSheet('Компания должна вам', d.sorted().where((o) => (o.type == T.ceo && (o.kind == 'Долг' || o.kind == 'Возврат долга')) || (o.type == T.sal && o.pay == 'ceo' && o.ceoDebt)).toList())),
      _sumRow(context, 'Ждут подтверждения', mineP > 0 ? txf('записи, которые менеджер ещё не проверил · ваших: {0}', [mineP]) : tx('записи, которые менеджер ещё не проверил'), '${pend.length}', () => _opsSheet('Ждут подтверждения', pend), last: true),
      // ---- требует внимания ----
      if (att.isNotEmpty) ...[
        const H2('Требует внимания'),
        for (final (col, t, v, tap) in att)
          LineRow(
            onTap: tap,
            left: Row(children: [
              Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 10), decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
              Expanded(child: Tx(t, style: const TextStyle(fontSize: 15))),
            ]),
            right: Muted(v),
          ),
      ] else if (minus.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Row(children: [
            Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 10), decoration: BoxDecoration(color: accent(context), shape: BoxShape.circle)),
            const Muted('Всё спокойно: просрочек и расхождений нет'),
          ]),
        ),
      // ---- динамика ----
      const H2('Динамика'),
      _lineCard(context, d, r),
      const SizedBox(height: 8),
      _weekCard(context, d, r),
      // ---- долги по видам ----
      if (dsum > 0.5) ...[
        H2(txf('Должны сейфу · {0}', [usd(dsum)])),
        _panel(context, Column(children: [
          if (DebtGroups.sum(g.personal) > 0.5) _debtRow(context, 'Личные долги', DebtGroups.sum(g.personal), dsum, false, () => _peopleSheet('Личные долги', g.personal)),
          if (DebtGroups.sum(g.advance) > 0.5) _debtRow(context, 'Подотчёт без отчёта', DebtGroups.sum(g.advance), dsum, false, () => _peopleSheet('Подотчёт без отчёта', g.advance)),
          if (ov > 0.5) _debtRow(context, 'из них просрочено', ov, dsum, true, () => _peopleSheet('Просроченные возвраты', g.overdue, red: true)),
        ])),
        const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Всё в \$ по текущему курсу. Нажмите на строку — кто именно.', size: 12)),
      ],
      // ---- долги компании по займам ----
      if (d.loans().isNotEmpty) ...[
        const H2('Долги компании'),
        LineRow(
          onTap: () => openLoans(context),
          left: const Tx('Займы: компания должна'),
          right: Row(mainAxisSize: MainAxisSize.min, children: [Tx(loansOwedTxt(d)), Icon(Icons.chevron_right, size: 18, color: muted(context))]),
        ),
      ],
      const SizedBox(height: 8),
      TextButton(onPressed: widget.toReports, child: const Tx('Все отчёты')),
    ]);
  }

  /// Строка с суммой и подписью, что она значит.
  Widget _sumRow(BuildContext c, String t, String sub, String v, VoidCallback onTap, {bool last = false}) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(c).dividerColor), bottom: last ? BorderSide(color: Theme.of(c).dividerColor) : BorderSide.none)),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Tx(t, style: const TextStyle(fontSize: 15)), Muted(sub, size: 12)])),
            const SizedBox(width: 10),
            Tx(v, style: TextStyle(fontSize: 19, fontWeight: kMid)),
          ]),
        ),
      );

  /// Красная плашка: валюта в минусе с такого-то времени; по нажатию — запись, после которой ушло в минус.
  Widget _minusBanner(BuildContext c, String cur, ({Op op, double before, double after}) m) {
    final d = store.data, red = errC(c), open = minusOpen == cur, o = m.op;
    final who = o.log.reversed.map((l) => '${l[1]}').firstWhere((t) => t.startsWith('Подтвердил: ') || t == 'Самоподтверждение', orElse: () => '');
    final mgr = d.firstWith('treasurer');
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(color: red.withValues(alpha: 0.12), border: Border.all(color: red), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => setState(() => minusOpen = open ? null : cur),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.warning_amber_rounded, color: red, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Tx(txf('{0} в минусе с {1}', [curWord(cur), when(o.t)]), style: TextStyle(color: red, fontWeight: kMid)),
                  Tx(open ? 'Записи не совпадают с сейфом' : 'Записи не совпадают с сейфом. Нажмите, чтобы посмотреть', style: TextStyle(color: red, fontSize: 12)),
                ]),
              ),
              Icon(open ? Icons.expand_less : Icons.expand_more, color: red),
            ]),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Muted('После этой записи остаток ушёл в минус', size: 12),
              const SizedBox(height: 4),
              InkWell(
                onTap: () => showOpSheet(c, o),
                child: Row(children: [
                  Expanded(child: Tx('${d.whoName(o)} · ${d.title(o)}', style: TextStyle(fontWeight: kMid))),
                  Tx(debtTxt({for (final x in o.amt) if (x.c == cur) x.c: x.a}), style: TextStyle(fontWeight: kMid)),
                ]),
              ),
              Muted([when(o.t), if (who.isNotEmpty) who.replaceFirst('Подтвердил: ', tx('подтвердил ')), if (o.minusWhy != null) txf('причина: {0}', [o.minusWhy])].join(' · '), size: 12),
              const SizedBox(height: 6),
              Text.rich(TextSpan(children: [
                TextSpan(text: '${tx('Было')} ${money(m.before, cur)} → ${tx('стало')} '),
                TextSpan(text: money(m.after, cur), style: TextStyle(color: red)),
              ])),
              const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Плашка исчезнет сама, когда менеджер запишет пропущенный приход или пересчитает сейф.', size: 12)),
              if (mgr != null && mgr.id != store.me)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)), onPressed: () => showPersonSheet(c, mgr), child: const Tx('Спросить менеджера')),
                ),
            ]),
          ),
      ]),
    );
  }

  Widget _panel(BuildContext c, Widget child) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(color: Theme.of(c).colorScheme.surfaceContainer, border: Border.all(color: lineC(c)), borderRadius: BorderRadius.circular(16)),
        child: child,
      );

  Widget _debtRow(BuildContext c, String t, double v, double mx, bool red, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            SizedBox(width: 128, child: Tx(t, style: const TextStyle(fontSize: 14))),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: (v / (mx == 0 ? 1 : mx)).clamp(0.02, 1.0),
                  child: Container(height: 10, decoration: BoxDecoration(color: red ? errC(c) : accent(c), borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)))),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Tx('${usd(v)} ›', style: const TextStyle(fontSize: 14)),
          ]),
        ),
      );

  Widget _lineCard(BuildContext c, AppData d, Map<String, Rate> r) {
    final t0 = _sod(now());
    final pts = <(int, double)>[];
    for (var i = 29; i >= 0; i--) {
      final e = i == 0 ? now() : t0 - (i - 1) * _day - 1;
      pts.add((e, d.toUsd(d.balance(until: e), r)));
    }
    final last = pts.last.$2;
    final li = lineI;
    return _panel(
      c,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: li == null ? const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Tx('Как менялся сейф за 30 дней', style: TextStyle(fontSize: 14)), Muted('всё вместе в долларах, по курсу', size: 12)]) : Muted(li == pts.length - 1 ? 'Сейчас' : day(pts[li].$1))),
          Tx(usd(li == null ? last : pts[li].$2), style: TextStyle(fontSize: 15, fontWeight: kMid)),
        ]),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (cc, box) {
          final w = box.maxWidth;
          int idx(double x) => ((x / w) * (pts.length - 1)).round().clamp(0, pts.length - 1);
          return GestureDetector(
            onTapDown: (e) => setState(() => lineI = idx(e.localPosition.dx)),
            onHorizontalDragUpdate: (e) => setState(() => lineI = idx(e.localPosition.dx)),
            onHorizontalDragEnd: (_) => setState(() => lineI = null),
            child: CustomPaint(size: Size(w, 120), painter: _Line([for (final p in pts) p.$2], li, accent(c), muted(c), Theme.of(c).colorScheme.surfaceContainer)),
          );
        }),
        const SizedBox(height: 4),
        Row(children: [Muted(day(pts.first.$1), size: 11), const Spacer(), Muted(day(pts[15].$1), size: 11), const Spacer(), const Muted('сегодня', size: 11)]),
      ]),
    );
  }

  Widget _weekCard(BuildContext c, AppData d, Map<String, Rate> r) {
    final t0 = _sod(now());
    final days = <(int, double, double)>[];
    for (var i = 6; i >= 0; i--) {
      final s = t0 - i * _day, e = s + _day;
      var inn = 0.0, out = 0.0;
      for (final o in d.act) {
        if (o.t < s || o.t >= e || o.type == T.exch || o.type == T.open || o.legacy) continue;
        for (final x in o.amt) {
          final k = r[x.c];
          if (k == null) continue;
          final v = x.a / k.v;
          if (v > 0) {
            inn += v;
          } else {
            out -= v;
          }
        }
      }
      days.add((s, inn, out));
    }
    final ti = days.fold(0.0, (a, x) => a + x.$2), to = days.fold(0.0, (a, x) => a + x.$3);
    final wi = weekI;
    final shown = wi == null ? (ti, to) : (days[wi].$2, days[wi].$3);
    return _panel(
      c,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Muted(wi == null ? 'Неделя' : dayLabel(days[wi].$1))),
          Tx('+${usd(shown.$1)}', style: TextStyle(fontSize: 15, color: accent(c), fontWeight: kMid)),
          Muted('  ·  ', size: 13),
          Tx('−${usd(shown.$2)}', style: TextStyle(fontSize: 15, fontWeight: kMid)),
        ]),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (cc, box) {
          final w = box.maxWidth;
          return GestureDetector(
            onTapDown: (e) {
              final i = (e.localPosition.dx / w * 7).floor().clamp(0, 6);
              setState(() => weekI = weekI == i ? null : i);
            },
            child: CustomPaint(size: Size(w, 120), painter: _Week([for (final x in days) (x.$2, x.$3)], wi, accent(c), muted(c), lineC(c))),
          );
        }),
        Row(children: [
          for (var i = 0; i < 7; i++) Expanded(child: Center(child: Muted(i == 6 ? 'сег' : tx(_wd[dt(days[i].$1).weekday - 1]), size: 11))),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          Container(width: 10, height: 10, margin: const EdgeInsets.only(right: 5), decoration: BoxDecoration(color: accent(c), borderRadius: BorderRadius.circular(3))),
          const Muted('пришло', size: 12),
          const SizedBox(width: 14),
          Container(width: 10, height: 10, margin: const EdgeInsets.only(right: 5), decoration: BoxDecoration(color: muted(c).withValues(alpha: 0.55), borderRadius: BorderRadius.circular(3))),
          const Muted('ушло', size: 12),
          const Spacer(),
          const Muted('нажмите на день', size: 12),
        ]),
      ]),
    );
  }
}

class _Donut extends CustomPainter {
  final List<(double, Color, bool)> parts;
  final bool dim;
  final Color gapColor;
  _Donut(this.parts, this.dim, this.gapColor);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final w = size.width * 0.12;
    final r = size.width / 2 - w / 2 - size.width * 0.02;
    if (parts.isEmpty) {
      canvas.drawCircle(c, r, Paint()..style = PaintingStyle.stroke..strokeWidth = w..color = gapColor.withValues(alpha: 0.5));
      return;
    }
    final gap = parts.length > 1 ? 0.025 : 0.0;
    var a = -math.pi / 2;
    for (final (f, col, on) in parts) {
      final sweep = f * 2 * math.pi;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = on ? w * 1.25 : w
        ..color = dim && !on ? col.withValues(alpha: 0.35) : col;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a + gap / 2, math.max(0.001, sweep - gap), false, p);
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _Donut o) => true;
}

class _Line extends CustomPainter {
  final List<double> v;
  final int? sel;
  final Color ac, mu, ring;
  _Line(this.v, this.sel, this.ac, this.mu, this.ring);

  @override
  void paint(Canvas canvas, Size s) {
    if (v.length < 2) return;
    var mn = v.reduce(math.min), mx = v.reduce(math.max);
    final pad = (mx - mn) * 0.12;
    mn -= pad == 0 ? 1 : pad;
    mx += pad == 0 ? 1 : pad;
    Offset pt(int i) => Offset(4 + i * (s.width - 8) / (v.length - 1), 6 + (mx - v[i]) / (mx - mn) * (s.height - 12));
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) {
      path.lineTo(pt(i).dx, pt(i).dy);
    }
    final area = Path.from(path)
      ..lineTo(pt(v.length - 1).dx, s.height)
      ..lineTo(pt(0).dx, s.height)
      ..close();
    canvas.drawPath(area, Paint()..color = ac.withValues(alpha: 0.12));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = ac);
    void dot(Offset o) {
      canvas.drawCircle(o, 6, Paint()..color = ring);
      canvas.drawCircle(o, 4, Paint()..color = ac);
    }

    final i = sel;
    if (i != null) {
      canvas.drawLine(Offset(pt(i).dx, 0), Offset(pt(i).dx, s.height), Paint()..color = mu.withValues(alpha: 0.5));
      dot(pt(i));
    }
    dot(pt(v.length - 1));
  }

  @override
  bool shouldRepaint(covariant _Line o) => true;
}

class _Week extends CustomPainter {
  final List<(double, double)> d;
  final int? sel;
  final Color ac, mu, line;
  _Week(this.d, this.sel, this.ac, this.mu, this.line);

  @override
  void paint(Canvas canvas, Size s) {
    final mid = s.height / 2;
    final h = s.height / 2 - 6;
    var mx = 1.0;
    for (final x in d) {
      mx = math.max(mx, math.max(x.$1, x.$2));
    }
    canvas.drawLine(Offset(0, mid), Offset(s.width, mid), Paint()..color = line);
    final slot = s.width / 7, bw = math.min(26.0, slot * 0.5);
    for (var i = 0; i < d.length; i++) {
      final x = slot * i + (slot - bw) / 2;
      final dim = sel != null && sel != i;
      if (d[i].$1 > 0.5) {
        final hi = math.max(5.0, d[i].$1 / mx * h);
        canvas.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTWH(x, mid - 1 - hi, bw, hi), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)),
            Paint()..color = dim ? ac.withValues(alpha: 0.35) : ac);
      }
      if (d[i].$2 > 0.5) {
        final ho = math.max(5.0, d[i].$2 / mx * h);
        canvas.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTWH(x, mid + 1, bw, ho), bottomLeft: const Radius.circular(4), bottomRight: const Radius.circular(4)),
            Paint()..color = mu.withValues(alpha: dim ? 0.2 : 0.55));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Week o) => true;
}
