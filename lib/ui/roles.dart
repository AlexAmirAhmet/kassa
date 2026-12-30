import '../i18n.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../store.dart';
import '../sync.dart';
import '../update.dart';
import 'cash.dart';
import 'common.dart';
import 'reset.dart';
import 'frame.dart';
import 'rules.dart';
import 'emp_forms.dart';
import 'handover.dart';
import 'help.dart';
import 'lock.dart';
import 'more.dart';
import 'op_form.dart';
import 'server.dart';
import 'trainer.dart';
import 'col_loans.dart';
import 'voice.dart';
import 'xls.dart';

// ======================= общие куски =======================

/// Карточка заявки: у финансового менеджера — подтвердить или на уточнение, у автора — исправить.
class ReqCard extends StatelessWidget {
  final Op o;
  const ReqCard(this.o, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final mine = o.who == store.me;
    final x = o.amt.isNotEmpty ? o.amt[0] : null;
    final p = d.person(o.who);
    final lim = p?.limUsd;
    final over = o.type == T.take && x != null && lim != null && o.st != 'ok' && d.heldUsd(o.who) > lim + 0.5;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Tx(d.whoName(o), style: TextStyle(fontWeight: kMid))),
          if (o.type == T.ceo) Padding(padding: const EdgeInsets.only(right: 8), child: statusDot(context, 'движение CEO', accent(context))),
          if (o.st == 'draft') Padding(padding: const EdgeInsets.only(right: 8), child: statusDot(context, 'не оформлено', draftC(context))),
          Muted(when(o.t), size: 13),
        ]),
        Muted(d.title(o)),
        const SizedBox(height: 6),
        ...amtTexts(context, o, size: 24),
        if (o.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Tx(o.note)),
        if (o.due != null) Muted(txf('Вернуть до {0}', [day(o.due!)])),
        ...lentLines(context, o),
        if (o.spent != null) Muted(txf('Потратил {0} по чеку', [money(o.spent!.a, o.spent!.c)])),
        if (over) Padding(padding: const EdgeInsets.only(top: 6), child: Tx(txf('Сверх лимита {0}: держит ≈ {1}', [money(lim ?? 0, 'USD'), money(d.heldUsd(o.who).roundToDouble(), 'USD')]), style: TextStyle(color: warnC(context)))),
        if (o.photo != null) TextButton.icon(onPressed: () => showOpSheet(context, o), icon: const Icon(Icons.receipt_long_outlined, size: 18), label: const Tx('Фото чека')),
        if (o.st == 'query' && o.q != null)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: errC(context), width: 2))),
            child: Tx(txf('Уточнение: {0}', [o.q])),
          ),
        if (o.fixReq != null && o.fixedBy == null)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: warnC(context), width: 2))),
            child: Tx('Просит исправить: ${o.fixReq}'),
          ),
        if (o.st == 'fixwait') Padding(padding: const EdgeInsets.only(top: 6), child: Tx(txf('Исправление записи из отчёта: ждёт «да» CEO. Причина: {0}', [o.fixWhy ?? '—']), style: TextStyle(color: warnC(context), fontSize: 13))),
        if (o.waitAck) Padding(padding: const EdgeInsets.only(top: 6), child: Muted(txf('Ждёт, что {0} подтвердит «получил». До этого сумма на {1}.', [d.nm(o.who), d.nm(o.via!)]), size: 13)),
        if (o.st == 'draft')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Muted(o.remind ? 'Напоминание отправлено. Сумма уже учтена в остатке.' : 'Голосовой черновик: сумма уже учтена в остатке. Не хватает цели, чеков и контекста — утвердить можно после дооформления.', size: 13),
          ),
        const SizedBox(height: 10),
        if (askSafe(o)) Padding(padding: const EdgeInsets.only(bottom: 8), child: Tx('Вы выдали эти деньги из сейфа?', style: TextStyle(fontWeight: kMid))),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (o.st == 'fixwait') ...[
            if (store.role == 'ceo') FilledButton(onPressed: () => showOpSheet(context, o), child: const Tx('Посмотреть и решить')),
          ] else if (o.done) ...[
            if (store.canFix(o)) FilledButton(onPressed: () => fixChoice(context, o), child: const Tx('Исправить ошибку')),
            OutlinedButton(onPressed: () => showOpSheet(context, o), child: const Tx('Открыть запись')),
          ] else if (o.st == 'draft' && o.who != store.me) ...[
            if (store.isTreasurer && !store.selfSpace) OutlinedButton(onPressed: o.remind ? null : () => store.remindOp(o), child: Tx(o.remind ? 'Напомнили' : 'Напомнить оформить')),
          ] else if (o.st == 'draft') ...[
            FilledButton(onPressed: () => openOpForm(context, type: o.type, who: o.who, draft: o), child: const Tx('Дооформить')),
          ] else if (store.isTreasurer && !store.selfSpace && askSafe(o)) ...[
            FilledButton(onPressed: () => store.confirmOp(o), child: const Tx('Да, выдал')),
            OutlinedButton(onPressed: () => store.queryOp(o, tx('Деньги не из сейфа? Выберите «Занял у коллеги»')), child: const Tx('Нет — на уточнение')),
          ] else if (store.isTreasurer && !store.selfSpace) ...[
            FilledButton(onPressed: () => store.confirmOp(o), child: Tx(o.type == T.xfer ? 'Получил' : 'Подтвердить')),
            if (o.st == 'pend') OutlinedButton(onPressed: () => queryDialog(context, o), child: const Tx('На уточнение')),
          ] else if (mine && o.st == 'query')
            FilledButton(onPressed: () => fixSheet(context, o), child: const Tx('Исправить')),
        ]),
      ]),
    );
  }
}

/// Спросить менеджера «Вы выдали эти деньги из сейфа?»: чужая заявка «взял» из сейфа, ждёт подтверждения.
bool askSafe(Op o) => o.type == T.take && !o.lent && o.st == 'pend' && o.who != store.me && o.amt.any((x) => x.a < 0);

/// Строки к записи: занял у коллеги, больше остатка.
List<Widget> lentLines(BuildContext context, Op o) {
  final d = store.data;
  return [
    if (o.lent)
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Tx(o.lentBy == null ? txf('Займ у коллеги: {0} · в кассу не входит', [d.lenderOf(o)]) : txf('Займ у коллеги: {0} · в кассу не входит · {1}', [d.lenderOf(o), o.lentAck ? tx('коллега подтвердил: дал') : tx('ждёт подтверждения коллеги')]), style: const TextStyle(fontSize: 13)),
      ),
    if (o.minusWhy != null) Padding(padding: const EdgeInsets.only(top: 6), child: Tx(txf('Больше остатка: {0}', [o.minusWhy]), style: TextStyle(fontSize: 13, color: errC(context)))),
  ];
}

Future<void> queryDialog(BuildContext c, Op o) async {
  final ctl = TextEditingController();
  final ok = await showDialog<bool>(
    context: c,
    builder: (dc) => AlertDialog(
      title: const Tx('На уточнение'),
      content: TextField(controller: ctl, autofocus: true, decoration: InputDecoration(hintText: tx('Например: в сейфе 300, а не 350'))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dc, false), child: const Tx('Отмена')),
        FilledButton(onPressed: () => Navigator.pop(dc, true), child: Tx(txf('Отправить {0}', [store.data.nm(o.who)]))),
      ],
    ),
  );
  if (ok == true) await store.queryOp(o, ctl.text.trim().isEmpty ? 'Проверь сумму' : ctl.text.trim());
}

Future<void> fixSheet(BuildContext context, Op o) async {
  final x = o.amt.isNotEmpty ? o.amt[0] : o.spent!;
  final a = TextEditingController(text: fmtNum(x.a).replaceAll('\u00A0', ''));
  final n = TextEditingController();
  await sheet(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Tx('Исправить', style: TextStyle(fontSize: 22)),
      Muted(store.data.title(o)),
      if (o.q != null) Padding(padding: const EdgeInsets.only(top: 8), child: Tx(txf('Уточнение: {0}', [o.q]))),
      FieldLabel(txf('Сумма, {0}', [cl(x.c)])),
      TextField(controller: a, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 24, fontWeight: kThin)),
      const FieldLabel('Комментарий для финансового менеджера'),
      TextField(controller: n, decoration: InputDecoration(hintText: tx('Например: пересчитал, было 300'))),
      const SizedBox(height: 16),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: () async {
          final v = parseNum(a.text) ?? 0;
          if (v <= 0) return;
          await store.fixOp(o, v, n.text.trim());
          if (c.mounted) Navigator.pop(c);
        },
        child: const Tx('Отправить снова'),
      ),
    ]),
  );
}

/// Полоски «было → стало, пришло, ушло» по валютам.
class SummaryBars extends StatelessWidget {
  final int s, e;
  const SummaryBars(this.s, this.e, {super.key});
  @override
  Widget build(BuildContext c) {
    final sm = store.data.summary(s, e);
    final keys = sm.end.keys.where((k) => (sm.end[k] ?? 0).abs() > 0.004 || (sm.st[k] ?? 0).abs() > 0.004).toList();
    var mx = 1.0;
    for (final k in keys) {
      mx = [mx, sm.inn[k] ?? 0, -(sm.out[k] ?? 0)].reduce((a, b) => a > b ? a : b);
    }
    Widget bar(double v, Color col) => Container(
          height: 6,
          margin: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(color: lineC(c), borderRadius: BorderRadius.circular(3)),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(widthFactor: (v / mx).clamp(0, 1), child: Container(decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3)))),
        );
    if (keys.isEmpty) return const Muted('Операций нет');
    return Column(children: [
      for (final k in keys)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lineC(c)))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Tx(cl(k), style: TextStyle(fontWeight: kMid)),
              const Spacer(),
              Tx('${fmtNum(sm.st[k] ?? 0)} → ', style: TextStyle(fontSize: 18, fontWeight: kThin)),
              Tx(fmtNum(sm.end[k] ?? 0), style: const TextStyle(fontSize: 18)),
            ]),
            bar(sm.inn[k] ?? 0, accent(c)),
            Row(children: [const Muted('Пришло', size: 13), const Spacer(), Tx((sm.inn[k] ?? 0) > 0 ? '+${fmtNum(sm.inn[k]!)}' : '0', style: TextStyle(color: accent(c), fontSize: 13))]),
            bar(-(sm.out[k] ?? 0), muted(c)),
            Row(children: [const Muted('Ушло', size: 13), const Spacer(), Muted((sm.out[k] ?? 0) < 0 ? '−${fmtNum(sm.out[k]!)}' : '0', size: 13)]),
          ]),
        ),
    ]);
  }
}

Widget balances(BuildContext context) {
  final b = store.data.balance();
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Muted('В сейфе сейчас'),
    for (final e in b.entries.where((e) => e.value.abs() > 0.004))
      Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lineC(context)))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Tx('${e.value < 0 ? '−' : ''}${fmtNum(e.value)}', style: TextStyle(fontSize: 40, fontWeight: kThin, height: 1.2)),
          const SizedBox(width: 10),
          Tx(cl(e.key), style: TextStyle(fontSize: 18, fontWeight: kThin, color: muted(context))),
        ]),
      ),
  ]);
}

Widget bigCard(BuildContext c, String title, String sub, int n, VoidCallback onTap, {bool err = false}) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Theme.of(c).colorScheme.surfaceContainer, border: Border.all(color: lineC(c)), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(child: TwoLine(title, sub)),
          Tx('$n', style: TextStyle(fontSize: 30, fontWeight: kThin, color: err ? errC(c) : accent(c))),
        ]),
      ),
    );

void push(BuildContext c, Widget w) => Navigator.push(c, VRoute(builder: (_) => w));

/// «Ещё» для сотрудника, CEO и администратора.
class RoleMoreTab extends StatelessWidget {
  final List<(String, String, Widget, int)> items;
  final bool tickets;
  const RoleMoreTab(this.items, {super.key, this.tickets = true});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        const H1('Ещё'),
        if (store.paused) const PausedCard(),
        for (final (t, s, w, n) in items)
          LineRow(
            onTap: () => push(context, w),
            left: TwoLine(t, s),
            right: n > 0 ? Tx('$n', style: TextStyle(fontSize: 20, color: accent(context))) : Icon(Icons.chevron_right, color: muted(context)),
          ),
        LineRow(onTap: () => openColLoans(context), left: TwoLine('Займы у коллег', colOwedTxt(store.data) == null ? tx('Отдельно от кассы') : txf('Должны коллегам: {0}', [colOwedTxt(store.data)!])), right: Icon(Icons.chevron_right, color: muted(context))),
        LineRow(onTap: () => push(context, const TrainerScreen()), left: const TwoLine('Тренажёр', 'Задания на настоящих экранах, в демо'), right: Icon(Icons.chevron_right, color: muted(context))),
        if (tickets) LineRow(onTap: () => push(context, const TicketsScreen()), left: const TwoLine('Обращение к администратору', 'Ошибка, вопрос, предложение'), right: Icon(Icons.chevron_right, color: muted(context))),
        LineRow(onTap: () => push(context, const LockSettingsScreen()), left: const TwoLine('Вход в приложение', 'Отпечаток пальца, запасной PIN'), right: Icon(Icons.chevron_right, color: muted(context))),
        LineRow(onTap: () => push(context, const ServerScreen()), left: TwoLine('Сервер', 'Вход: ${store.sync.login ?? ''}'), right: Icon(Icons.chevron_right, color: muted(context))),
        LineRow(onTap: () => push(context, const UpdateScreen()), left: const TwoLine('Обновления', 'Версия и обновление'), right: Icon(Icons.chevron_right, color: muted(context))),
        LineRow(
          onTap: () => Navigator.push(context, VRoute(builder: (_) => const RulesScreen())),
          left: const TwoLine('Правила кассы', 'Что и как записывать'),
          right: Icon(Icons.chevron_right, color: muted(context)),
        ),
        LineRow(
          onTap: () => Navigator.push(context, VRoute(builder: (_) => const HelpScreen())),
          left: const TwoLine('Инструкция', 'Как работать в Vault'),
          right: Icon(Icons.chevron_right, color: muted(context)),
        ),
        LineRow(
          onTap: () => showThemeDialog(context),
          left: TwoLine('Тема оформления', themeN.value == 'light' ? 'Светлая' : 'Тёмная'),
          right: Icon(Icons.chevron_right, color: muted(context)),
        ),
        LineRow(
          onTap: () => sheet(context, (c) => const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [H1('Язык'), LangChips()])),
          left: TwoLine('Язык', kLangs[appLang] ?? ''),
          right: Icon(Icons.chevron_right, color: muted(context)),
        ),
      ]);
}

// ======================= сотрудник =======================

class EmpHomeTab extends StatelessWidget {
  final VoidCallback? toRequests;
  const EmpHomeTab({super.key, this.toRequests});
  @override
  Widget build(BuildContext context) {
    final d = store.data, me = store.me;
    final s = d.pstat(me);
    final mine = d.sorted().where((o) => (o.who == me || o.via == me) && o.type != T.open).toList();
    final toAck = d.sorted().where((o) => o.who == me && o.waitAck && o.active).toList();
    final drafts = mine.where((o) => o.st == 'draft').toList();
    final hasV = s.v.values.any((x) => x.abs() > 0.004);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      Row(children: [
        Expanded(child: StatTile('Мой долг', debtTxt(s.d).isEmpty ? tx('нет') : debtTxt(s.d), warn: s.over)),
        const SizedBox(width: 8),
        Expanded(child: StatTile('Подотчёт', hasV ? debtTxt(s.v) : tx('нет'), onTap: hasV ? () => openOpForm(context, type: T.rep, who: me) : null)),
      ]),
      if (d.hasMl(me)) Padding(padding: const EdgeInsets.only(top: 6), child: Muted('${txf('Месячный лимит {0}', [money(d.person(me)!.ml!, 'USD')])} · ${mlBalTxt(d.mlBal(me) ?? 0)}', size: 13)),
      if (s.over) Padding(padding: const EdgeInsets.only(top: 6), child: Tx('Просрочен возврат личного долга', style: TextStyle(color: warnC(context), fontSize: 13))),
      if (hasV) const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Нажмите «Подотчёт», чтобы отчитаться чеком', size: 12)),
      if (s.x.values.any((x) => x.abs() > 0.004)) Padding(padding: const EdgeInsets.only(top: 6), child: Muted(txf('На обмене: {0} · вернуть: «Записать» → «В кассу» → «С обмена»', [debtTxt(s.x)]), size: 12)),
      ...lentAskCards(context),
      for (final o in toAck)
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(border: Border.all(color: warnC(context)), borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Tx(txf('{0} взял для вас', [d.nm(o.via!)]), style: TextStyle(fontWeight: kMid)),
            ...amtTexts(context, o, size: 24),
            Muted('${o.pur == 'Подотчёт' ? tx('подотчёт') : tx('в долг')} · ${when(o.t)}${o.note.isNotEmpty ? ' · ${o.note}' : ''}'),
            const SizedBox(height: 10),
            FilledButton(onPressed: () => store.ackOp(o), child: const Tx('Подтверждаю: получил')),
            const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Пока не подтвердите, сумма числится на том, кто взял.', size: 13)),
          ]),
        ),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: ChoiceButton(Icons.mic_none_rounded, 'Диктофон', () => openVoice(context))),
        const SizedBox(width: 8),
        Expanded(child: ChoiceButton(Icons.add, 'Записать', () => openWrite(context), iconColor: Theme.of(context).colorScheme.onSurface)),
      ]),
      if (drafts.isNotEmpty) ...[
        H2(txf('Не оформлено · {0}', [drafts.length])),
        for (final o in drafts) DraftCard(o),
      ],
      const H2('Мои операции'),
      for (final o in mine.where((o) => o.st == 'query')) ReqCard(o),
      for (final o in mine.where((o) => o.st != 'query' && o.st != 'draft').take(10)) OpTile(o),
      if (mine.isEmpty) const Muted('Пока нет операций'),
    ]);
  }
}

/// Плитка «Мой долг» / «Подотчёт».
class StatTile extends StatelessWidget {
  final String label, value;
  final bool warn;
  final VoidCallback? onTap;
  const StatTile(this.label, this.value, {super.key, this.warn = false, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(border: Border.all(color: warn ? warnC(context) : lineC(context)), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Muted(label, size: 13),
            const SizedBox(height: 4),
            Tx(value, maxLines: 2, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w400, color: warn ? warnC(context) : null)),
          ]),
        ),
      );
}

class MyRequestsTab extends StatelessWidget {
  const MyRequestsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final list = store.data.sorted().where((o) => (o.who == store.me || o.via == store.me) && o.type != T.open).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Мои заявки'),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(child: ChoiceButton(Icons.south_west, 'В кассу', () => openCashDir(context, 'in'), iconColor: kInGreen)),
        const SizedBox(width: 8),
        Expanded(child: ChoiceButton(Icons.north_east, 'Из кассы', () => openCashDir(context, 'out'), iconColor: kOutRed)),
      ]),
      const SizedBox(height: 12),
      for (final o in list.where((o) => o.st == 'query')) ReqCard(o),
      for (final o in list.where((o) => o.st != 'query')) ShortOpRow(o),
      if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 24), child: Center(child: Muted('Заявок пока нет'))),
    ]);
  }
}

/// Короткая строка: «дата · время» и сумма. Нажатие — подробности.
class ShortOpRow extends StatelessWidget {
  final Op o;
  const ShortOpRow(this.o, {super.key});
  @override
  Widget build(BuildContext context) {
    final cancelled = !o.active || store.data.voided(o);
    final t = DateTime.fromMillisecondsSinceEpoch(o.t);
    final dot = o.st == 'query' || o.st == 'fixwait' ? warnC(context) : null;
    return LineRow(
      onTap: () => showOpSheet(context, o),
      left: Text('${two(t.day)}.${two(t.month)} · ${two(t.hour)}:${two(t.minute)}${o.st == 'draft' ? ' · ${tx(tx(tx(tx('не оформлено'))))}' : (o.st == 'pend' ? ' · ${tx(tx(tx(tx('ждёт'))))}' : '')}', style: TextStyle(color: muted(context))),
      right: Row(mainAxisSize: MainAxisSize.min, children: [
        if (linksOf(o).isNotEmpty) LinkIcon(o),
        Opacity(
          opacity: cancelled ? 0.55 : 1,
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final w in amtTexts(context, o)) cancelled ? DefaultTextStyle.merge(style: const TextStyle(decoration: TextDecoration.lineThrough), child: w) : w,
          ]),
        ),
        if (dot != null) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Icons.circle, size: 8, color: dot)),
      ]),
    );
  }
}

// ======================= обращения =======================

class TicketsScreen extends StatelessWidget {
  const TicketsScreen({super.key});

  Future<void> _new(BuildContext context) async {
    var topic = 'Ошибка', urg = 'Обычно';
    final text = TextEditingController();
    await sheet(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Tx('Обращение к администратору', style: TextStyle(fontSize: 22)),
          const Muted('Администратор получит его сразу. Пароли и коды сюда не пишите.'),
          const FieldLabel('Тема'),
          Chips(opts: const ['Ошибка', 'Вопрос', 'Предложение', 'Доступ'], value: topic, onSel: (v) => set(() => topic = v)),
          const FieldLabel('Срочность'),
          Chips(opts: const ['Обычно', 'Срочно'], value: urg, onSel: (v) => set(() => urg = v)),
          const FieldLabel('Что случилось'),
          TextField(controller: text, maxLines: 4, minLines: 3, textCapitalization: TextCapitalization.sentences),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: () async {
              if (text.text.trim().isEmpty) return;
              await store.addTicket(topic, urg, text.text.trim());
              if (c.mounted) Navigator.pop(c);
            },
            child: const Tx('Отправить администратору'),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Обращения')),
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _new(context), icon: const Icon(Icons.add), label: const Tx('Новое')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final list = store.data.tickets.where((t) => t.who == store.me).toList()..sort((a, b) => b.t.compareTo(a.t));
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
              if (list.isEmpty) const Muted('Обращений пока нет'),
              for (final t in list) TicketTile(t, admin: false),
            ]);
          },
        ),
      );
}

Color ticketColor(BuildContext c, String st) => st == 'Решено' ? factGreen(c) : muted(c);

/// Статус обращения: «решено» — зелёная галочка в кружке и зелёное слово (вариант 3), остальные — серые с точкой.
Widget ticketStatus(BuildContext c, String st) {
  if (st != 'Решено') return statusDot(c, st.toLowerCase(), muted(c));
  final g = factGreen(c);
  return Row(mainAxisSize: MainAxisSize.min, children: [
    Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: g, width: 1.5)),
      child: Icon(Icons.check, size: 12, color: g),
    ),
    const SizedBox(width: 6),
    Tx('решено', style: TextStyle(fontSize: 14, color: g, fontWeight: kMid)),
  ]);
}

class TicketTile extends StatelessWidget {
  final Ticket t;
  final bool admin;
  const TicketTile(this.t, {super.key, required this.admin});
  @override
  Widget build(BuildContext context) => LineRow(
        onTap: () => ticketSheet(context, t, admin: admin),
        left: TwoLine('${admin ? '${store.data.nm(t.who)} · ' : ''}${t.topic}${t.urg == 'Срочно' ? tx(tx(tx(tx(tx(' · срочно'))))) : ''}', '${when(t.t)} · ${t.text}'),
        right: ticketStatus(context, t.st),
      );
}

void ticketSheet(BuildContext context, Ticket t, {required bool admin}) {
  final reply = TextEditingController(text: t.reply ?? '');
  sheet(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tx('${t.topic} · ${store.data.nm(t.who)}', style: const TextStyle(fontSize: 22)),
      ticketStatus(c, t.st),
      const SizedBox(height: 10),
      Tx(t.text),
      if (!admin && t.reply != null) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(txf('Ответ администратора: {0}', [t.reply]), style: TextStyle(color: accent(c)))),
      if (admin) ...[
        const FieldLabel('Ответ'),
        TextField(controller: reply, maxLines: 3, minLines: 2, decoration: InputDecoration(hintText: tx('Что сделал или что ответить'))),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          OutlinedButton(onPressed: () async { await store.setTicket(t, 'В работе', reply.text.trim()); if (c.mounted) Navigator.pop(c); }, child: const Tx('В работу')),
          FilledButton(onPressed: () async { await store.setTicket(t, 'Решено', reply.text.trim()); if (c.mounted) Navigator.pop(c); }, child: const Tx('Решено')),
        ]),
      ],
      const H2('История'),
      for (final l in t.log) Padding(padding: const EdgeInsets.only(bottom: 6), child: Tx('${when((l[0] as num).toInt())} · ${l[1]}', style: const TextStyle(fontSize: 14))),
    ]),
  );
}

// ======================= CEO =======================

void reportSheet(BuildContext context, Report r) {
  sheet(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tx(txf('Отчёт: {0}', [r.per.toLowerCase()]), style: const TextStyle(fontSize: 22)),
      Muted(txf('{0} — {1} · прислан {2}', [day(r.s), day(r.e), when(r.t)])),
      const SizedBox(height: 8),
      SummaryBars(r.s, r.e),
      if (r.c.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Tx(txf('Комментарий: {0}', [r.c]), style: TextStyle(color: accent(c)))),
      const SizedBox(height: 16),
      if (store.role == 'ceo' && r.st == 'Отправлен')
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () async {
            await store.readReport(r);
            if (c.mounted) Navigator.pop(c);
          },
          child: const Tx('Прочитано'),
        )
      else if (r.rt != null)
        Muted(txf('Прочитано {0}', [when(r.rt!)])),
    ]),
  );
}

class CeoReportsTab extends StatelessWidget {
  const CeoReportsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final list = store.data.reports.toList()..sort((a, b) => b.t.compareTo(a.t));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Отчёты'),
      const Muted('Отчёты от финансового менеджера.'),
      const SizedBox(height: 8),
      if (list.isEmpty) const Muted('Пока не присылал'),
      for (final r in list)
        LineRow(
          onTap: () => reportSheet(context, r),
          left: TwoLine('${r.per} · ${day(r.s)} — ${day(r.e)}', txf('прислал {0}{1}', [when(r.t), r.c.isNotEmpty ? ' · ${r.c}' : ''])),
          right: statusDot(context, r.st == 'Отправлен' ? 'новый' : 'прочитан', r.st == 'Отправлен' ? warnC(context) : muted(context)),
        ),
      const SizedBox(height: 16),
      OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: () => push(context, const XlsScreen()), icon: const Icon(Icons.table_chart_outlined), label: const Tx('Архив Excel')),
    ]);
  }
}

class CeoMovesTab extends StatelessWidget {
  const CeoMovesTab({super.key});
  @override
  Widget build(BuildContext context) {
    final list = store.data.sorted().where((o) => o.who == store.me).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Мои движения'),
      const Muted('Что вы дали в кассу или забрали. Каждое движение подтверждает финансовый менеджер.'),
      const SizedBox(height: 12),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: () => openOpForm(context, type: T.ceo, who: store.me),
        child: const Tx('Дал / Забрал'),
      ),
      const SizedBox(height: 8),
      for (final o in list.where((o) => o.st == 'query')) ReqCard(o),
      for (final o in list.where((o) => o.st != 'query')) OpTile(o),
      if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 16), child: Muted('Пока нет')),
    ]);
  }
}

class ApproveScreen extends StatelessWidget {
  const ApproveScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Новые люди')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final w = store.data.ranked(store.data.people.where((p) => p.st == 'wait'));
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Muted('Их добавили финансовый менеджер или администратор. До утверждения человек не может войти.'),
              const SizedBox(height: 8),
              if (w.isEmpty) const Muted('Никто не ждёт'),
              for (final p in w)
                LineRow(
                  left: TwoLine(p.n, [p.r, rightsNames[p.rights] ?? p.rights].where((x) => x.isNotEmpty).join(' · ')),
                  right: Wrap(spacing: 6, children: [
                    TextButton(onPressed: () => store.approvePerson(p, false), child: const Tx('Отклонить')),
                    FilledButton(onPressed: () => store.approvePerson(p, true), child: const Tx('Утвердить')),
                  ]),
                ),
            ]);
          },
        ),
      );
}

/// «Месячные лимиты» (вместо зарплаты, ставит CEO; утверждённое демо 28.12).
class MonthlyLimitsScreen extends StatelessWidget {
  const MonthlyLimitsScreen({super.key});

  static String ymName(int ym) => '${tx(months[ym % 100 - 1])} ${ym ~/ 100}';

  static String balTxt(double b) => mlBalTxt(b);

  Future<void> _edit(BuildContext context, Person p) async {
    final n = DateTime.now();
    final cur = n.year * 100 + n.month, next = n.month == 12 ? (n.year + 1) * 100 + 1 : cur + 1;
    final a = TextEditingController(text: p.ml == null ? '' : fmtNum(p.ml!).replaceAll('\u00A0', ''));
    final b = TextEditingController(text: fmtNum(p.mlStart).replaceAll('\u00A0', ''));
    var from = p.mlFrom ?? next;
    var err = '';
    await sheet(
      context,
      (c) => StatefulBuilder(builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tx(txf('Лимит · {0}', [p.n]), style: const TextStyle(fontSize: 22)),
        const FieldLabel('Сколько в месяц, \$'),
        TextField(controller: a, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin), decoration: InputDecoration(hintText: tx('пусто — без месячного лимита'))),
        const FieldLabel('С какого месяца считать'),
        Chips(opts: [for (final x in {if (p.mlFrom != null) p.mlFrom!, cur, next}) '$x'], value: '$from', label: (k) => ymName(int.parse(k)), onSel: (v) => set(() => from = int.parse(v))),
        const FieldLabel('Стартовый баланс, \$'),
        TextField(controller: b, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), style: TextStyle(fontSize: 22, fontWeight: kThin)),
        const Padding(padding: EdgeInsets.only(top: 4), child: Muted('0 — начинаем с чистого листа. Плюс — остаток с прошлого месяца, минус — уже взятое сверх (долг).', size: 13)),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Tx(err, style: TextStyle(color: errC(c), fontSize: 13))),
        const SizedBox(height: 16),
        Row(children: [
          SheetBack(() => Navigator.pop(c)),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () async {
                final v = a.text.trim().isEmpty ? null : parseNum(a.text);
                final st = b.text.trim().isEmpty ? 0.0 : parseNum(b.text.replaceAll('−', '-'));
                if (a.text.trim().isNotEmpty && (v == null || v <= 0)) return set(() => err = tx('Введите сумму в месяц'));
                if (st == null) return set(() => err = tx('Стартовый баланс — число, можно 0'));
                try {
                  await store.setMonthly(p, v, from, st);
                } on Blocked {
                  return;
                }
                if (c.mounted) Navigator.pop(c);
              },
              child: const Tx('Сохранить'),
            ),
          ),
        ]),
      ])),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Месячные лимиты')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final d = store.data;
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Muted('Вместо зарплаты. 1-го числа каждому на баланс приходит его лимит, всё взятое «себе» списывается. Остаток переходит на следующий месяц, перебор — долг, его покрывает новый лимит. Видите и меняете только вы.'),
              for (final p in d.ranked(d.people.where((p) => p.st == 'on')))
                Builder(builder: (c) {
                  final bal = d.mlBal(p.id);
                  return LineRow(
                    onTap: () => _edit(c, p),
                    left: TwoLine(p.n, p.ml == null ? tx('лимит не задан') : txf('месячный лимит {0} · считаем с {1}', [money(p.ml!, 'USD'), ymName(p.mlFrom!).toLowerCase()])),
                    right: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      if (bal == null) const Muted('не задан') else Tx(balTxt(bal), style: TextStyle(color: bal < -0.004 ? errC(c) : null)),
                      Tx(p.ml == null ? tx('Задать ›') : tx('Изменить ›'), style: TextStyle(color: sysBlue(c), fontSize: 13)),
                    ]),
                  );
                }),
              const Padding(padding: EdgeInsets.only(top: 12), child: Muted('Менеджер и сотрудники окон про лимиты не видят — только цифры «лимит · баланс» в карточках и отчётах.', size: 13)),
            ]);
          },
        ),
      );
}

class CeoLimitsScreen extends StatelessWidget {
  const CeoLimitsScreen({super.key});

  Future<void> _edit(BuildContext context, Person p) async {
    final u = TextEditingController(text: p.limUsd == null ? '' : fmtNum(p.limUsd!).replaceAll('\u00A0', ''));
    final sa = TextEditingController(text: p.sal == null ? '' : fmtNum(p.sal!.a).replaceAll('\u00A0', ''));
    var sc = p.sal?.c ?? 'TMT';
    await sheet(
      context,
      (c) => StatefulBuilder(builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tx(txf('Лимит: {0}', [p.n]), style: const TextStyle(fontSize: 22)),
        const Muted('Один лимит в долларах. Любая валюта, которую человек берёт, пересчитывается в \$ по текущему курсу.'),
        const FieldLabel('Лимит, \$'),
        TextField(controller: u, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin), decoration: InputDecoration(hintText: tx('пусто — без лимита'))),
        const FieldLabel('Оклад в месяц'),
        Chips(opts: const ['TMT', 'USD'], value: sc, label: (k) => cl(k), onSel: (v) => set(() => sc = v)),
        TextField(controller: sa, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin), decoration: InputDecoration(hintText: tx('пусто — оклад не задан'))),
        const Muted('ЗП из сейфа засчитывается в оклад месяца. Всё, что сверх оклада, становится личным долгом и входит в лимит.', size: 13),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () async {
            final a = parseNum(u.text);
            final s2 = parseNum(sa.text);
            await store.setLimit(p, a != null && a > 0 ? a : null);
            await store.setSalary(p, s2 != null && s2 > 0 ? Amt(sc, s2) : null);
            if (c.mounted) Navigator.pop(c);
          },
          child: const Tx('Сохранить'),
        ),
      ])),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Лимиты')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) => ListView(padding: const EdgeInsets.all(16), children: [
            const Muted('Сколько человек может держать у себя без согласия (личный долг и подотчёт вместе), в долларах, и его оклад в месяц. Нажмите на человека, чтобы изменить.'),
            for (final p in store.data.ranked(store.data.people.where((p) => p.st == 'on')))
              LineRow(
                onTap: () => _edit(c, p),
                left: TwoLine(p.n, p.sal == null ? txf('оклад не задан{0}', [p.r.isEmpty ? '' : ' · ${p.r}']) : txf('оклад {0} {1}', [fmtNum(p.sal!.a), cl(p.sal!.c)])),
                right: p.limUsd == null ? const Muted('без лимита') : Tx(money(p.limUsd!, 'USD')),
              ),
          ]),
        ),
      );
}

// ======================= администратор =======================

class AdminUsersTab extends StatefulWidget {
  /// Финменеджер: добавляет и приглашает сотрудников, права не меняет.
  final bool manager;
  /// Администратор, вкладка «Люди»: только список со статусом, без правки.
  final bool listOnly;
  const AdminUsersTab({super.key, this.manager = false, this.listOnly = false});
  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab> {
  Map<String, String> logins = {};
  Map<String, int?> ago = {}; // сколько секунд назад человек был на связи
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _loadLogins();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _loadLogins());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _loadLogins() async {
    try {
      final u = await store.serverUsers();
      if (!mounted) return;
      setState(() {
        logins = {for (final x in u) x['person'] as String: x['login'] as String};
        ago = {};
        for (final x in u) {
          final p = x['person'] as String, a = (x['ago'] as num?)?.toInt();
          if (!ago.containsKey(p) || (a != null && (ago[p] == null || a < ago[p]!))) ago[p] = a;
        }
      });
    } catch (_) {}
  }

  /// «онлайн» — связь с сервером за последние 2 минуты.
  Widget _seen(BuildContext c, String person) {
    if (!logins.containsKey(person)) return const Muted('нет входа', size: 12);
    final a = ago[person];
    if (a == null) return const Muted('ещё не входил', size: 12);
    if (a < 120) return statusDot(c, 'онлайн', accent(c));
    final t = DateTime.now().subtract(Duration(seconds: a)).millisecondsSinceEpoch;
    final txt = a < 3600 ? txf('был {0} мин назад', [a ~/ 60]) : txf('был {0}', [when(t)]);
    return statusDot(c, txt, muted(c));
  }

  Future<void> _edit(Person? p) async {
    final name = TextEditingController(text: p?.n ?? '');
    final pos = TextEditingController(text: p?.r ?? '');
    var rights = p?.rights ?? 'employee', st = p?.st ?? 'wait';
    await sheet(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Tx(p?.n ?? 'Новый человек', style: const TextStyle(fontSize: 22)),
          const FieldLabel('Имя'),
          TextField(controller: name, textCapitalization: TextCapitalization.words),
          const FieldLabel('Должность (необязательно)'),
          TextField(controller: pos, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('Как называется его работа'))),
          const FieldLabel('Права'),
          if (widget.manager)
            Muted(txf('{0} · права выбирает администратор', [tx(rightsNames[rights] ?? rights)]))
          else
            Chips(opts: rightsNames.keys.toList(), value: rights, label: (k) => rightsNames[k]!, onSel: (v) => set(() => rights = v)),
          if (p != null && p.st != 'wait') ...[
            const FieldLabel('Статус'),
            Chips(opts: const ['on', 'off'], value: st, label: (k) => k == 'on' ? tx('активен') : tx('отключён'), onSel: (v) => set(() => st = v)),
          ],
          Padding(padding: const EdgeInsets.only(top: 8), child: Muted(p == null ? (store.ceoApprove ? 'Новый человек сможет войти после утверждения CEO.' : 'Человек сразу активен. Потом нажмите на него → «Пригласить».') : 'Отключённый не входит, история и долги остаются.')),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: () async {
              if (p == null) {
                if (name.text.trim().isEmpty) return;
                await store.addPerson(name.text.trim(), pos.text.trim(), rights: widget.manager ? 'employee' : rights);
              } else {
                await store.editPerson(p, name: name.text.trim(), pos: pos.text.trim(), rights: widget.manager ? null : rights, st: st);
              }
              if (c.mounted) Navigator.pop(c);
            },
            child: Tx(p == null ? (store.ceoApprove ? 'Добавить и отправить CEO' : 'Добавить') : 'Сохранить'),
          ),
          if (p != null) ...[
            const SizedBox(height: 10),
            FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () {
                Navigator.pop(c);
                _invite(p);
              },
              child: const Tx('Пригласить по ссылке'),
            ),
            if (!widget.manager) const SizedBox(height: 10),
            if (!widget.manager) OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () {
                Navigator.pop(c);
                _issue(p);
              },
              child: Tx(logins[p.id] == null ? 'Выдать вход' : 'Новый код входа (${logins[p.id]})'),
            ),
          ],
        ]),
      ),
    );
  }

  /// Приглашение: ссылка на приложение + одноразовый код на 48 ч. Свой код человек задаёт сам.
  Future<void> _invite(Person p) async {
    final login = TextEditingController(text: logins[p.id] ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dc) => AlertDialog(
        title: Tx(txf('Пригласить: {0}', [p.n])),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: login, autocorrect: false, decoration: InputDecoration(labelText: tx('Логин (латиницей)'))),
          const SizedBox(height: 8),
          const Muted('Человек получит ссылку на приложение и код приглашения. Свой код входа он придумает сам.', size: 13),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc, false), child: const Tx('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Tx('Создать')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final (lg, code) = await store.invite(p, login.text.trim());
      await _loadLogins();
      if (!mounted) return;
      final text = txf('Vault — учёт кассы.\n1) Скачайте приложение: {0}\n2) Откройте эту ссылку — код впишется сам: {3}\n   Или откройте Vault → «У меня приглашение».\n3) Код приглашения: {1} (действует 48 часов, один раз).\nЛогин: {2}', [kDownloadUrl, code, lg, '${kDownloadUrl}i.html#$code']);
      await showDialog<void>(
        context: context,
        builder: (dc) => AlertDialog(
          title: const Tx('Приглашение готово'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelectableText(code, style: TextStyle(fontSize: 28, fontWeight: kThin, letterSpacing: 2)),
            const SizedBox(height: 8),
            Muted(txf('Логин: {0} · действует 48 часов, один раз', [lg]), size: 13),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => Navigator.push(dc, VRoute(builder: (_) => const HelpScreen(only: 'invite'))),
                icon: const Icon(Icons.help_outline, size: 18),
                label: const Tx('Как подключить нового человека'),
              ),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () async {
                await store.revokeInvite(p);
                if (dc.mounted) Navigator.pop(dc);
                if (mounted) toast(context, 'Приглашение отозвано');
              },
              child: const Tx('Отозвать'),
            ),
            FilledButton.icon(onPressed: () => SharePlus.instance.share(ShareParams(text: text)), icon: const Icon(Icons.share_outlined), label: const Tx('Поделиться')),
          ],
        ),
      );
    } catch (e) {
      if (mounted) toast(context, 'Не получилось: ${e is ApiException ? e.message : e}');
    }
  }

  Future<void> _issue(Person p) async {
    final login = TextEditingController(text: logins[p.id] ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dc) => AlertDialog(
        title: Tx(txf('Вход для {0}', [p.n])),
        content: TextField(controller: login, autocorrect: false, decoration: InputDecoration(labelText: tx('Логин (латиницей)'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc, false), child: const Tx('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Tx('Выдать')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final r = await store.createLogin(p.id, login.text.trim());
      await _loadLogins();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dc) => AlertDialog(
          title: const Tx('Вход выдан'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Tx('Логин: ${r['login']}'),
            const SizedBox(height: 6),
            SelectableText(txf('Код: {0}', [r['code']]), style: TextStyle(fontSize: 26, fontWeight: kThin)),
            const SizedBox(height: 10),
            const Muted('Код показывается один раз. Передайте его человеку лично, не в чат.'),
            if (p.st == 'wait') const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Войти получится после утверждения CEO.')),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(dc), child: const Tx('Готово'))],
        ),
      );
    } catch (e) {
      if (mounted) toast(context, txf('Не получилось: {0}', [e]));
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (c, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
          H1(widget.manager || widget.listOnly ? 'Люди' : 'Права доступа'),
          if (!widget.listOnly)
            Muted(widget.manager ? 'Новых людей добавляете вы: имя, должность, приглашение. Права выбирает администратор.' : 'Нажмите на человека: права, вход, номера. Новых людей добавляет финансовый менеджер.'),
          const SizedBox(height: 8),
          for (final p in store.data.ranked(store.data.people.where((p) => p.st != 'rejected')))
            LineRow(
              onTap: widget.listOnly || (widget.manager && (p.rights != 'employee' || p.id == store.me)) ? null : () => _edit(p),
              left: TwoLine('${p.n}${p.st == 'off' ? ' · отключён' : p.st == 'wait' ? ' · ждёт CEO' : ''}', [p.r, if (logins[p.id] != null) 'вход: ${logins[p.id]}'].where((x) => x.isNotEmpty).join(' · ')),
              right: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                statusDot(c, rightsNames[p.rights] ?? p.rights, muted(c)),
                if (!widget.manager) ...[const SizedBox(height: 4), _seen(c, p.id)],
              ]),
            ),
          const SizedBox(height: 14),
          if (widget.manager) FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: () => _edit(null), child: const Tx('Добавить человека')),
          if (!widget.manager && !widget.listOnly) ...[
            const H2('Что дают права'),
            const LineRow(left: Tx('Сотрудник'), right: Muted('свои операции и заявки')),
            const LineRow(left: Tx('Финансовый менеджер'), right: Muted('подтверждает, ведёт учёт, добавляет людей')),
            const LineRow(left: Tx('CEO'), right: Muted('видит всё, утверждает людей, лимиты')),
            const LineRow(left: Tx('Администратор'), right: Muted('права, входы, обращения')),
          ],
        ]),
      );
}

class AdminTicketsTab extends StatelessWidget {
  const AdminTicketsTab({super.key});
  @override
  Widget build(BuildContext context) {
    int rank(Ticket t) => t.st == 'Решено' ? 1 : 0;
    final list = store.data.tickets.toList()..sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : b.t.compareTo(a.t));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Обращения'),
      const Muted('Сюда приходят обращения от всех. Ответ увидит автор.'),
      const SizedBox(height: 8),
      if (list.isEmpty) const Muted('Обращений нет'),
      for (final t in list) TicketTile(t, admin: true),
    ]);
  }
}

class AdminServerTab extends StatelessWidget {
  const AdminServerTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = store, d = s.data;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Сервер'),
      KV('Связь с сервером', s.syncing ? 'синхронизация…' : (s.online == false ? 'нет связи' : 'есть')),
      KV('Последняя', s.sync.lastOk == 0 ? 'ещё не было' : when(s.sync.lastOk)),
      KV('Людей', '${d.people.length}'),
      KV('Операций', '${d.ops.length}'),
      KV('Пересчётов', '${d.rc.length}'),
      KV('Обращений', '${d.tickets.length}'),
      KV('Не отправлено', '${s.sync.dirty.length}'),
      const SizedBox(height: 14),
      FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: s.syncing ? null : () => s.syncNow(), child: const Tx('Синхронизировать сейчас')),
      const SizedBox(height: 14),
      const Muted('Резервная копия базы на сервере — каждую ночь в 03:15.', size: 13),
      const H2('Новые люди'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Tx('Новых людей утверждает CEO'),
        subtitle: Tx(store.ceoApprove ? 'Добавленный вами человек ждёт «да» от CEO' : 'Добавленный вами человек сразу активен'),
        value: store.ceoApprove,
        onChanged: (v) => store.setCeoApprove(v),
      ),
      const McpBlock(),
      const AdminSafetyBlock(),
    ]);
  }
}

/// Нужен для кнопки фото в карточке, когда фото есть только на сервере.
Future<File?> photoFile(Op o) async {
  final p = await store.fetchPhoto(o);
  return p == null ? null : File(p);
}

// ======================= режим проверки =======================

/// Администратор выбирает, чьими глазами посмотреть на приложение (вход — двойной тап, с откликом).
class ViewAsScreen extends StatefulWidget {
  const ViewAsScreen({super.key});
  @override
  State<ViewAsScreen> createState() => _ViewAsScreenState();
}

class _ViewAsScreenState extends State<ViewAsScreen> {
  String? busy;

  Future<void> _enter(Person p) async {
    if (busy != null) return;
    setState(() => busy = p.id);
    final nav = Navigator.of(context);
    final m = ScaffoldMessenger.of(context);
    final err = await store.viewAs(p.id);
    if (err != null) {
      if (mounted) setState(() => busy = null);
      m.showSnackBar(SnackBar(content: Tx(err)));
      return;
    }
    nav.popUntil((r) => r.isFirst);
    m.showSnackBar(SnackBar(content: Tx(txf('Вы вошли как {0}', [p.n])), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Режим проверки')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Muted('Двойной тап по человеку: приложение откроется так, как видит его он, со всеми его кнопками. Каждое действие на сервере записывается как ваше.'),
          const SizedBox(height: 8),
          for (final p in store.data.ranked(store.data.people.where((p) => p.st == 'on' && p.id != store.sync.person)))
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(color: busy == p.id ? accent(context).withValues(alpha: 0.16) : Colors.transparent, borderRadius: BorderRadius.circular(8)),
              child: LineRow(
                // Только двойной тап: одиночный ничего не делает, без окон и вопросов.
                onDoubleTap: () => _enter(p),
                left: Padding(padding: const EdgeInsets.only(left: 8), child: TwoLine(p.n, p.r)),
                right: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: busy == p.id
                      ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: accent(context)))
                      : statusDot(context, rightsNames[p.rights] ?? p.rights, accent(context)),
                ),
              ),
            ),
        ]),
      );
}

/// Режим проверки: кнопка «↩ Сердар» в шапке (жёлтой полосы нет). Выход — двойной тап, с откликом.
class CheckBackButton extends StatefulWidget {
  const CheckBackButton({super.key});
  @override
  State<CheckBackButton> createState() => _CheckBackButtonState();
}

class _CheckBackButtonState extends State<CheckBackButton> {
  bool busy = false, hint = false;

  Future<void> _back() async {
    if (busy) return;
    setState(() => busy = true);
    final m = ScaffoldMessenger.of(context);
    final err = await store.viewAs(null);
    if (mounted) setState(() => busy = false);
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(content: Tx(err ?? txf('Вы снова {0}', [store.myName])), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    // Коралловая (утверждённое демо 27.12): рамка, стрелка и имя коралловые, лёгкая коралловая подложка.
    final k = coral(context);
    final real = store.data.nm(store.sync.person ?? '');
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AnimatedScale(
        scale: busy ? 0.94 : 1,
        duration: const Duration(milliseconds: 120),
        child: Material(
          color: k.withValues(alpha: busy || hint ? 0.22 : 0.10),
          shape: StadiumBorder(side: BorderSide(color: k)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () {
              // Одиночный тап только подсказывает.
              setState(() => hint = true);
              Future.delayed(const Duration(milliseconds: 350), () {
                if (mounted) setState(() => hint = false);
              });
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Tx('Дважды — вернуться к себе'), duration: const Duration(milliseconds: 1200), behavior: SnackBarBehavior.floating));
            },
            onDoubleTap: _back,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                busy ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: k)) : Icon(Icons.undo, size: 16, color: k),
                const SizedBox(width: 6),
                Text(real, style: TextStyle(fontSize: 14, color: k, fontWeight: kMid)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
