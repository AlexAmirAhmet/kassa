import '../i18n.dart';
import 'dart:io';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';
import 'emp_forms.dart';
import 'loan.dart';
import 'op_form.dart';

// «В кассу» / «Из кассы» у всех ролей (утверждённые демо 25.12 и 27.12).
// Шаг 1 — две кнопки, шаг 2 — зачем берут или откуда деньги, затем форма.

const kInGreen = Color(0xFF4FBF7F);
const kOutRed = Color(0xFFEF6B6B);

/// Чей список пунктов: сотрудник, менеджер (в своём пространстве) или CEO.
String cashRole() {
  if (store.role == 'ceo') return 'ceo';
  if (store.isTreasurer && !store.selfSpace) return 'fm';
  return 'emp';
}

typedef _Opt = (String, String, IconData);

List<_Opt> cashOpts(String dir, [String? role]) {
  final r = role ?? cashRole();
  if (dir == 'out') {
    const work = ('work', 'Расходы компании', Icons.work_outline);
    const exch = ('exch', 'На обмен', Icons.swap_horiz);
    const debt = ('debt', 'Вернуть долг компании', Icons.receipt_long_outlined);
    const other = ('other', 'Для другого', Icons.group_outlined);
    const sal = ('sal', 'Зарплата', Icons.payments_outlined);
    // Месячный лимит вместо зарплаты (28.12): слов «зарплата» и «в долг» для такого человека нет — просто «Себе».
    final ml = r != 'ceo' && store.data.hasMl(store.me);
    final self = ('self', r == 'ceo' ? 'Себе (без возврата)' : (ml ? 'Себе' : 'Себе в долг'), Icons.person_outline);
    return r == 'emp' ? [work, exch, other, if (!ml) sal, self] : [work, exch, debt, other, if (!ml) sal, self];
  }
  const rev = ('rev', 'Выручка', Icons.storefront_outlined);
  const exch = ('exch', 'С обмена', Icons.swap_horiz);
  const left = ('left', 'Остаток с работы', Icons.undo);
  const oth = ('oth', 'Другое', Icons.more_horiz);
  switch (r) {
    case 'fm':
      return [rev, exch, left, ('debt', 'Возврат долга', Icons.receipt_long_outlined), ('ceo', 'От CEO', Icons.person_outline), ('safe', 'Из другой кассы', Icons.lock_outline), ('loan', 'Займ в кассу', Icons.account_balance_outlined), oth];
    case 'ceo':
      return [('dep', 'Вклад (без возврата)', Icons.person_outline), ('inv', 'Инвестиция', Icons.trending_up), ('cdebt', 'В долг компании', Icons.receipt_long_outlined), rev, oth];
    default:
      return [rev, exch, left, ('debt', 'Возвращаю свой долг', Icons.receipt_long_outlined), oth];
  }
}

/// Шаг 1: «В кассу» или «Из кассы».
Future<void> openCash(BuildContext context) async {
  final ch = await sheet<String>(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Tx('Записать', style: TextStyle(fontSize: 22)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: ChoiceButton(Icons.south_west, 'В кассу', () => Navigator.pop(c, 'in'), iconColor: kInGreen)),
        const SizedBox(width: 8),
        Expanded(child: ChoiceButton(Icons.north_east, 'Из кассы', () => Navigator.pop(c, 'out'), iconColor: kOutRed)),
      ]),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerLeft, child: SheetBack(() => Navigator.pop(c))),
    ]),
  );
  if (ch == null || !context.mounted) return;
  await openCashDir(context, ch, fromChoose: true);
}

/// Шаг 2: список пунктов. fromChoose — пришли с шага «В кассу / Из кассы»: «Назад» вернёт туда, иначе — на главную.
Future<void> openCashDir(BuildContext context, String dir, {bool fromChoose = false}) async {
  final opts = cashOpts(dir);
  final ch = await sheet<String>(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Tx(dir == 'in' ? 'В кассу' : 'Из кассы', style: const TextStyle(fontSize: 22)),
      Muted(dir == 'in' ? 'Откуда деньги' : 'Зачем берёте'),
      const SizedBox(height: 4),
      for (final o in opts)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              foregroundColor: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: () => Navigator.pop(c, o.$1),
            child: Row(children: [Icon(o.$3, size: 20, color: accent(c)), const SizedBox(width: 10), Tx(o.$2, style: const TextStyle(fontSize: 16))]),
          ),
        ),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerLeft, child: SheetBack(() => Navigator.pop(c, '\u0000back'))),
    ]),
  );
  if (ch == null || !context.mounted) return;
  if (ch == '\u0000back') {
    if (fromChoose) await openCash(context);
    return;
  }
  void again() => openCashDir(context, dir, fromChoose: fromChoose);
  if (dir == 'out' && ch == 'sal') {
    // Зарплата — своя форма: оклад месяца, сверх оклада — личный долг.
    await openOpForm(context, type: T.sal, who: store.me, back: again);
    return;
  }
  if (dir == 'in' && ch == 'loan') {
    await Navigator.push(context, VRoute(builder: (_) => const NewLoanScreen()));
    return;
  }
  await sheet(context, (c) => CashForm(dir: dir, opt: ch, root: context, back: again));
}

class CashForm extends StatefulWidget {
  final String dir, opt;
  final BuildContext root;
  final VoidCallback? back; // «← Назад»: снова список пунктов
  const CashForm({super.key, required this.dir, required this.opt, required this.root, this.back});
  @override
  State<CashForm> createState() => _CashFormState();
}

class _CashFormState extends State<CashForm> {
  final a = TextEditingController(), note = TextEditingController(), forName = TextEditingController(), whoQ = TextEditingController();
  final items = <(TextEditingController, TextEditingController)>[];
  final own = <String>[];
  String cur = 'TMT', chk = 'now', forWho = 'ceo', fw = 'me', dirn = directions.first, ck = 'dep', err = '', nameErr = '';
  String? pid, photo, leftId, xId, debtKey;
  DateTime due = DateTime.now().add(const Duration(days: 7));
  bool saving = false, retNow = false;
  String from = 'safe', lentBy = ''; // откуда деньги: из сейфа / занял у коллеги (сейф был закрыт)

  String get dir => widget.dir;
  String get opt => widget.opt;
  bool get fm => cashRole() == 'fm';
  String get me => store.me;

  /// За кого запись: менеджер может записать за другого человека.
  String get who => fm && fw == 'p' && pid != null ? pid! : me;

  @override
  void initState() {
    super.initState();
    a.addListener(() => setState(() {}));
    if (opt == 'left') _autoLeft();
  }

  String _title() => cashOpts(dir).firstWhere((o) => o.$1 == opt, orElse: () => (opt, opt, Icons.circle)).$2;

  /// «Откуда деньги» (сборка 38): из сейфа или занял у коллеги, когда сейф был закрыт.
  List<Widget> _from() {
    final d = store.data;
    final ppl = d.people.where((p) => p.id != who && p.st == 'on').toList();
    if (lentBy.isNotEmpty && !ppl.any((p) => p.id == lentBy)) lentBy = '';
    final n = parseNum(a.text) ?? 0;
    final have = store.safeNow()[cur] ?? 0;
    return [
      const FieldLabel('Откуда деньги'),
      Chips(opts: const ['safe', 'col'], value: from, label: (k) => k == 'safe' ? tx('Из сейфа') : tx('Занял у коллеги, сейф был закрыт'), onSel: (v) => setState(() => from = v)),
      if (from == 'safe') Padding(padding: const EdgeInsets.only(top: 6), child: Muted(txf('В сейфе сейчас: {0}', [money(have, cur)]), size: 13)),
      if (from == 'col') ...[
        const FieldLabel('У кого заняли'),
        if (ppl.isEmpty) const Muted('Нет других людей в списке', size: 13),
        if (ppl.isNotEmpty) Chips(opts: [for (final p in ppl) p.id], value: lentBy, label: (k) => d.nm(k), onSel: (v) => setState(() => lentBy = v)),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Muted(
            lentBy.isEmpty
                ? 'Сейф не трогаем. Компания будет должна коллеге, он подтвердит, что дал.'
                : txf('Сейф не трогаем. Компания должна: {0} — {1}. {0} получит запрос «Подтвердите: вы дали».', [d.nm(lentBy), money(n, cur)]),
            size: 13,
          ),
        ),
      ],
    ];
  }

  double _rest(Op o) => store.data.leftover(o) - store.data.returned(o);
  List<Op> get _leftOpen => store.data.leftoverOpen().where((o) => o.who == who).toList();
  List<Op> get _exchOpen => store.data.openExch(who);

  void _autoLeft() {
    final l = _leftOpen;
    if (l.isEmpty) return;
    final x = l.firstWhere((o) => o.id == leftId, orElse: () => l.first);
    leftId = x.id;
    cur = x.amt.first.c;
    a.text = numTxt(double.parse(_rest(x).toStringAsFixed(2)));
  }

  /// Долги компании, которые можно вернуть: займы и CEO (по валютам).
  List<(String, String, Op?, Amt)> _debts() {
    final d = store.data;
    final out = <(String, String, Op?, Amt)>[];
    for (final l in d.loansOpen()) {
      out.add(('l:${l.id}', txf('Займ · {0} {1}', [d.lenderOf(l), money(d.loanLeft(l), l.amt.first.c)]), l, Amt(l.amt.first.c, d.loanLeft(l))));
    }
    d.oweCeo().forEach((c, v) {
      if (v > 0.004) out.add(('c:$c', txf('CEO · компания должна {0}', [money(v, c)]), null, Amt(c, v)));
    });
    return out;
  }

  Future<void> _send(Op o, {String? photo}) async {
    if (!await minusGuard(context, o)) return;
    setState(() => saving = true);
    try {
      await sendOp(o, photo: photo);
      if (retNow && o.type == T.take && o.pur == 'Расход компании') {
        final l = store.data.leftover(o);
        if (l > 0.004) await store.returnLeftover(o, double.parse(l.toStringAsFixed(2)));
      }
    } catch (e) {
      return setState(() {
        saving = false;
        err = saveErr(e);
      });
    }
    if (mounted) _close(o);
  }

  void _close(Op? o) {
    final m = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    m.showSnackBar(SnackBar(content: Tx(o != null && o.st == 'pend' ? 'Ушло на подтверждение' : 'Записано'), behavior: SnackBarBehavior.floating));
  }

  Future<void> _save() async {
    final d = store.data;
    final n = parseNum(a.text) ?? 0;
    void fail(String m) => setState(() => err = tx(m));
    if (fm && fw == 'p' && pid == null && opt != 'debt') return fail('Укажите, за кого записываете');
    if (dir == 'in' && opt == 'debt' && fm && pid == null) return fail('Выберите, кто возвращает');
    if (n <= 0) return fail('Введите сумму');
    final o = Op(id: store.newId(), t: now(), by: me, who: who, type: dir == 'in' ? T.put : T.take, note: note.text.trim());
    if (dir == 'out') {
      o.amt = [Amt(cur, -n)];
      switch (opt) {
        case 'work':
          o.pur = chk == 'now' ? 'Расход компании' : 'Подотчёт';
          if (from == 'col') {
            if (lentBy.isEmpty || lentBy == who) return fail('Выберите, у кого заняли');
            o
              ..lentBy = lentBy
              ..lentAck = false;
          }
          o.items = [
            for (final (nm, pr) in items)
              if (nm.text.trim().isNotEmpty || (parseNum(pr.text) ?? 0) > 0) Item(nm.text.trim(), parseNum(pr.text) ?? 0),
          ];
          return _send(o, photo: chk == 'now' ? photo : null);
        case 'exch':
          o.pur = 'Обмен';
          return _send(o);
        case 'debt':
          final ds = _debts();
          if (ds.isEmpty) return fail('Долгов компании нет');
          final x = ds.firstWhere((e) => e.$1 == debtKey, orElse: () => ds.first);
          if (n > x.$4.a + 0.5) return setState(() => err = txf('Больше долга: {0}', [money(x.$4.a, x.$4.c)]));
          if (x.$3 != null) {
            final probe = Op(id: 'probe', t: now(), by: me, who: me, type: T.lret, amt: [Amt(x.$4.c, -n)]);
            if (!await minusGuard(context, probe)) return;
            setState(() => saving = true);
            try {
              await store.payLoan(x.$3!, Amt(x.$4.c, n), minusWhy: probe.minusWhy);
            } catch (e) {
              return setState(() {
                saving = false;
                err = saveErr(e);
              });
            }
            if (mounted) _close(null);
            return;
          }
          final ceo = d.firstWith('ceo');
          if (ceo == null) return fail('Нет человека с правами CEO');
          o
            ..type = T.ceo
            ..who = ceo.id
            ..dir = 'out'
            ..kind = 'Возврат долга'
            ..amt = [Amt(x.$4.c, -n)];
          return _send(o);
        case 'other':
          if (forWho == 'ceo') {
            final ceo = d.firstWith('ceo');
            if (ceo == null) return fail('Нет человека с правами CEO');
            o
              ..type = T.ceo
              ..who = ceo.id
              ..via = who
              ..dir = 'out'
              ..kind = 'Без возврата';
          } else if (own.contains(forWho)) {
            // Человек не из списка: деньги висят на взявшем, пока он не отчитается.
            o
              ..pur = 'Подотчёт'
              ..note = ['для: $forWho', if (note.text.trim().isNotEmpty) note.text.trim()].join(' · ');
          } else {
            return fail('Выберите, для кого, или впишите имя и нажмите галочку');
          }
          return _send(o);
        case 'self':
          if (cashRole() == 'ceo') {
            o
              ..type = T.ceo
              ..who = me
              ..dir = 'out'
              ..kind = 'Без возврата';
          } else {
            o
              ..pur = 'Личное'
              ..due = store.data.hasMl(o.who) ? null : DateTime(due.year, due.month, due.day, 23, 59).millisecondsSinceEpoch;
          }
          return _send(o);
      }
      return;
    }
    // ----- В кассу -----
    o.amt = [Amt(cur, n)];
    switch (opt) {
      case 'rev':
        o
          ..src = 'Выручка'
          ..dirn = dirn;
        return _send(o);
      case 'oth':
        o.src = 'Прочее';
        return _send(o);
      case 'exch':
        final ex = _exchOpen;
        if (ex.isEmpty) return fail('Нет взятого на обмен');
        final t0 = ex.firstWhere((x) => x.id == xId, orElse: () => ex.first);
        o
          ..amt = [Amt(t0.amt.first.c == 'USD' ? 'TMT' : 'USD', n)]
          ..src = 'Обмен'
          ..xOf = t0.id;
        return _send(o);
      case 'left':
        final l = _leftOpen;
        if (l.isEmpty) {
          o.src = 'Возврат';
          return _send(o);
        }
        final x = l.firstWhere((e) => e.id == leftId, orElse: () => l.first);
        final rest = _rest(x);
        if (n > rest + 0.004) return setState(() => err = txf('Больше остатка: осталось {0} {1}', [fmtNum(rest), cl(x.amt.first.c)]));
        setState(() => saving = true);
        try {
          final r = await store.returnLeftover(x, n);
          if (mounted) _close(r);
        } catch (e) {
          setState(() {
            saving = false;
            err = saveErr(e);
          });
        }
        return;
      case 'debt':
        o
          ..type = T.ret
          ..who = fm ? pid! : me;
        return _send(o);
      case 'ceo':
      case 'dep':
      case 'inv':
      case 'cdebt':
        final k = opt == 'ceo' ? ck : opt;
        final ceo = d.firstWith('ceo');
        if (opt == 'ceo' && ceo == null) return fail('Нет человека с правами CEO');
        o
          ..type = T.ceo
          ..who = opt == 'ceo' ? ceo!.id : me
          ..dir = 'in'
          ..kind = k == 'dep' ? 'Вклад' : (k == 'inv' ? 'Инвестиция' : 'Долг');
        return _send(o);
      case 'safe':
        o
          ..type = T.xfer
          ..who = kOtherSafe;
        o.log.add([now(), '$kOtherSafeName: отдала']);
        return _send(o);
    }
  }

  // ---------- части формы ----------
  Widget _ctx([String hint = 'по желанию']) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const FieldLabel('Контекст'),
        TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx(hint))),
      ]);

  /// Подходящие люди по введённому имени (для «Записываю за» и «Кто возвращает»).
  Widget _personPicker({bool debtOnly = false}) {
    final d = store.data;
    final q = whoQ.text.trim().toLowerCase();
    final all = d.ranked(d.people.where((p) => p.st == 'on' && (!debtOnly || nz(d.pstat(p.id).d))));
    final hits = all.where((p) => q.isEmpty || p.n.toLowerCase().contains(q)).take(8).toList();
    final sel = pid == null ? null : d.person(pid!);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: whoQ,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => setState(() {
          pid = null;
          err = '';
        }),
        decoration: InputDecoration(hintText: tx('имя')),
      ),
      if (sel != null)
        Padding(padding: const EdgeInsets.only(top: 6), child: Muted(debtOnly ? txf('{0} · долг {1}', [sel.n, debtTxt(d.pstat(sel.id).d)]) : sel.n, size: 13))
      else if (hits.isEmpty)
        Padding(padding: const EdgeInsets.only(top: 6), child: Muted(debtOnly ? 'Людей с долгом не нашлось' : 'Никого не нашлось', size: 13))
      else
        Chips(
          opts: [for (final p in hits) p.id],
          value: pid ?? '',
          label: (id) {
            final p = d.person(id)!;
            return debtOnly ? '${p.n} · ${debtTxt(d.pstat(id).d)}' : p.n;
          },
          onSel: (id) => setState(() {
            pid = id;
            whoQ.text = d.person(id)!.n;
            err = '';
            if (opt == 'left') _autoLeft();
          }),
        ),
    ]);
  }

  List<Widget> _forWho() => !fm
      ? []
      : [
          const FieldLabel('Записываю за'),
          Chips(opts: const ['me', 'p'], value: fw, label: (k) => k == 'me' ? tx('Себя') : tx('Другого человека'), onSel: (v) => setState(() {
                fw = v;
                pid = null;
                whoQ.clear();
                if (opt == 'left') _autoLeft();
              })),
          if (fw == 'p') _personPicker(),
        ];

  List<Widget> _items() {
    var sum = 0.0;
    for (final (_, p) in items) {
      sum += parseNum(p.text) ?? 0;
    }
    final total = parseNum(a.text) ?? 0;
    return [
      for (var i = 0; i < items.length; i++)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Expanded(flex: 3, child: TextField(controller: items[i].$1, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('пункт')))),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: TextField(controller: items[i].$2, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(hintText: tx('цена')), onChanged: (_) => setState(() {}))),
            IconButton(onPressed: () => setState(() => items.removeAt(i)), icon: Icon(Icons.close, size: 18, color: muted(context)), tooltip: tx('Убрать')),
          ]),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => setState(() => items.add((TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add), label: const Tx('пункт')),
      ),
      if (items.isNotEmpty) Muted(total > 0 ? txf('Покупки {0} из {1}', [fmtNum(sum), fmtNum(total)]) : txf('Покупки {0}', [fmtNum(sum)]), size: 13),
      if (items.isNotEmpty && chk == 'now' && total - sum > 0.004)
        ReturnNowRow(left: double.parse((total - sum).toStringAsFixed(2)), cur: cur, on: retNow, onChanged: (v) => setState(() => retNow = v)),
    ];
  }

  Widget _amount() => AmountField(a, cur, (v) => setState(() => cur = v));

  Widget _fixedAmount(String c, String label) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FieldLabel(label),
        MoneyField(a, c, (_) {}, curs: [c]),
      ]);

  Widget _card(bool sel, Widget child, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(border: Border.all(color: sel ? accent(context) : lineC(context)), borderRadius: BorderRadius.circular(12)),
            child: child,
          ),
        ),
      );

  List<Widget> _out() {
    final d = store.data;
    switch (opt) {
      case 'work':
        return [
          ..._forWho(),
          _amount(),
          Chips(opts: const ['now', 'later'], value: chk, label: (k) => k == 'now' ? tx('Чек сейчас') : tx('Чек потом'), onSel: (v) => setState(() => chk = v)),
          Padding(padding: const EdgeInsets.only(top: 6), child: Muted(chk == 'now' ? 'Сразу расход компании' : 'Подотчёт: висит на вас, пока не отчитаетесь чеком', size: 13)),
          ..._from(),
          _ctx('на что ушли деньги'),
          ..._items(),
          if (chk == 'now') ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final p = await pickCheck(context);
                  if (p != null) setState(() => photo = p);
                },
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: Tx(photo == null ? 'Фото чека' : 'Фото добавлено'),
              ),
            ),
            if (photo != null) Padding(padding: const EdgeInsets.only(top: 8), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(photo!), height: 140, width: double.infinity, fit: BoxFit.cover))),
          ],
        ];
      case 'exch':
        return [
          ..._forWho(),
          _amount(),
          const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Висит на вас, пока не вернёте обменянное: «В кассу» → «С обмена». Курс сделки посчитается сам', size: 13)),
          _ctx('где меняете, по желанию'),
        ];
      case 'debt':
        final ds = _debts();
        if (ds.isEmpty) return [const Padding(padding: EdgeInsets.only(top: 12), child: Muted('Долгов компании нет'))];
        final x = ds.firstWhere((e) => e.$1 == debtKey, orElse: () => ds.first);
        if (x.$4.c != cur) cur = x.$4.c;
        return [
          const FieldLabel('Кому возвращаем'),
          Chips(opts: [for (final e in ds) e.$1], value: x.$1, label: (k) => ds.firstWhere((e) => e.$1 == k).$2, onSel: (v) => setState(() {
                debtKey = v;
                a.clear();
              })),
          _fixedAmount(x.$4.c, 'Сумма'),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton(onPressed: () => setState(() => a.text = numTxt(double.parse(x.$4.a.toStringAsFixed(2)))), child: Tx(txf('Вернуть всё · {0}', [money(x.$4.a, x.$4.c)]))),
            ),
          ),
          _ctx(),
        ];
      case 'other':
        final ceo = d.firstWith('ceo');
        final whoOpts = [if (ceo != null && ceo.id != who) 'ceo', ...own];
        if (whoOpts.isNotEmpty && !whoOpts.contains(forWho)) forWho = whoOpts.first;
        if (whoOpts.isEmpty) forWho = '';
        void approve() {
          final n = forName.text.trim();
          if (n.isEmpty) return setState(() => nameErr = tx('Напишите имя'));
          setState(() {
            if (n.toLowerCase() == tx('CEO и семья').toLowerCase() && ceo != null && ceo.id != who) {
              forWho = 'ceo';
            } else {
              if (!own.contains(n)) own.add(n);
              forWho = n;
            }
            forName.clear();
            nameErr = '';
            err = '';
          });
        }

        return [
          ..._forWho(),
          _amount(),
          if (whoOpts.isNotEmpty) Chips(opts: whoOpts, value: forWho, label: (k) => k == 'ceo' ? 'CEO и семья' : k, onSel: (v) => setState(() => forWho = v)),
          const FieldLabel('Другой человек'),
          Row(children: [
            Expanded(
              child: TextField(
                controller: forName,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => approve(),
                onChanged: (_) => nameErr.isEmpty ? null : setState(() => nameErr = ''),
                decoration: InputDecoration(hintText: tx('имя')),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 52,
              height: 52,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: approve,
                child: Icon(Icons.check, color: accent(context), semanticLabel: tx('Утвердить имя')),
              ),
            ),
          ]),
          if (nameErr.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Tx(nameErr, style: TextStyle(fontSize: 13, color: errC(context)))),
          if (forWho.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Muted(forWho == 'ceo' ? 'Без возврата · долга нет' : txf('{0} не из списка: деньги висят на вас, пока не отчитаетесь', [forWho]), size: 13),
            ),
          _ctx(),
        ];
      case 'self':
        if (cashRole() == 'ceo') return [_amount(), const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Без возврата · долга нет', size: 13)), _ctx()];
        if (d.hasMl(who)) {
          // Месячный лимит: карточка «лимит · баланс», под суммой — что будет после записи; предупреждение — только самому человеку.
          final p = d.person(who)!, bal = d.mlBal(who) ?? 0;
          final k = cur == 'USD' ? 1.0 : d.rates()[cur]?.v;
          final take = k == null || k <= 0 ? 0.0 : (parseNum(a.text) ?? 0) / k;
          final after = bal - take;
          return [
            ..._forWho(),
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border.all(color: edgeC(context), width: edgeW(context)), borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Muted(txf('Месячный лимит {0}', [money(p.ml!, 'USD')]), size: 13),
                Tx(mlBalTxt(bal), style: TextStyle(fontSize: 18, color: bal < -0.004 ? errC(context) : null)),
              ]),
            ),
            _amount(),
            if (take > 0.004) Padding(padding: const EdgeInsets.only(top: 6), child: Muted(after >= -0.004 ? txf('После записи: баланс +{0}', [money(after, 'USD')]) : txf('После записи: баланс 0 \$, долг {0}', [money(-after, 'USD')]), size: 13)),
            if (take > 0.004 && after < -0.004 && who == me)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(border: Border.all(color: warnC(context)), borderRadius: BorderRadius.circular(12)),
                child: Tx(txf('Вы в зоне превышения лимита: {0} станет долгом. Его покроет лимит следующего месяца или верните раньше: «В кассу» → «Возвращаю свой долг».', [money(-after - (bal < 0 ? -bal : 0), 'USD')]), style: TextStyle(fontSize: 13, color: warnC(context))),
              ),
            _ctx(),
          ];
        }
        final debt = debtTxt(d.pstat(who).d);
        final lh = limitHint(who, parseNum(a.text) ?? 0, cur);
        return [
          ..._forWho(),
          _amount(),
          LineRow(
            onTap: () async {
              final x = await showDatePicker(context: context, initialDate: due, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 730)));
              if (x != null) setState(() => due = x);
            },
            left: const Muted('Верну до'),
            right: Tx('${due.day}.${two(due.month)}.${due.year}'),
          ),
          Padding(padding: const EdgeInsets.only(top: 8), child: Muted(txf(who == me ? 'Мой долг сейчас: {0}' : 'Долг сейчас: {0}', [debt.isEmpty ? tx('нет') : debt]), size: 13)),
          if (lh != null) Tx(lh.$1, style: TextStyle(fontSize: 13, color: lh.$2 ? warnC(context) : muted(context))),
          _ctx(),
        ];
    }
    return [];
  }

  List<Widget> _in() {
    final d = store.data;
    switch (opt) {
      case 'rev':
        return [..._forWho(), _amount(), const FieldLabel('Направление'), Chips(opts: directions, value: dirn, onSel: (v) => setState(() => dirn = v)), _ctx()];
      case 'oth':
        return [..._forWho(), _amount(), _ctx('что за деньги')];
      case 'safe':
        return [_amount(), _ctx('откуда, кто передал')];
      case 'exch':
        final ex = _exchOpen;
        if (ex.isEmpty) return [..._forWho(), const Padding(padding: EdgeInsets.only(top: 12), child: Muted('Взятого на обмен нет'))];
        final t0 = ex.firstWhere((x) => x.id == xId, orElse: () => ex.first);
        final other = t0.amt.first.c == 'USD' ? 'TMT' : 'USD';
        final n = parseNum(a.text) ?? 0;
        final took = t0.amt.first.a.abs();
        final u = t0.amt.first.c == 'USD' ? took : n, z = t0.amt.first.c == 'USD' ? n : took;
        final k = u > 0 && z > 0 ? z / u : null;
        final ref = t0.rk ?? d.rates()['TMT']?.v;
        final p = k == null || ref == null || ref <= 0 ? null : (k - ref) / ref * 100;
        return [
          ..._forWho(),
          const FieldLabel('Что брали на обмен'),
          for (final o in ex)
            _card(o.id == t0.id, Row(children: [Expanded(child: Tx(txf('Взял на обмен {0}', ['${fmtNum(o.amt.first.a.abs())} ${cl(o.amt.first.c)}']))), Muted(when(o.t), size: 13)]), () => setState(() => xId = o.id)),
          _fixedAmount(other, 'Сколько получили'),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Tx(
              k == null
                  ? tx('Курс сделки посчитается сам')
                  : (p == null ? txf('Курс сделки {0}', [numTxt(double.parse(k.toStringAsFixed(2)))]) : txf('Курс сделки {0} · в терминале {1} ({2}{3} %)', [numTxt(double.parse(k.toStringAsFixed(2))), numTxt(ref!), p >= 0 ? '+' : '−', p.abs().toStringAsFixed(1)])),
              style: TextStyle(fontSize: 13, color: p != null && p.abs() > 1 ? warnC(context) : muted(context)),
            ),
          ),
          _ctx(),
        ];
      case 'left':
        final l = _leftOpen;
        if (l.isEmpty) return [..._forWho(), const Padding(padding: EdgeInsets.only(top: 12), child: Muted('Открытых расходов с остатком нет. Запишется как возврат в сейф.', size: 13)), _amount(), _ctx()];
        final x = l.firstWhere((o) => o.id == leftId, orElse: () => l.first);
        final rest = _rest(x) - (parseNum(a.text) ?? 0);
        return [
          ..._forWho(),
          const FieldLabel('К какому расходу'),
          for (final o in l)
            _card(
              o.id == x.id,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Tx(o.note.isNotEmpty ? o.note : d.title(o))), Muted(day(o.t), size: 13)]),
                Muted(txf('взял {0} · по чеку {1} · осталось {2} {3}', [fmtNum(o.amt.first.a.abs()), fmtNum(o.amt.first.a.abs() - d.leftover(o)), fmtNum(_rest(o)), cl(o.amt.first.c)]), size: 13),
              ]),
              () => setState(() {
                leftId = o.id;
                _autoLeft();
              }),
            ),
          _fixedAmount(x.amt.first.c, 'Сумма'),
          Padding(padding: const EdgeInsets.only(top: 6), child: Muted(rest.abs() <= 0.004 ? 'После записи · закрыто полностью' : (rest > 0 ? txf('После записи останется {0}', [fmtNum(rest)]) : 'Больше остатка'), size: 13)),
        ];
      case 'debt':
        if (fm) {
          return [
            const FieldLabel('Кто возвращает'),
            _personPicker(debtOnly: true),
            _amount(),
            _ctx(),
          ];
        }
        final s = d.pstat(me).d..removeWhere((k, v) => v.abs() <= 0.004);
        return [
          _amount(),
          Padding(padding: const EdgeInsets.only(top: 6), child: Muted(txf('Мой долг сейчас: {0}', [s.isEmpty ? tx('нет') : debtTxt(s)]), size: 13)),
          for (final e in s.entries)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    cur = e.key;
                    a.text = numTxt(double.parse(e.value.toStringAsFixed(2)));
                  }),
                  child: Tx(txf('Вернуть всё · {0}', [money(e.value, e.key)])),
                ),
              ),
            ),
          _ctx(),
        ];
      case 'ceo':
        return [
          _amount(),
          const FieldLabel('Как дал'),
          Chips(opts: const ['dep', 'inv', 'cdebt'], value: ck, label: (k) => k == 'dep' ? tx('Вклад') : (k == 'inv' ? tx('Инвестиция') : tx('В долг компании')), onSel: (v) => setState(() => ck = v)),
          Padding(padding: const EdgeInsets.only(top: 6), child: Muted(ck == 'cdebt' ? 'Компания будет должна CEO' : 'Без возврата', size: 13)),
          _ctx(),
        ];
      case 'dep':
      case 'inv':
        return [_amount(), const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Без возврата', size: 13)), _ctx()];
      case 'cdebt':
        return [_amount(), const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Компания будет должна вам · видно в «Компания должна вам»', size: 13)), _ctx()];
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final f = dir == 'out' ? _out() : _in();
    final noSave = (dir == 'out' && opt == 'debt' && _debts().isEmpty) || (dir == 'in' && opt == 'exch' && _exchOpen.isEmpty);
    // «← Назад» внизу слева от «Записать» (утверждено 28.12): на шаг назад, к списку пунктов. Закрыть всё — свайп вниз.
    final back = SheetBack(() {
      final root = widget.root, again = widget.back;
      Navigator.pop(context);
      if (root.mounted) (again ?? () => openCashDir(root, dir))();
    });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tx(_title(), style: const TextStyle(fontSize: 22)),
      ...f,
      if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(err, style: TextStyle(color: errC(context)))),
      const SizedBox(height: 16),
      Row(children: [
        back,
        if (!noSave) ...[
          const SizedBox(width: 8),
          Expanded(child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: saving ? null : _save, child: Tx(saving ? 'Сохраняю…' : 'Записать'))),
        ],
      ]),
    ]);
  }
}
