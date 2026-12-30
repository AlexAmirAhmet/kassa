import '../i18n.dart';
import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../update.dart';
import 'cash.dart';
import 'common.dart';
import 'col_loans.dart';
import 'frame.dart';
import 'loan.dart';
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
      ...lentAskCards(context),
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
                  onTap: () => Navigator.push(c, VRoute(builder: (_) => const UpdateScreen())),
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
          onPressed: () => Navigator.push(context, VRoute(builder: (_) => const RecountScreen(start: true))),
          child: const Tx('Ввести остаток в сейфе'),
        ),
      ] else ...[
        // Главная менеджера (утверждённое демо 27.12): суммы плитками, под ними поле «всего | курс дня».
        const Muted('В сейфе сейчас'),
        const SizedBox(height: 8),
        SumTiles(b),
        const SizedBox(height: 10),
        RateField(b),
        if (d.noRate(b).isNotEmpty) Muted(txf('Нет курса: {0}', [d.noRate(b).map(cl).join(', ')]), size: 12),
      ],
      if (d.ops.isNotEmpty) ...[
        const H2('Касса'),
        TileGrid(
          minHeight: 118,
          children: [
            _CashTile(Icons.south_west, const Color(0xFF4FBF7F), 'В кассу', 'выручка, от CEO, возврат долга', () => openCashDir(context, 'in')),
            _CashTile(Icons.north_east, const Color(0xFFEF6B6B), 'Из кассы', 'расходы, зарплата, на обмен', () => openCashDir(context, 'out')),
            _CashTile(Icons.swap_horiz, accent(context), 'Обмен', 'у доллариста по курсу', () => openOpForm(context, type: T.exch)),
            _CashTile(Icons.account_balance_outlined, accent(context), 'Займ в кассу', 'взяли в долг для сейфа', () => openLoans(context)),
          ],
        ),
      ],
    ]);
  }
}

class _CashTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label, hint;
  final VoidCallback onTap;
  const _CashTile(this.icon, this.color, this.label, this.hint, this.onTap);
  @override
  Widget build(BuildContext context) => tileBox(
        context,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(border: Border.all(color: edgeC(context), width: edgeW(context)), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 21, color: color),
          ),
          const SizedBox(height: 14),
          Tx(label, style: TextStyle(fontSize: 17, fontWeight: kMid)),
          const SizedBox(height: 2),
          Tx(hint, style: TextStyle(fontSize: 12.5, height: 1.25, color: muted(context))),
        ]),
      );
}

/// Плитка главной: лёгкий фон, тонкая рамка, отклик на нажатие.
Widget tileBox(BuildContext context, {required Widget child, VoidCallback? onTap, EdgeInsets padding = const EdgeInsets.all(14)}) {
  final cs = Theme.of(context).colorScheme;
  final r = BorderRadius.circular(18);
  return Material(
    color: cs.surfaceContainer,
    shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: edgeC(context), width: edgeW(context))),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
  );
}

/// Суммы в сейфе: доллары и манаты — две плитки на ширину экрана, другие валюты ниже.
class SumTiles extends StatelessWidget {
  final Map<String, double> b;
  const SumTiles(this.b, {super.key});

  Widget _tile(BuildContext c, String cur) {
    final v = b[cur] ?? 0;
    final col = v < -0.004 ? errC(c) : (cur == 'USD' ? factGreen(c) : (cur == 'TMT' ? accent(c) : Theme.of(c).colorScheme.onSurface));
    const names = {'USD': 'доллары', 'TMT': 'манаты', 'RUB': 'рубли', 'EUR': 'евро'};
    return tileBox(
      c,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tx(names[cur] ?? cur, style: TextStyle(fontSize: 12.5, color: muted(c))),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('${v < 0 ? '−' : ''}${fmtNum(v.abs())}', style: TextStyle(fontSize: 40, fontWeight: kThin, height: 1.05, color: col)),
            const SizedBox(width: 6),
            Tx(cl(cur), style: TextStyle(fontSize: 17, color: col)),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final other = factOrder(b).map((e) => e.key).where((k) => k != 'USD' && k != 'TMT').toList();
    final rows = <List<String>>[['USD', 'TMT']];
    for (var i = 0; i < other.length; i += 2) {
      rows.add(other.sublist(i, i + 2 > other.length ? other.length : i + 2));
    }
    return Column(children: [
      for (final r in rows)
        Padding(
          padding: EdgeInsets.only(top: r == rows.first ? 0 : 10),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _tile(context, r[0])),
              const SizedBox(width: 10),
              Expanded(child: r.length > 1 ? _tile(context, r[1]) : const SizedBox()),
            ]),
          ),
        ),
    ]);
  }
}

/// Поле из двух частей: слева «всего ≈ … $», справа «курс дня 1 $ = 18 ✎». Нажатие — правка курса.
class RateField extends StatelessWidget {
  final Map<String, double> b;
  const RateField(this.b, {super.key});
  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final t = d.estUsd(b);
    final a = d.acctRate();
    final r = d.rates()['TMT'];
    final fresh = r != null && r.t > 0 && DateTime.now().millisecondsSinceEpoch - r.t < 4 * 3600 * 1000;
    return tileBox(
      context,
      padding: EdgeInsets.zero,
      onTap: () => showRateSheet(context),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Tx(a != null ? txf('всего по учётному курсу {0}', [numTxt(a.v)]) : 'всего по курсу дня', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: muted(context))),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('≈ ${t < -0.5 ? '−' : ''}${fmtNum(t.abs().roundToDouble())} \$', style: TextStyle(fontSize: 26, fontWeight: kThin, color: estOrange(context))),
                ),
              ]),
            ),
          ),
          VerticalDivider(width: 1, thickness: edgeW(context), color: edgeC(context)),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.center, children: [
              Tx(fresh ? 'курс дня' : 'курс дня · обновите', style: TextStyle(fontSize: 12.5, color: fresh ? muted(context) : warnC(context))),
              const SizedBox(height: 4),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('1 \$', style: TextStyle(fontSize: 18, color: factGreen(context))),
                Text(' = ', style: TextStyle(fontSize: 18, color: muted(context))),
                Text(r == null ? '—' : numTxt(r.v), style: TextStyle(fontSize: 18, color: accent(context))),
                const SizedBox(width: 6),
                Icon(Icons.edit_outlined, size: 16, color: muted(context)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Валюты по факту: сначала $, потом ман, потом остальные.
List<MapEntry<String, double>> factOrder(Map<String, double> b) {
  int w(String c) => c == 'USD' ? 0 : (c == 'TMT' ? 1 : 2);
  return b.entries.where((e) => e.value.abs() > 0.004).toList()..sort((x, y) => w(x.key).compareTo(w(y.key)));
}

/// Расчётная сумма (оранжевая): оценка по учётному курсу CEO, не факт.
class EstLine extends StatelessWidget {
  final Map<String, double> b;
  const EstLine(this.b, {super.key});
  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final t = d.estUsd(b);
    final a = d.acctRate();
    return Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, runSpacing: 2, children: [
      Text('≈ ${t < -0.5 ? '−' : ''}${fmtNum(t.abs().roundToDouble())} \$', style: TextStyle(fontSize: 20, color: estOrange(context))),
      Muted(a != null ? txf('учётный курс {0} · с {1}', [numTxt(a.v), day(a.t)]) : 'по курсу дня · учётный курс не задан', size: 13),
    ]);
  }
}

/// Курс дня на главной менеджера: «1 $ = 18,3». Жёлтая рамка — курсу больше 4 часов.
class RateChip extends StatelessWidget {
  // без const: значок перерисовывается вместе с главной и сразу показывает новый курс
  // ignore: prefer_const_constructors_in_immutables
  RateChip({super.key});
  @override
  Widget build(BuildContext context) {
    final r = store.data.rates()['TMT'];
    final fresh = r != null && r.t > 0 && DateTime.now().millisecondsSinceEpoch - r.t < 4 * 3600 * 1000;
    final g = factGreen(context);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        side: BorderSide(color: fresh ? lineC(context) : warnC(context)),
      ),
      onPressed: () => showRateSheet(context),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('1 ', style: TextStyle(color: muted(context))),
        Text('\$', style: TextStyle(color: g, fontWeight: kMid)),
        Text(' = ', style: TextStyle(color: muted(context))),
        Text(r == null ? '—' : numTxt(r.v), style: TextStyle(color: g, fontWeight: kMid)),
        const SizedBox(width: 4),
        Icon(Icons.edit_outlined, size: 14, color: muted(context)),
      ]),
    );
  }
}

/// Учётный курс — задаёт CEO. По нему считается расчётная сумма; курс дня её не трогает.
class AcctRateScreen extends StatefulWidget {
  const AcctRateScreen({super.key});
  @override
  State<AcctRateScreen> createState() => _AcctRateScreenState();
}

class _AcctRateScreenState extends State<AcctRateScreen> {
  late final TextEditingController ctl = TextEditingController(text: store.data.acctRate() == null ? '' : numTxt(store.data.acctRate()!.v));
  String err = '';

  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final a = d.acctRate();
    final day0 = d.rates()['TMT'];
    final b = d.balance();
    final v = parseNum(ctl.text);
    final g = factGreen(context);
    return Scaffold(
      appBar: AppBar(title: const Tx('Учётный курс')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        const Muted('По нему считается расчётная сумма в \$ (оранжевая). Курс дня, который вписывает менеджер, на неё не влияет — сумма меняется только от движения денег или когда вы меняете учётный курс.', size: 14),
        const SizedBox(height: 16),
        Row(children: [
          const Text('1 ', style: TextStyle(fontSize: 18)),
          Text('\$', style: TextStyle(fontSize: 18, color: g)),
          const Text(' = ', style: TextStyle(fontSize: 18)),
          Expanded(
            child: TextField(
              controller: ctl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()],
              style: TextStyle(fontSize: 26, color: g),
              onChanged: (_) => setState(() => err = ''),
            ),
          ),
          const SizedBox(width: 8),
          Tx(cl('TMT'), style: const TextStyle(fontSize: 18)),
        ]),
        if (a != null) Padding(padding: const EdgeInsets.only(top: 8), child: Muted(txf('Сейчас: {0} · с {1}', [numTxt(a.v), day(a.t)]), size: 13)),
        if (day0 != null) Padding(padding: const EdgeInsets.only(top: 2), child: Muted(txf('Курс дня: {0} · {1}', [numTxt(day0.v), day0.t > 0 ? when(day0.t) : '']), size: 13)),
        if (v != null && v > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(txf('Расчётная сумма станет ≈ {0}', ['${fmtNum(d.toUsd(b, {...d.rates(), 'TMT': Rate(v, 0, 'acct')}).roundToDouble())} \$']), style: TextStyle(color: estOrange(context))),
          ),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Tx(err, style: TextStyle(color: errC(context)))),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () async {
            final x = parseNum(ctl.text);
            if (x == null || x <= 0) {
              setState(() => err = tx('Введите курс'));
              return;
            }
            await store.setAcctRate(x);
            if (context.mounted) {
              toast(context, 'Учётный курс сохранён');
              Navigator.pop(context);
            }
          },
          child: const Tx('Сохранить'),
        ),
        if (a != null)
          TextButton(
            onPressed: () async {
              await store.setAcctRate(null);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Tx('Убрать учётный курс (считать по курсу дня)'),
          ),
      ]),
    );
  }
}

/// История курса за сегодня: время, курс, кто вписал или какой обмен.
List<Widget> rateHistoryRows(BuildContext context, {bool todayOnly = true}) {
  final now = DateTime.now();
  final log = store.data.rateLog().where((x) => !todayOnly || DateUtils.isSameDay(DateTime.fromMillisecondsSinceEpoch(x.$1), now)).toList().reversed.toList();
  if (log.isEmpty) return [const Muted('Сегодня курс ещё не меняли', size: 13)];
  return [
    for (final x in log.take(30))
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          SizedBox(width: 92, child: Muted(todayOnly ? hhmm(x.$1) : '${day(x.$1)} ${hhmm(x.$1)}', size: 13)),
          SizedBox(width: 64, child: Text(numTxt(x.$2), style: TextStyle(color: factGreen(context), fontWeight: kMid))),
          Expanded(child: Muted(x.$3, size: 13)),
        ]),
      ),
  ];
}

String hhmm(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return '${two(d.hour)}:${two(d.minute)}';
}

/// Окно курса дня: поле, предупреждение при скачке больше 5 %, история за сегодня.
Future<void> showRateSheet(BuildContext context) async {
  final cur = store.data.rates()['TMT'];
  final ctl = TextEditingController(text: cur == null ? '' : numTxt(cur.v));
  final g = factGreen(context);
  double? asked; // курс, по которому уже переспросили
  String warn = '';
  await sheet(
    context,
    (c) => StatefulBuilder(
      builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Tx('Курс дня', style: TextStyle(fontSize: 22)),
        Muted(store.data.acctRate() != null ? 'Для обменов и подсказок. Расчётную сумму не меняет — она по учётному курсу CEO' : 'Для обменов и подсказок. Пока CEO не задал учётный курс, по нему считается и расчётная сумма', size: 13),
        const SizedBox(height: 14),
        Row(children: [
          const Text('1 ', style: TextStyle(fontSize: 18)),
          Text('\$', style: TextStyle(fontSize: 18, color: g)),
          const Text(' = ', style: TextStyle(fontSize: 18)),
          Expanded(
            child: TextField(
              controller: ctl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()],
              style: TextStyle(fontSize: 26, color: g),
              onChanged: (_) => set(() {
                asked = null;
                warn = '';
              }),
            ),
          ),
          const SizedBox(width: 8),
          Tx(cl('TMT'), style: const TextStyle(fontSize: 18)),
        ]),
        if (warn.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Tx(warn, style: TextStyle(color: warnC(c), fontSize: 13))),
        const SizedBox(height: 14),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () async {
            final v = parseNum(ctl.text);
            if (v == null || v <= 0) return;
            if (cur != null && cur.v > 0) {
              final p = (v - cur.v).abs() / cur.v * 100;
              if (p > 5 && asked != v) {
                set(() {
                  asked = v;
                  warn = txf('Отличается от прошлого курса ({0}) на {1} %. Если верно — нажмите ещё раз', [numTxt(cur.v), p.round()]);
                });
                return;
              }
            }
            await store.setManualRate('TMT', v);
            if (c.mounted) Navigator.pop(c);
            if (context.mounted) toast(context, 'Курс сохранён');
          },
          child: Tx(asked != null ? 'Да, курс верный' : 'Сохранить'),
        ),
        const SizedBox(height: 16),
        const H2('Сегодня'),
        ...rateHistoryRows(c),
      ]),
    ),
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
    if (colOwedTxt(d) != null)
      LineRow(
        onTap: () => openColLoans(context),
        left: const Tx('Должны коллегам'),
        right: Row(mainAxisSize: MainAxisSize.min, children: [Tx(colOwedTxt(d)!), Icon(Icons.chevron_right, size: 18, color: muted(context))]),
      ),
    LineRow(
      onTap: () => openLoans(context),
      left: const Tx('Займы: компания должна'),
      right: Row(mainAxisSize: MainAxisSize.min, children: [
        Tx(loansOwedTxt(d), style: TextStyle(color: d.loansOpen().any(d.loanOverdue) ? warnC(context) : null)),
        Icon(Icons.chevron_right, size: 18, color: muted(context)),
      ]),
    ),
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
    for (final o in d.openExch())
      LineRow(
        onTap: () => showOpSheet(context, o),
        left: Tx(txf('{0}: на обмене', [d.nm(o.owner)])),
        right: Tx('${fmtNum(o.amt.first.a.abs())} ${cl(o.amt.first.c)}'),
      ),
    for (final p in d.salNoOklad()) LineRow(onTap: () => showPersonSheet(context, p), left: Tx(txf('{0}: взял ЗП, оклад не задан', [p.n])), right: const Muted('CEO → Лимиты', size: 13)),
    if (d.rc.isNotEmpty)
      LineRow(
        onTap: () => Navigator.push(context, VRoute(builder: (_) => const RecountScreen())),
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
            left: TwoLine('${p.n}${p.st == 'off' ? tx(tx(tx(' · отключён'))) : ''}', p.r),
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

// ---------------- Люди | Журнал (менеджер, утверждённое демо 25.12) ----------------
/// Одна вкладка: сверху переключатель «Люди | Журнал», по умолчанию журнал.
class PeopleJournalTab extends StatefulWidget {
  const PeopleJournalTab({super.key});
  @override
  State<PeopleJournalTab> createState() => _PeopleJournalTabState();
}

class _PeopleJournalTabState extends State<PeopleJournalTab> {
  String tab = 'J', ty = 'Все', q = '';
  String? person, open;
  final _q = TextEditingController();

  static final _f = <String, bool Function(Op)>{
    'Все': (o) => o.active,
    'Из кассы': (o) => o.active && (o.type == T.take || o.type == T.sal || o.type == T.lret || (o.type == T.ceo && o.dir == 'out')),
    'В кассу': (o) => o.active && ([T.put, T.xfer, T.ret, T.rep, T.open, T.loan].contains(o.type) || (o.type == T.ceo && o.dir == 'in')),
    'Обмен': (o) => o.active && o.type == T.exch,
    'CEO': (o) => o.active && (o.type == T.ceo || o.pay == 'ceo'),
  };
  bool hist = false; // «История изменений» открыта

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  /// Цель для раскрытой строки: «Расход компании», «Выручка · Мойка», «Обмен · 1 $ = 18,3 ман».
  String _purpose(Op o) {
    final d = store.data;
    switch (o.type) {
      case T.take:
        return '${tx('Из кассы')} · ${tx(purTitle(o.pur))}';
      case T.put:
        return [tx('В кассу'), tx(srcTitle(o.src)), if (o.dirn != null) tx(o.dirn!)].join(' · ');
      case T.exch:
        return o.amt.length == 2 ? '${tx('Обмен')} · ${rateTxt(o.amt[0], o.amt[1])}' : tx('Обмен');
      case T.ceo:
        return [tx(o.dir == 'in' ? 'В кассу' : 'Из кассы'), 'CEO', if (o.kind != null) tx(o.kind!)].join(' · ');
      case T.loan:
      case T.lret:
        return d.title(o);
    }
    return tx(T.names[o.type] ?? o.type);
  }

  Widget _row(Op o, {bool name = true}) {
    final d = store.data;
    final x = !o.active;
    final strike = TextStyle(decoration: x ? TextDecoration.lineThrough : null, fontSize: 15);
    final amt = o.amt.isNotEmpty ? o.amt.map((a) => money(a.a, a.c, sign: true)).join(' · ') : (o.spent != null ? txf('чек {0}', [money(o.spent!.a, o.spent!.c)]) : '');
    final isOpen = open == o.id;
    final st = store.data.voided(o) ? tx('исправлено') : tx(statusNames[o.st] ?? o.st);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        onTap: () => setState(() => open = isOpen ? null : o.id),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lineC(context)))),
          child: Row(children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  if (name) TextSpan(text: '${d.whoName(o)} · '),
                  TextSpan(text: hm(o.t), style: TextStyle(color: muted(context))),
                ]),
                style: strike,
              ),
            ),
            if (linksOf(o).isNotEmpty) LinkIcon(o),
            Text(amt, style: strike),
          ]),
        ),
      ),
      if (isOpen)
        InkWell(
          onTap: () => showOpSheet(context, o),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 6, 0, 10),
            child: Row(children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: [_purpose(o), if (o.note.isNotEmpty) o.note].join(' · ')),
                  const TextSpan(text: ' · '),
                  TextSpan(text: st, style: TextStyle(color: o.st == 'draft' || o.st == 'query' || o.st == 'fixwait' ? warnC(context) : null)),
                ]), style: TextStyle(color: muted(context), fontSize: 14)),
              ),
              Icon(Icons.chevron_right, size: 18, color: muted(context)),
            ]),
          ),
        ),
    ]);
  }

  List<Widget> _grouped(List<Op> list, {bool name = true}) {
    final rows = <Widget>[];
    String? last;
    for (final o in list) {
      final l = dayLabel(o.t);
      if (l != last) {
        rows.add(Padding(padding: const EdgeInsets.only(top: 14, bottom: 2), child: Muted(l, size: 13)));
        last = l;
      }
      rows.add(_row(o, name: name));
    }
    if (rows.isEmpty) rows.add(const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Center(child: Muted('Ничего не найдено'))));
    return rows;
  }

  Widget _switch() {
    final c = Theme.of(context).colorScheme;
    Widget seg(String v, String label, BorderRadius r) {
      final on = tab == v;
      return Expanded(
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: on ? c.primary : Colors.transparent)),
          child: InkWell(
            borderRadius: r,
            onTap: () => setState(() {
              tab = v;
              person = null;
              open = null;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(child: Tx(label, style: TextStyle(fontSize: 15, fontWeight: on ? kMid : FontWeight.w400, color: on ? c.primary : c.onSurface.withValues(alpha: 0.6)))),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(border: Border.all(color: c.outline.withValues(alpha: 0.6)), borderRadius: BorderRadius.circular(24)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          seg('P', 'Люди', const BorderRadius.horizontal(left: Radius.circular(23))),
          VerticalDivider(width: 1, thickness: 1, color: c.outline.withValues(alpha: 0.6)),
          seg('J', 'Журнал', const BorderRadius.horizontal(right: Radius.circular(23))),
        ]),
      ),
    );
  }

  List<Widget> _journal() {
    final d = store.data;
    final ql = q.toLowerCase().trim();
    bool match(Op o) => ql.isEmpty || '${d.whoName(o)} ${d.title(o)} ${_purpose(o)} ${o.note}'.toLowerCase().contains(ql);
    final list = d.sorted().where(d.inJournal).where(_f[ty] ?? _f['Все']!).where(match).toList();
    final hl = d.sorted().where(d.inHistory).where(match).toList();
    final nFix = hl.where((o) => o.rev == null && d.voided(o)).length, nCan = hl.where((o) => o.st == 'cancelled').length, nOther = hl.length - nFix - nCan - hl.where((o) => o.rev != null).length;
    return [
      const SizedBox(height: 10),
      TextField(
        controller: _q,
        onChanged: (v) => setState(() => q = v),
        decoration: InputDecoration(hintText: tx('Поиск: имя, цель, комментарий'), prefixIcon: const Icon(Icons.search)),
      ),
      Chips(opts: _f.keys.toList(), value: ty, onSel: (v) => setState(() {
            ty = v;
            open = null;
          })),
      ..._grouped(list),
      if (hl.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            onPressed: () => setState(() => hist = !hist),
            child: Tx(hist
                ? 'Скрыть историю изменений'
                : txf('Скрыто: {0} · Показать', [
                    [
                      if (nFix > 0) txf('исправлений: {0}', [nFix]),
                      if (nCan > 0) txf('отменено: {0}', [nCan]),
                      if (nOther > 0) txf('не меняют сейф: {0}', [nOther]),
                    ].join(', ')
                  ])),
          ),
        ),
      if (hist && hl.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.only(top: 14), child: Tx('История изменений', style: TextStyle(fontSize: 17))),
        const Muted('Не меняет сумму в сейфе. В Excel есть всё.', size: 13),
        ..._grouped(hl),
      ],
      const SizedBox(height: 16),
      const Muted('Записи не удаляются. Исправленные, отменённые и «занял у коллеги» — в «Истории изменений» внизу.', size: 13),
    ];
  }

  List<Widget> _people() {
    final d = store.data;
    final p = person == null ? null : d.person(person!);
    if (p == null) {
      return [
        const SizedBox(height: 6),
        for (final x in d.ranked(d.people.where((x) => x.st != 'rejected')))
          Builder(builder: (c) {
            final s = d.pstat(x.id);
            return LineRow(
              onTap: () => setState(() {
                person = x.id;
                open = null;
              }),
              left: Tx('${x.n}${x.st == 'off' ? tx(' · отключён') : ''}', style: const TextStyle(fontSize: 15)),
              right: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                nz(s.d)
                    ? Tx(s.over ? txf('{0} · просрочен', [debtTxt(s.d)]) : debtTxt(s.d), style: TextStyle(color: s.over ? warnC(c) : null))
                    : const Muted('долга нет'),
                if (nz(s.v)) Muted(txf('подотчёт {0}', [debtTxt(s.v)]), size: 13),
              ]),
            );
          }),
      ];
    }
    final s = d.pstat(p.id);
    final ops = d.sorted().where((o) => o.who == p.id && (d.inJournal(o) || o.lent)).toList();
    return [
      const SizedBox(height: 6),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: () => setState(() {
            person = null;
            open = null;
          }),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: const Tx('Люди'),
        ),
      ),
      Tx(p.n, style: const TextStyle(fontSize: 22)),
      LineRow(left: const Tx('Личный долг'), right: Tx(nz(s.d) ? (s.over ? txf('{0} · просрочен', [debtTxt(s.d)]) : debtTxt(s.d)) : '—', style: TextStyle(color: s.over ? warnC(context) : null))),
      LineRow(left: const Tx('Подотчёт'), right: Tx(nz(s.v) ? debtTxt(s.v) : '—')),
      LineRow(left: const Tx('Лимит'), right: Tx(p.limUsd != null ? money(p.limUsd!, 'USD') : '—')),
      if (d.hasMl(p.id)) LineRow(left: const Tx('Месячный лимит'), right: Tx('${money(p.ml!, 'USD')} · ${mlBalTxt(d.mlBal(p.id) ?? 0)}')),
      if (p.st == 'on' && store.isTreasurer && !store.selfSpace)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(onPressed: () => openOpForm(context, type: T.ret, who: p.id), child: const Tx('Записать возврат')),
            OutlinedButton(onPressed: () => openOpForm(context, type: T.take, who: p.id), child: const Tx('Выдать')),
            OutlinedButton(onPressed: () => openOpForm(context, type: T.rep, who: p.id), child: const Tx('Отчёт по чеку')),
          ]),
        ),
      const Padding(padding: EdgeInsets.only(top: 18), child: Tx('Записи', style: TextStyle(fontWeight: FontWeight.w600))),
      if (ops.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Операций пока нет')),
      ..._grouped(ops, name: false).where((_) => ops.isNotEmpty),
    ];
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        _switch(),
        ...(tab == 'J' ? _journal() : _people()),
      ]);
}
