import 'dart:io';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'lock.dart';
import 'more.dart';
import 'op_form.dart';
import 'server.dart';

// ======================= общие куски =======================

/// Карточка заявки: у казначея — подтвердить или на уточнение, у автора — исправить.
class ReqCard extends StatelessWidget {
  final Op o;
  const ReqCard(this.o, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final mine = o.who == store.me;
    final x = o.amt.isNotEmpty ? o.amt[0] : null;
    final p = d.person(o.who);
    final over = o.type == T.take && x != null && p?.lim?[x.c] != null && -x.a > p!.lim![x.c]!;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(d.nm(o.who), style: const TextStyle(fontWeight: FontWeight.w500))),
          if (o.type == T.ceo) Padding(padding: const EdgeInsets.only(right: 8), child: statusDot(context, 'движение CEO', accent(context))),
          Muted(when(o.t), size: 13),
        ]),
        Muted(d.title(o)),
        const SizedBox(height: 6),
        ...amtTexts(context, o, size: 24),
        if (o.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(o.note)),
        if (o.due != null) Muted('Вернуть до ${day(o.due!)}'),
        if (o.spent != null) Muted('Потратил ${money(o.spent!.a, o.spent!.c)} по чеку'),
        if (over) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Сверх лимита ${money(p!.lim![x!.c]!, x.c)}', style: TextStyle(color: warnC(context)))),
        if (o.photo != null) TextButton.icon(onPressed: () => showOpSheet(context, o), icon: const Icon(Icons.receipt_long_outlined, size: 18), label: const Text('Фото чека')),
        if (o.st == 'query' && o.q != null)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: errC(context), width: 2))),
            child: Text('Мердан: ${o.q}'),
          ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (store.isTreasurer) ...[
            FilledButton(onPressed: () => store.confirmOp(o), child: Text(o.type == T.xfer ? 'Получил' : 'Подтвердить')),
            if (o.st == 'pend') OutlinedButton(onPressed: () => queryDialog(context, o), child: const Text('На уточнение')),
          ] else if (mine && o.st == 'query')
            FilledButton(onPressed: () => fixSheet(context, o), child: const Text('Исправить')),
        ]),
      ]),
    );
  }
}

Future<void> queryDialog(BuildContext c, Op o) async {
  final ctl = TextEditingController();
  final ok = await showDialog<bool>(
    context: c,
    builder: (dc) => AlertDialog(
      title: const Text('На уточнение'),
      content: TextField(controller: ctl, autofocus: true, decoration: const InputDecoration(hintText: 'Например: в сейфе 300, а не 350')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('Отмена')),
        FilledButton(onPressed: () => Navigator.pop(dc, true), child: Text('Отправить ${store.data.nm(o.who)}')),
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
      const Text('Исправить', style: TextStyle(fontSize: 22)),
      Muted(store.data.title(o)),
      if (o.q != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Мердан: ${o.q}')),
      FieldLabel('Сумма, ${cl(x.c)}'),
      TextField(controller: a, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w300)),
      const FieldLabel('Комментарий для Мердана'),
      TextField(controller: n, decoration: const InputDecoration(hintText: 'Например: пересчитал, было 300')),
      const SizedBox(height: 16),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: () async {
          final v = parseNum(a.text) ?? 0;
          if (v <= 0) return;
          await store.fixOp(o, v, n.text.trim());
          if (c.mounted) Navigator.pop(c);
        },
        child: const Text('Отправить снова'),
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
              Text(cl(k), style: const TextStyle(fontWeight: FontWeight.w500)),
              const Spacer(),
              Text('${fmtNum(sm.st[k] ?? 0)} → ', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w300)),
              Text(fmtNum(sm.end[k] ?? 0), style: const TextStyle(fontSize: 18)),
            ]),
            bar(sm.inn[k] ?? 0, accent(c)),
            Row(children: [const Muted('Пришло', size: 13), const Spacer(), Text((sm.inn[k] ?? 0) > 0 ? '+${fmtNum(sm.inn[k]!)}' : '0', style: TextStyle(color: accent(c), fontSize: 13))]),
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
          Text('${e.value < 0 ? '−' : ''}${fmtNum(e.value)}', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w300, height: 1.2)),
          const SizedBox(width: 10),
          Text(cl(e.key), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w300, color: muted(context))),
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
          Text('$n', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w300, color: err ? errC(c) : accent(c))),
        ]),
      ),
    );

void push(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));

/// «Ещё» для сотрудника, CEO и администратора.
class RoleMoreTab extends StatelessWidget {
  final List<(String, String, Widget, int)> items;
  const RoleMoreTab(this.items, {super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        const H1('Ещё'),
        for (final (t, s, w, n) in items)
          LineRow(
            onTap: () => push(context, w),
            left: TwoLine(t, s),
            right: n > 0 ? Text('$n', style: TextStyle(fontSize: 20, color: accent(context))) : Icon(Icons.chevron_right, color: muted(context)),
          ),
        LineRow(onTap: () => push(context, const TicketsScreen()), left: const TwoLine('Обращение к сисадмину', 'Ошибка, вопрос, предложение'), right: Icon(Icons.chevron_right, color: muted(context))),
        LineRow(onTap: () => push(context, const PinScreen(mode: PinMode.change)), left: const TwoLine('Сменить PIN', 'Код входа в приложение'), right: Icon(Icons.chevron_right, color: muted(context))),
        LineRow(onTap: () => push(context, const ServerScreen()), left: TwoLine('Сервер', 'Вход: ${store.sync.login ?? ''}'), right: Icon(Icons.chevron_right, color: muted(context))),
        LineRow(onTap: () => push(context, const UpdateScreen()), left: const TwoLine('Обновления', 'Версия и обновление'), right: Icon(Icons.chevron_right, color: muted(context))),
        const LineRow(left: TwoLine('Язык', 'Русский · туркменский добавим позже')),
      ]);
}

// ======================= сотрудник =======================

class EmpHomeTab extends StatelessWidget {
  final VoidCallback? toRequests;
  const EmpHomeTab({super.key, this.toRequests});
  @override
  Widget build(BuildContext context) {
    final d = store.data, me = store.me;
    final p = d.person(me);
    final s = d.pstat(me);
    final mine = d.sorted().where((o) => o.who == me && o.type != T.open).toList();
    final pend = mine.where((o) => o.st == 'pend').length, q = mine.where((o) => o.st == 'query').length;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      Muted(p?.r ?? ''),
      const SizedBox(height: 8),
      KV('Мой долг', debtTxt(s.d).isEmpty ? 'нет' : debtTxt(s.d)),
      KV('Подотчёт', debtTxt(s.v).isEmpty ? 'нет' : debtTxt(s.v)),
      if (s.over) Text('Просрочен возврат личного долга', style: TextStyle(color: errC(context))),
      if (pend + q > 0)
        bigCard(context, 'Мои заявки', [if (pend > 0) 'ждут Мердана: $pend', if (q > 0) 'на уточнении: $q'].join(' · '), pend + q, toRequests ?? () {}, err: q > 0),
      const H2('Записать'),
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.25,
        children: [
          for (final t in [T.take, T.put, T.ret, T.rep])
            OutlinedButton(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              onPressed: () => openOpForm(context, type: t, who: me),
              child: Text(T.names[t]!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.2)),
            ),
        ],
      ),
      const SizedBox(height: 8),
      const Muted('Заявка сразу уходит Мердану. Если его нет на месте, деньги можно взять — главное записать.', size: 13),
      const H2('Мои операции'),
      for (final o in mine.where((o) => o.st == 'query')) ReqCard(o),
      for (final o in mine.where((o) => o.st != 'query').take(10)) OpTile(o),
      if (mine.isEmpty) const Muted('Пока нет операций'),
      const SizedBox(height: 16),
      const Muted('Остаток всего сейфа видят казначей и CEO.', size: 13),
    ]);
  }
}

class MyRequestsTab extends StatelessWidget {
  const MyRequestsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final list = store.data.sorted().where((o) => o.who == store.me && o.type != T.open).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Мои заявки'),
      const Muted('Ждёт Мердана, подтверждено или на уточнении.'),
      const SizedBox(height: 8),
      for (final o in list.where((o) => o.st == 'query')) ReqCard(o),
      for (final o in list.where((o) => o.st != 'query')) OpTile(o),
      if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 24), child: Center(child: Muted('Заявок пока нет'))),
    ]);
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
          const Text('Обращение к сисадмину', style: TextStyle(fontSize: 22)),
          const Muted('Сердар получит его сразу. Пароли и коды сюда не пишите.'),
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
            child: const Text('Отправить Сердару'),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Обращения')),
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _new(context), icon: const Icon(Icons.add), label: const Text('Новое')),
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

Color ticketColor(BuildContext c, String st) => st == 'Решено' ? muted(c) : (st == 'В работе' ? accent(c) : warnC(c));

class TicketTile extends StatelessWidget {
  final Ticket t;
  final bool admin;
  const TicketTile(this.t, {super.key, required this.admin});
  @override
  Widget build(BuildContext context) => LineRow(
        onTap: () => ticketSheet(context, t, admin: admin),
        left: TwoLine('${admin ? '${store.data.nm(t.who)} · ' : ''}${t.topic}${t.urg == 'Срочно' ? ' · срочно' : ''}', '${when(t.t)} · ${t.text}'),
        right: statusDot(context, t.st.toLowerCase(), ticketColor(context, t.st)),
      );
}

void ticketSheet(BuildContext context, Ticket t, {required bool admin}) {
  final reply = TextEditingController(text: t.reply ?? '');
  sheet(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${t.topic} · ${store.data.nm(t.who)}', style: const TextStyle(fontSize: 22)),
      statusDot(c, t.st.toLowerCase(), ticketColor(c, t.st)),
      const SizedBox(height: 10),
      Text(t.text),
      if (!admin && t.reply != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Ответ Сердара: ${t.reply}', style: TextStyle(color: accent(c)))),
      if (admin) ...[
        const FieldLabel('Ответ'),
        TextField(controller: reply, maxLines: 3, minLines: 2, decoration: const InputDecoration(hintText: 'Что сделал или что ответить')),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          OutlinedButton(onPressed: () async { await store.setTicket(t, 'В работе', reply.text.trim()); if (c.mounted) Navigator.pop(c); }, child: const Text('В работу')),
          FilledButton(onPressed: () async { await store.setTicket(t, 'Решено', reply.text.trim()); if (c.mounted) Navigator.pop(c); }, child: const Text('Решено')),
        ]),
      ],
      const H2('История'),
      for (final l in t.log) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('${when((l[0] as num).toInt())} · ${l[1]}', style: const TextStyle(fontSize: 14))),
    ]),
  );
}

// ======================= CEO =======================

class CeoHomeTab extends StatelessWidget {
  final VoidCallback toReports;
  const CeoHomeTab({super.key, required this.toReports});
  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final now = DateTime.now().millisecondsSinceEpoch;
    final pend = d.ops.where((o) => o.st == 'pend' || o.st == 'query').toList();
    final minePend = pend.where((o) => o.who == store.me).length;
    final debt = <String, double>{}, adv = <String, double>{};
    for (final p in d.people) {
      final x = d.pstat(p.id);
      x.d.forEach((c, a) { if (a > 0) debt[c] = (debt[c] ?? 0) + a; });
      x.v.forEach((c, a) { if (a > 0) adv[c] = (adv[c] ?? 0) + a; });
    }
    final over = d.people.where((p) => d.pstat(p.id).over).map((p) => p.n).toList();
    final unread = d.reports.where((r) => r.st == 'Отправлен').toList()..sort((a, b) => a.t.compareTo(b.t));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      balances(context),
      if (unread.isNotEmpty) bigCard(context, 'Новый отчёт от Мердана', '${unread.last.per} · ${when(unread.last.t)}', unread.length, () => reportSheet(context, unread.last)),
      const H2('За неделю'),
      SummaryBars(now - 7 * 86400000, now),
      const H2('Состояние'),
      LineRow(left: const Text('Ждут подтверждения Мердана'), right: Text('${pend.length}${minePend > 0 ? ' · ваших $minePend' : ''}')),
      LineRow(left: const Text('Компания должна вам'), right: debtTxt(d.oweCeo()).isEmpty ? const Muted('ничего') : Text(debtTxt(d.oweCeo()))),
      LineRow(left: const Text('Люди должны сейфу'), right: debtTxt(debt).isEmpty ? const Muted('никто') : Text(debtTxt(debt))),
      LineRow(left: const Text('Подотчёт без отчёта'), right: debtTxt(adv).isEmpty ? const Muted('нет') : Text(debtTxt(adv))),
      LineRow(left: const Text('Просрочки'), right: over.isEmpty ? const Muted('нет') : Text(over.join(', '), style: TextStyle(color: errC(context)))),
      if (d.rc.isNotEmpty)
        LineRow(
          left: Text('Последний пересчёт · ${when(d.rc.last.t)}'),
          right: d.rc.last.diff.isEmpty ? const Muted('совпало') : Text(d.rc.last.diff.entries.map((e) => money(e.value, e.key, sign: true)).join(', '), style: TextStyle(color: errC(context))),
        ),
      TextButton(onPressed: toReports, child: const Text('Все отчёты')),
    ]);
  }
}

void reportSheet(BuildContext context, Report r) {
  sheet(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Отчёт: ${r.per.toLowerCase()}', style: const TextStyle(fontSize: 22)),
      Muted('${day(r.s)} — ${day(r.e)} · прислал Мердан ${when(r.t)}'),
      const SizedBox(height: 8),
      SummaryBars(r.s, r.e),
      if (r.c.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text('Мердан: ${r.c}', style: TextStyle(color: accent(c)))),
      const SizedBox(height: 16),
      if (store.role == 'ceo' && r.st == 'Отправлен')
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () async {
            await store.readReport(r);
            if (c.mounted) Navigator.pop(c);
          },
          child: const Text('Прочитано'),
        )
      else if (r.rt != null)
        Muted('Прочитано ${when(r.rt!)}'),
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
      const Muted('Отчёты, которые прислал Мердан.'),
      const SizedBox(height: 8),
      if (list.isEmpty) const Muted('Пока не присылал'),
      for (final r in list)
        LineRow(
          onTap: () => reportSheet(context, r),
          left: TwoLine('${r.per} · ${day(r.s)} — ${day(r.e)}', 'прислал ${when(r.t)}${r.c.isNotEmpty ? ' · ${r.c}' : ''}'),
          right: statusDot(context, r.st == 'Отправлен' ? 'новый' : 'прочитан', r.st == 'Отправлен' ? warnC(context) : muted(context)),
        ),
      const SizedBox(height: 16),
      const Muted('Архив Excel появится в следующих сборках.', size: 13),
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
      const Muted('Что вы дали в кассу или забрали. Каждое движение подтверждает Мердан.'),
      const SizedBox(height: 12),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: () => openOpForm(context, type: T.ceo, who: store.me),
        child: const Text('Дал / Забрал'),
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
        appBar: AppBar(title: const Text('Новые люди')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final w = store.data.people.where((p) => p.st == 'wait').toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Muted('Их добавили Мердан или Сердар. До утверждения человек не может войти.'),
              const SizedBox(height: 8),
              if (w.isEmpty) const Muted('Никто не ждёт'),
              for (final p in w)
                LineRow(
                  left: TwoLine(p.n, '${p.r} · ${rightsNames[p.rights] ?? p.rights}'),
                  right: Wrap(spacing: 6, children: [
                    TextButton(onPressed: () => store.approvePerson(p, false), child: const Text('Отклонить')),
                    FilledButton(onPressed: () => store.approvePerson(p, true), child: const Text('Утвердить')),
                  ]),
                ),
            ]);
          },
        ),
      );
}

class CeoLimitsScreen extends StatelessWidget {
  const CeoLimitsScreen({super.key});

  Future<void> _edit(BuildContext context, Person p) async {
    final u = TextEditingController(text: p.lim?['USD'] == null ? '' : fmtNum(p.lim!['USD']!).replaceAll('\u00A0', ''));
    final m = TextEditingController(text: p.lim?['TMT'] == null ? '' : fmtNum(p.lim!['TMT']!).replaceAll('\u00A0', ''));
    await sheet(
      context,
      (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Лимит: ${p.n}', style: const TextStyle(fontSize: 22)),
        const FieldLabel('Доллары'),
        TextField(controller: u, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(hintText: 'без лимита')),
        const FieldLabel('Манаты'),
        TextField(controller: m, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(hintText: 'без лимита')),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () async {
            final l = <String, double>{};
            final a = parseNum(u.text), b = parseNum(m.text);
            if (a != null && a > 0) l['USD'] = a;
            if (b != null && b > 0) l['TMT'] = b;
            await store.setLimit(p, l.isEmpty ? null : l);
            if (c.mounted) Navigator.pop(c);
          },
          child: const Text('Сохранить'),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Лимиты')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) => ListView(padding: const EdgeInsets.all(16), children: [
            const Muted('Нажмите на человека, чтобы изменить лимит.'),
            for (final p in store.data.people.where((p) => p.st == 'on'))
              LineRow(
                onTap: () => _edit(c, p),
                left: TwoLine(p.n, p.r),
                right: p.lim == null ? const Muted('без лимита') : Text(p.lim!.entries.map((e) => money(e.value, e.key)).join('\n'), textAlign: TextAlign.end),
              ),
          ]),
        ),
      );
}

// ======================= администратор =======================

class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({super.key});
  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab> {
  Map<String, String> logins = {};

  @override
  void initState() {
    super.initState();
    _loadLogins();
  }

  Future<void> _loadLogins() async {
    try {
      final u = await store.serverUsers();
      if (mounted) setState(() => logins = {for (final x in u) x['person'] as String: x['login'] as String});
    } catch (_) {}
  }

  Future<void> _edit(Person? p) async {
    final name = TextEditingController();
    final pos = TextEditingController(text: p?.r ?? '');
    var rights = p?.rights ?? 'employee', st = p?.st ?? 'wait';
    await sheet(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p?.n ?? 'Новый человек', style: const TextStyle(fontSize: 22)),
          if (p == null) ...[const FieldLabel('Имя'), TextField(controller: name, textCapitalization: TextCapitalization.words)],
          const FieldLabel('Должность'),
          TextField(controller: pos, decoration: const InputDecoration(hintText: 'Например: Куратор местного бизнеса')),
          const FieldLabel('Права'),
          Chips(opts: rightsNames.keys.toList(), value: rights, label: (k) => rightsNames[k]!, onSel: (v) => set(() => rights = v)),
          if (p != null && p.st != 'wait') ...[
            const FieldLabel('Статус'),
            Chips(opts: const ['on', 'off'], value: st, label: (k) => k == 'on' ? 'активен' : 'отключён', onSel: (v) => set(() => st = v)),
          ],
          Padding(padding: const EdgeInsets.only(top: 8), child: Muted(p == null ? 'Новый человек сможет войти после утверждения Азизом.' : 'Отключённый не входит, история и долги остаются.')),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: () async {
              if (p == null) {
                if (name.text.trim().isEmpty) return;
                await store.addPerson(name.text.trim(), pos.text.trim().isEmpty ? 'Сотрудник' : pos.text.trim(), rights: rights);
              } else {
                await store.editPerson(p, pos: pos.text.trim(), rights: rights, st: st);
              }
              if (c.mounted) Navigator.pop(c);
            },
            child: Text(p == null ? 'Добавить и отправить Азизу' : 'Сохранить'),
          ),
          if (p != null) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () {
                Navigator.pop(c);
                _issue(p);
              },
              child: Text(logins[p.id] == null ? 'Выдать вход' : 'Новый код входа (${logins[p.id]})'),
            ),
          ],
        ]),
      ),
    );
  }

  Future<void> _issue(Person p) async {
    final login = TextEditingController(text: logins[p.id] ?? p.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dc) => AlertDialog(
        title: Text('Вход для ${p.n}'),
        content: TextField(controller: login, autocorrect: false, decoration: const InputDecoration(labelText: 'Логин (латиницей)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Text('Выдать')),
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
          title: const Text('Вход выдан'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Логин: ${r['login']}'),
            const SizedBox(height: 6),
            SelectableText('Код: ${r['code']}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w300)),
            const SizedBox(height: 10),
            const Muted('Код показывается один раз. Передайте его человеку лично, не в чат.'),
            if (p.st == 'wait') const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Войти получится после утверждения Азизом.')),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(dc), child: const Text('Готово'))],
        ),
      );
    } catch (e) {
      if (mounted) toast(context, 'Не получилось: $e');
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (c, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
          const H1('Люди и права'),
          const Muted('Должность и права меняешь только ты. Позже — и Азиз.'),
          const SizedBox(height: 8),
          for (final p in store.data.people.where((p) => p.st != 'rejected'))
            LineRow(
              onTap: () => _edit(p),
              left: TwoLine('${p.n}${p.st == 'off' ? ' · отключён' : p.st == 'wait' ? ' · ждёт Азиза' : ''}', '${p.r}${logins[p.id] != null ? ' · вход: ${logins[p.id]}' : ''}'),
              right: statusDot(c, rightsNames[p.rights] ?? p.rights, p.rights == 'employee' ? muted(c) : accent(c)),
            ),
          const SizedBox(height: 14),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: () => _edit(null), child: const Text('Добавить человека')),
          const H2('Что дают права'),
          const LineRow(left: Text('Сотрудник'), right: Muted('свои операции и заявки')),
          const LineRow(left: Text('Казначей'), right: Muted('подтверждает, ведёт учёт')),
          const LineRow(left: Text('CEO'), right: Muted('видит всё, люди, лимиты')),
          const LineRow(left: Text('Администратор'), right: Muted('права, входы, обращения')),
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
      KV('Связь', s.syncing ? 'синхронизация…' : (s.online == false ? 'нет связи' : 'есть')),
      KV('Последняя', s.sync.lastOk == 0 ? 'ещё не было' : when(s.sync.lastOk)),
      KV('Людей', '${d.people.length}'),
      KV('Операций', '${d.ops.length}'),
      KV('Пересчётов', '${d.rc.length}'),
      KV('Обращений', '${d.tickets.length}'),
      KV('Не отправлено', '${s.sync.dirty.length}'),
      const SizedBox(height: 14),
      FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: s.syncing ? null : () => s.syncNow(), child: const Text('Синхронизировать сейчас')),
      const SizedBox(height: 14),
      const Muted('Резервная копия базы — каждую ночь в 03:45. Сброс тестовых данных — командой на сервере.', size: 13),
    ]);
  }
}

/// Нужен для кнопки фото в карточке, когда фото есть только на сервере.
Future<File?> photoFile(Op o) async {
  final p = await store.fetchPhoto(o);
  return p == null ? null : File(p);
}

// ======================= режим проверки =======================

/// Администратор выбирает, чьими глазами посмотреть на приложение.
class ViewAsScreen extends StatelessWidget {
  const ViewAsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Режим проверки')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Muted('Выберите человека: приложение откроется так, как видит его он, со всеми его кнопками. Каждое действие на сервере записывается как ваше.'),
          const SizedBox(height: 8),
          for (final p in store.data.people.where((p) => p.st == 'on' && p.id != store.sync.person))
            LineRow(
              onTap: () async {
                final nav = Navigator.of(context);
                final m = ScaffoldMessenger.of(context);
                final err = await store.viewAs(p.id);
                if (err != null) {
                  m.showSnackBar(SnackBar(content: Text(err)));
                  return;
                }
                nav.popUntil((r) => r.isFirst);
              },
              left: TwoLine(p.n, p.r),
              right: statusDot(context, rightsNames[p.rights] ?? p.rights, accent(context)),
            ),
        ]),
      );
}

/// Полоса сверху в режиме проверки.
class CheckBanner extends StatelessWidget {
  const CheckBanner({super.key});
  @override
  Widget build(BuildContext context) => Material(
        color: warnC(context).withValues(alpha: 0.18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          child: Row(children: [
            Expanded(child: Text('Режим проверки: ${store.myName}', style: TextStyle(color: warnC(context), fontWeight: FontWeight.w500))),
            TextButton(
              onPressed: () async {
                final m = ScaffoldMessenger.of(context);
                final err = await store.viewAs(null);
                if (err != null) m.showSnackBar(SnackBar(content: Text(err)));
              },
              child: const Text('Вернуться'),
            ),
          ]),
        ),
      );
}
