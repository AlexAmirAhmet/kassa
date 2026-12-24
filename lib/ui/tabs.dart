import '../i18n.dart';
import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../update.dart';
import 'common.dart';
import 'more.dart';
import 'op_form.dart';
import 'roles.dart';

/// Найденное обновление (проверка при запуске).
final updateAvail = ValueNotifier<UpdateInfo?>(null);

// ---------------- Главная ----------------
class HomeTab extends StatelessWidget {
  final void Function(int) goTab;
  const HomeTab({super.key, required this.goTab});

  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final b = d.balance();
    final over = d.people.where((p) => d.pstat(p.id).over).toList();
    final adv = d.people.where((p) => nz(d.pstat(p.id).v)).toList();
    final w = d.oweCeo();
    final last = d.sorted().take(5).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      ValueListenableBuilder<UpdateInfo?>(
        valueListenable: updateAvail,
        builder: (c, u, _) => u == null
            ? const SizedBox.shrink()
            : Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  title: Tx(txf('Доступна версия {0}', [u.name])),
                  subtitle: u.notes.isEmpty ? null : Tx(u.notes),
                  trailing: const Icon(Icons.system_update_alt),
                  onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const UpdateScreen())),
                ),
              ),
      ),
      // Кнопка остаётся, пока начальный остаток не введён — даже если операции уже есть.
      if (!d.ops.any((o) => o.type == T.open && o.active)) ...[
        const H1('Начнём'),
        Muted(
            d.ops.isEmpty
                ? 'Пересчитайте наличные в сейфе и введите, сколько сейчас лежит по каждой валюте. С этого начнётся учёт.'
                : txf('Начальный остаток ещё не введён, а операций уже {0}. Пересчитайте сейф сейчас и введите, сколько лежит — уже записанное учтётся само.', [d.act.length]),
            size: 15),
        const SizedBox(height: 14),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecountScreen(start: true))),
          child: const Tx('Ввести остаток в сейфе'),
        ),
      ] else ...[
        const Muted('В сейфе сейчас'),
        Builder(builder: (c) {
          final r = d.rates(), nr = d.noRate(b);
          final rt = [
            for (final k in b.keys)
              if (k != 'USD' && r[k] != null && (b[k] ?? 0).abs() > 0.004) '1 \$ = ${numTxt(r[k]!.v)} ${cl(k)} (${r[k]!.src == 'exch' ? txf('обмен {0}', [day(r[k]!.t)]) : tx('вручную')})',
          ].join(' · ');
          return Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Builder(builder: (_) {
                final t = d.toUsd(b, r);
                return Tx(txf('Всего ≈ {0}{1} \$', [t < -0.5 ? '−' : '', fmtNum(t.roundToDouble())]), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: t < -0.5 ? errC(context) : null));
              }),
              if (rt.isNotEmpty) Muted(rt, size: 12),
              if (nr.isNotEmpty) Muted(txf('Нет курса: {0} — задайте в Ещё → Курсы валют', [nr.map(cl).join(', ')]), size: 12),
            ]),
          );
        }),
        for (final e in b.entries.where((e) => e.value.abs() > 0.004))
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lineC(context)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Tx('${e.value < 0 ? '−' : ''}${fmtNum(e.value)}', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w300, height: 1.2)),
              const SizedBox(width: 10),
              Tx(cl(e.key), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w300, color: muted(context))),
              if (!d.rates().containsKey(e.key)) ...[const SizedBox(width: 8), Muted('· курс не задан', size: 13)],
            ]),
          ),
      ],
      const H2('Быстро записать'),
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.25,
        children: [
          for (final e in T.names.entries)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.all(4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: d.ops.isEmpty ? null : () => openOpForm(context, type: e.key),
              child: Tx(e.value, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.2)),
            ),
        ],
      ),
      if (d.ops.isNotEmpty) ...[
        const H2('Внимание'),
        for (final p in over)
          LineRow(
            onTap: () => showPersonSheet(context, p),
            left: Tx(txf('{0}: просрочен возврат', [p.n])),
            right: Tx(debtTxt(d.pstat(p.id).d), style: TextStyle(color: errC(context))),
          ),
        for (final p in adv)
          LineRow(
            onTap: () => showPersonSheet(context, p),
            left: Tx(txf('{0}: подотчёт без отчёта', [p.n])),
            right: Tx(debtTxt(d.pstat(p.id).v), style: TextStyle(color: warnC(context))),
          ),
        for (final o in d.leftoverOpen())
          LineRow(
            onTap: () => showOpSheet(context, o),
            left: Tx(txf('{0}: остаток расхода не вернули', [d.nm(o.who)])),
            right: Tx('${fmtNum(d.leftover(o) - d.returned(o))} ${cl(o.amt.first.c)}', style: TextStyle(color: warnC(context))),
          ),
        for (final p in d.salNoOklad())
          LineRow(
            onTap: () => showPersonSheet(context, p),
            left: Tx(txf('{0}: взял ЗП, оклад не задан', [p.n])),
            right: Muted('CEO → Лимиты', size: 13),
          ),
        if (d.rc.isNotEmpty)
          LineRow(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecountScreen())),
            left: Tx(txf('Последний пересчёт · {0}', [when(d.rc.last.t)])),
            right: d.rc.last.diff.isEmpty
                ? Muted('совпало')
                : Tx(d.rc.last.diff.entries.map((e) => money(e.value, e.key, sign: true)).join(', '), style: TextStyle(color: errC(context))),
          ),
        LineRow(left: const Tx('Компания должна CEO'), right: debtTxt(w).isEmpty ? const Muted('ничего') : Tx(debtTxt(w))),
        const H2('Последние операции'),
        for (final o in last) OpTile(o),
        TextButton(onPressed: () => goTab(3), child: const Tx('Весь журнал')),
      ],
    ]);
  }
}

// ---------------- Заявки ----------------
class RequestsTab extends StatefulWidget {
  const RequestsTab({super.key});
  @override
  State<RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<RequestsTab> {
  String tab = 'Все';
  @override
  Widget build(BuildContext context) {
    final d = store.data;
    var list = d.sorted().where((o) => o.st == 'pend' || o.st == 'query' || o.st == 'draft').toList();
    final fixes = [...d.fixRequests(), ...d.fixWaiting()]..sort((a, b) => b.t.compareTo(a.t));
    if (tab == 'Все') list = [...fixes, ...list];
    if (tab == 'Исправления') list = fixes;
    if (tab == 'Сотрудники') list = list.where((o) => o.type != T.ceo && o.st == 'pend').toList();
    if (tab == 'Не оформлено') list = list.where((o) => o.st == 'draft').toList();
    if (tab == 'CEO') list = list.where((o) => o.type == T.ceo).toList();
    if (tab == 'На уточнении') list = list.where((o) => o.st == 'query').toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Заявки'),
      Chips(opts: const ['Все', 'Не оформлено', 'Сотрудники', 'CEO', 'На уточнении', 'Исправления'], value: tab, onSel: (v) => setState(() => tab = v)),
      const SizedBox(height: 12),
      if (!store.loggedIn) const Muted('Заявки от сотрудников приходят через сервер. Войдите: Ещё → Сервер.', size: 15),
      if (store.loggedIn && list.isEmpty) const Padding(padding: EdgeInsets.only(top: 24), child: Center(child: Muted('Всё подтверждено. Новых заявок нет.'))),
      for (final o in list) ReqCard(o),
    ]);
  }
}

// ---------------- Люди ----------------
class PeopleTab extends StatelessWidget {
  const PeopleTab({super.key});
  @override
  Widget build(BuildContext context) {
    final d = store.data;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Люди'),
      const Muted('Кто сколько должен сейфу'),
      const SizedBox(height: 8),
      for (final p in d.ranked(d.people.where((p) => p.st != 'rejected')))
        Builder(builder: (c) {
          final s = d.pstat(p.id);
          return LineRow(
            onTap: () => showPersonSheet(c, p),
            left: TwoLine('${p.n}${p.st == 'off' ? tx(' · отключён') : ''}', p.r),
            right: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (s.over) statusDot(c, 'просрочено', errC(c)),
              if (nz(s.d)) Tx(txf('долг {0}', [debtTxt(s.d)])),
              if (nz(s.v)) Tx(txf('подотчёт {0}', [debtTxt(s.v)])),
              if (!nz(s.d) && !nz(s.v)) const Muted('нет долга'),
            ]),
          );
        }),
    ]);
  }
}

void showPersonSheet(BuildContext context, Person p) {
  sheet(context, (c) {
    final d = store.data;
    final s = d.pstat(p.id);
    final list = d.sorted().where((o) => o.who == p.id).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tx(p.n, style: const TextStyle(fontSize: 22)),
      Muted([p.r, if (p.limUsd != null) txf('лимит {0}', [money(p.limUsd!, 'USD')])].where((x) => x.isNotEmpty).join(' · ')),
      const SizedBox(height: 12),
      KV('Личный долг', debtTxt(s.d).isEmpty ? 'нет' : debtTxt(s.d)),
      KV('Подотчёт', debtTxt(s.v).isEmpty ? 'нет' : debtTxt(s.v)),
      if (s.over) Padding(padding: const EdgeInsets.only(top: 6), child: Tx('Просрочен возврат личного долга', style: TextStyle(color: errC(c)))),
      if (p.st == 'on' && store.isTreasurer && !store.selfSpace) ...[
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(onPressed: () { Navigator.pop(c); openOpForm(context, type: T.ret, who: p.id); }, child: const Tx('Записать возврат')),
          OutlinedButton(onPressed: () { Navigator.pop(c); openOpForm(context, type: T.take, who: p.id); }, child: const Tx('Выдать')),
          OutlinedButton(onPressed: () { Navigator.pop(c); openOpForm(context, type: T.rep, who: p.id); }, child: const Tx('Отчёт по чеку')),
        ]),
      ],
      const H2('Операции'),
      if (list.isEmpty) const Muted('Операций пока нет'),
      for (final o in list) OpTile(o),
    ]);
  });
}

// ---------------- Журнал ----------------
class JournalTab extends StatefulWidget {
  const JournalTab({super.key});
  @override
  State<JournalTab> createState() => _JournalTabState();
}

class _JournalTabState extends State<JournalTab> {
  String q = '';
  String ty = 'Все';
  static final _f = <String, bool Function(Op)>{
    'Все': (o) => true,
    'Выдачи': (o) => o.type == T.take || o.type == T.sal,
    'Поступления': (o) => [T.put, T.xfer, T.ret, T.rep, T.open].contains(o.type),
    'Обмен': (o) => o.type == T.exch,
    'CEO': (o) => o.type == T.ceo || o.pay == 'ceo',
    'Отменённые': (o) => !o.active,
  };

  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final ql = q.toLowerCase();
    final list = d.sorted().where(_f[ty]!).where((o) => ql.isEmpty || '${d.title(o)} ${o.note} ${d.whoName(o)}'.toLowerCase().contains(ql)).toList();
    final rows = <Widget>[];
    String? last;
    for (final o in list) {
      final l = dayLabel(o.t);
      if (l != last) {
        rows.add(H2(l));
        last = l;
      }
      rows.add(OpTile(o));
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Журнал'),
      TextField(
        onChanged: (v) => setState(() => q = v),
        decoration: InputDecoration(hintText: tx('Поиск: имя, цель, комментарий'), prefixIcon: Icon(Icons.search)),
      ),
      Chips(opts: _f.keys.toList(), value: ty, onSel: (v) => setState(() => ty = v)),
      if (rows.isEmpty) const Padding(padding: EdgeInsets.only(top: 28), child: Center(child: Muted('Ничего не найдено'))),
      ...rows,
      const SizedBox(height: 16),
      const Muted('Записи не удаляются. Отменённые остаются в журнале и не влияют на остаток.', size: 13),
    ]);
  }
}
