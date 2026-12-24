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
          final t = d.toUsd(b, d.rates());
          final ac = t < -0.5 ? errC(c) : accent(c);
          return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text('≈ ', style: TextStyle(fontSize: 22, color: muted(c))),
                  Text('${t < -0.5 ? '−' : ''}${fmtNum(t.roundToDouble())}', style: TextStyle(fontSize: 46, fontWeight: FontWeight.w300, height: 1.1, color: ac)),
                  Text(' \$', style: TextStyle(fontSize: 20, color: ac)),
                ]),
              ),
            ),
            const RateChip(),
          ]);
        }),
        if (d.noRate(b).isNotEmpty) Muted(txf('Нет курса: {0}', [d.noRate(b).map(cl).join(', ')]), size: 12),
        for (final e in b.entries.where((e) => e.value.abs() > 0.004))
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lineC(context)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Tx('${e.value < 0 ? '−' : ''}${fmtNum(e.value)}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w300, height: 1.2)),
              const SizedBox(width: 8),
              Tx(cl(e.key), style: TextStyle(fontSize: 16, color: muted(context))),
            ]),
          ),
      ],
      if (d.ops.isNotEmpty) ...[
        const H2('Касса'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.3,
          children: [
            _CashTile(Icons.south_west, const Color(0xFF4FBF7F), 'Принял в кассу', () => _acceptSheet(context)),
            _CashTile(Icons.north_east, const Color(0xFFEF6B6B), 'Выдал CEO', () => openOpForm(context, type: T.ceo, ceoDir: 'Забрал')),
            _CashTile(Icons.swap_horiz, accent(context), 'Обмен', () => openOpForm(context, type: T.exch)),
            _CashTile(Icons.payments_outlined, accent(context), 'Зарплата', () => openOpForm(context, type: T.sal)),
          ],
        ),
      ],
    ]);
  }
}

class _CashTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  const _CashTile(this.icon, this.color, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          alignment: Alignment.centerLeft,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        ),
        onPressed: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 4),
          Tx(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        ]),
      );
}

/// «Принял в кассу»: выручка, от CEO или из другой кассы.
Future<void> _acceptSheet(BuildContext context) async {
  final ch = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (s) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Tx('Принял в кассу', style: TextStyle(fontSize: 22)),
        const SizedBox(height: 12),
        for (final e in const [('put', 'Выручка', 'от направления: мойка, кофейня…'), ('ceo', 'От CEO', 'CEO дал в кассу'), ('xfer', 'Из другой кассы', 'передали из другого сейфа')])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56), alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: () => Navigator.pop(s, e.$1),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Tx(e.$2, style: const TextStyle(fontSize: 16)), Muted(e.$3, size: 12)]),
            ),
          ),
      ]),
    ),
  );
  if (ch == null || !context.mounted) return;
  if (ch == 'put') await openOpForm(context, type: T.put, who: store.me);
  if (ch == 'ceo') await openOpForm(context, type: T.ceo, ceoDir: 'Дал');
  if (ch == 'xfer') await openOpForm(context, type: T.xfer);
}

/// Курс доллара на главной менеджера: «1 $ = 19,50», по нажатию — окно курса дня.
class RateChip extends StatelessWidget {
  const RateChip({super.key});
  @override
  Widget build(BuildContext context) {
    final r = store.data.rates()['TMT'];
    final today = r != null && r.t > 0 && DateUtils.isSameDay(DateTime.fromMillisecondsSinceEpoch(r.t), DateTime.now());
    final g = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF5CC98B) : const Color(0xFF1F9A5B);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        side: BorderSide(color: today ? lineC(context) : warnC(context)),
      ),
      onPressed: () => showRateSheet(context),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('1 ', style: TextStyle(color: muted(context))),
        Text('\$', style: TextStyle(color: g, fontWeight: FontWeight.w500)),
        Text(' = ', style: TextStyle(color: muted(context))),
        Text(r == null ? '—' : numTxt(r.v), style: TextStyle(color: g, fontWeight: FontWeight.w500)),
        const SizedBox(width: 4),
        Icon(Icons.edit_outlined, size: 14, color: muted(context)),
      ]),
    );
  }
}

/// Окно курса дня: поле, вчерашний курс и кто его вписал.
Future<void> showRateSheet(BuildContext context) async {
  final man = ((store.data.cfg['rates'] as Map?) ?? {})['TMT'];
  final cur = store.data.rates()['TMT'];
  final ctl = TextEditingController(text: cur == null ? '' : numTxt(cur.v));
  final g = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF5CC98B) : const Color(0xFF1F9A5B);
  String? prev;
  if (man is Map) {
    final today = DateUtils.isSameDay(DateTime.fromMillisecondsSinceEpoch((man['t'] as num?)?.toInt() ?? 0), DateTime.now());
    final v = today ? man['pv'] : man['v'], t = today ? man['pt'] : man['t'], by = today ? man['pb'] : man['by'];
    if (v is num) prev = txf('Прошлый курс {0} · {1}{2}', [numTxt(v.toDouble()), t is num ? when(t.toInt()) : '', by is String ? ' · $by' : '']);
  }
  await sheet(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Tx('Курс доллара на сегодня', style: TextStyle(fontSize: 22)),
      Muted(day(now()), size: 13),
      const SizedBox(height: 14),
      Row(children: [
        Text('1 ', style: const TextStyle(fontSize: 18)),
        Text('\$', style: TextStyle(fontSize: 18, color: g)),
        const Text(' = ', style: TextStyle(fontSize: 18)),
        Expanded(child: TextField(controller: ctl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: TextStyle(fontSize: 26, color: g))),
        const SizedBox(width: 8),
        Tx(cl('TMT'), style: const TextStyle(fontSize: 18)),
      ]),
      if (prev != null) Padding(padding: const EdgeInsets.only(top: 8), child: Muted(prev, size: 13)),
      if (cur?.src == 'exch') Padding(padding: const EdgeInsets.only(top: 4), child: Muted(txf('Сейчас действует курс обмена {0}', [day(cur!.t)]), size: 13)),
      const SizedBox(height: 16),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: () async {
          final v = parseNum(ctl.text);
          if (v == null || v <= 0) return;
          await store.setManualRate('TMT', v);
          if (c.mounted) Navigator.pop(c);
          if (context.mounted) toast(context, 'Курс сохранён · общая сумма пересчитана');
        },
        child: const Tx('Сохранить'),
      ),
    ]),
  );
}

/// Сводка для менеджера (вкладка «Заявки»): каждая строка открывает подробности.
List<Widget> summaryRows(BuildContext context, {VoidCallback? onWaiting}) {
  final d = store.data;
  final over = d.people.where((p) => d.pstat(p.id).over).toList();
  final adv = d.people.where((p) => nz(d.pstat(p.id).v)).toList();
  final w = d.oweCeo();
  final waiting = d.ops.where((o) => o.st == 'pend' || o.st == 'query' || o.st == 'draft').length;
  return [
    const H2('Сводка'),
    LineRow(onTap: onWaiting, left: const Tx('Ждут подтверждения'), right: Tx('$waiting')),
    for (final p in over)
      LineRow(
        onTap: () => showPersonSheet(context, p),
        left: Tx(txf('{0}: просрочен возврат', [p.n])),
        right: Tx(debtTxt(d.pstat(p.id).d), style: TextStyle(color: warnC(context))),
      ),
    for (final p in adv)
      LineRow(onTap: () => showPersonSheet(context, p), left: Tx(txf('{0}: подотчёт без отчёта', [p.n])), right: Tx(debtTxt(d.pstat(p.id).v))),
    for (final o in d.leftoverOpen())
      LineRow(
        onTap: () => showOpSheet(context, o),
        left: Tx(txf('{0}: остаток расхода не вернули', [d.nm(o.who)])),
        right: Tx('${fmtNum(d.leftover(o) - d.returned(o))} ${cl(o.amt.first.c)}'),
      ),
    for (final p in d.salNoOklad()) LineRow(onTap: () => showPersonSheet(context, p), left: Tx(txf('{0}: взял ЗП, оклад не задан', [p.n])), right: const Muted('CEO → Лимиты', size: 13)),
    if (d.rc.isNotEmpty)
      LineRow(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecountScreen())),
        left: Tx(txf('Последний пересчёт · {0}', [when(d.rc.last.t)])),
        right: d.rc.last.diff.isEmpty ? const Tx('совпало') : Tx(d.rc.last.diff.entries.map((e) => money(e.value, e.key, sign: true)).join(', '), style: TextStyle(color: errC(context))),
      ),
    LineRow(left: const Tx('Компания должна CEO'), right: debtTxt(w).isEmpty ? const Tx('ничего') : Tx(debtTxt(w))),
  ];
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
      if (store.data.ops.isNotEmpty) ...summaryRows(context, onWaiting: () => setState(() => tab = 'Все')),
      const H2('Заявки'),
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
            left: TwoLine('${p.n}${p.st == 'off' ? tx(tx(' · отключён')) : ''}', p.r),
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
