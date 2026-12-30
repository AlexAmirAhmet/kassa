import '../i18n.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';
import 'cash.dart';
import 'op_form.dart';
import 'lent_pick.dart';

// «Записать» у сотрудника: «Себе» (долг, возврат) и «Не себе» (на работу, для другого, положил).

const kCur2 = kCurs;

/// Кнопка выбора со значком: «Себе», «Не себе».
class ChoiceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;
  const ChoiceButton(this.icon, this.label, this.onTap, {super.key, this.iconColor});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 22, color: iconColor ?? accent(context)),
        label: Tx(label, style: const TextStyle(fontSize: 16)),
      );
}

/// «Записать»: «В кассу» или «Из кассы» (сборка 33).
Future<void> openWrite(BuildContext context) => openCash(context);

/// Старый выбор «Себе / Не себе» (не используется с сборки 33).
Future<void> openWriteOld(BuildContext context) async {
  final ch = await sheet<String>(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Tx('Записать', style: TextStyle(fontSize: 22)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: ChoiceButton(Icons.person_outline, 'Себе', () => Navigator.pop(c, 'self'))),
        const SizedBox(width: 8),
        Expanded(child: ChoiceButton(Icons.group_outlined, 'Не себе', () => Navigator.pop(c, 'other'))),
      ]),
    ]),
  );
  if (ch == null || !context.mounted) return;
  if (ch == 'self') {
    await openSelf(context);
  } else {
    await openNotSelf(context);
  }
}

Future<void> openSelf(BuildContext context) => sheet(context, (c) => SelfForm(root: context));
Future<void> openNotSelf(BuildContext context) => sheet(context, (c) => NotSelfForm(root: context));

/// Сумма: крупное поле и «ман / $».
class AmountField extends StatelessWidget {
  final TextEditingController ctl;
  final String cur;
  final ValueChanged<String> onCur;
  const AmountField(this.ctl, this.cur, this.onCur, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const FieldLabel('Сумма'),
        MoneyField(ctl, cur, onCur),
      ]);
}

Future<String?> pickCheck(BuildContext context) async {
  final src = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Tx('Сфотографировать'), onTap: () => Navigator.pop(c, ImageSource.camera)),
        ListTile(leading: const Icon(Icons.photo_outlined), title: const Tx('Выбрать из галереи'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
      ]),
    ),
  );
  if (src == null) return null;
  try {
    final f = await ImagePicker().pickImage(source: src, imageQuality: 60, maxWidth: 1280, maxHeight: 1280);
    return f?.path;
  } catch (_) {
    return null;
  }
}

/// Защита от минуса (сборка 38): из сейфа нельзя выдать больше, чем там есть.
/// Окно «В сейфе не хватает» (сборка 42, утверждено 30.12): всё решается прямо в окне, одним нажатием —
/// «Занял у коллеги» (займ отдельно от кассы), «Выдать в долларах», у сотрудника «Спросить менеджера»,
/// у менеджера «Записать обмен» и «Всё равно записать» с причиной (её видят CEO и администратор).
/// true — можно записывать (запись могла измениться: займ у коллеги или доллары).
Future<bool> minusGuard(BuildContext context, Op o) async {
  final bal = store.safeNow();
  final m = AppData.minusAfter(bal, o);
  if (m.isEmpty) return true;
  final c = m.keys.first;
  final have = bal[c] ?? 0;
  final after = m[c]!;
  final need = o.amt.where((x) => x.c == c).fold<double>(0, (t, x) => t + x.a.abs());
  final tr = store.isTreasurer;
  final canCol = LentPick.fits(o) && !o.lent;
  final rate = c == 'TMT' ? store.data.rates()['TMT']?.v : null;
  final usd = rate != null && rate > 0 ? (need / rate).ceilToDouble() : 0.0;
  final canUsd = canCol && o.amt.length == 1 && usd > 0 && (bal['USD'] ?? 0) >= usd - 0.004;
  final red = errC(context);
  Widget opt(BuildContext c2, String k, String title, String sub) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          onPressed: () => Navigator.pop(c2, k),
          child: SizedBox(
            width: double.infinity,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Tx(title, style: TextStyle(fontSize: 15, color: Theme.of(c2).colorScheme.onSurface)),
              const SizedBox(height: 2),
              Muted(sub, size: 12),
            ]),
          ),
        ),
      );
  final ch = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c2) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Tx(txf('В сейфе только {0}', [money(have, c)]), style: TextStyle(color: red, fontSize: 20)),
        const SizedBox(height: 4),
        Tx(txf('Не хватает {0}. Как было на самом деле?', [money(-after, c)]), style: const TextStyle(fontSize: 15)),
        if (canCol) opt(c2, 'col', 'Занял у коллеги', 'запишется в «Займы у коллег», в кассу не попадёт'),
        if (canUsd) opt(c2, 'usd', 'Выдать в долларах', txf('в сейфе {0} · {1} ≈ {2} по курсу {3}', [money(bal['USD'] ?? 0, 'USD'), money(need, c), money(usd, 'USD'), fmtNum(rate!)])),
        if (!tr && LentPick.fits(o)) opt(c2, 'ask', 'Спросить менеджера', 'вдруг не записан приход или обмен — запись сохранится в «Не оформлено»'),
        if (tr && c == 'TMT' && (bal['USD'] ?? 0) > 0.004) opt(c2, 'exch', 'Записать обмен', 'доллары поменяли на манаты — сначала запишите обмен'),
        if (tr) opt(c2, 'why', 'Всё равно записать', 'с причиной — её увидят CEO и администратор'),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: SheetBack(() => Navigator.pop(c2))),
      ]),
    ),
  );
  if (!context.mounted || ch == null) return false;
  switch (ch) {
    case 'col':
      final lp = LentPick()..col = true;
      final who = o.type == T.ceo && o.via != null ? o.via! : o.who;
      final ok = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (c2) => StatefulBuilder(
          builder: (c2, set) => Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(c2).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                Tx(txf('Кто дал {0}?', [money(need, c)]), style: const TextStyle(fontSize: 19)),
                ...lp.nameField(c2, set, who: who),
                const SizedBox(height: 12),
                Row(children: [
                  SheetBack(() => Navigator.pop(c2)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        final e = LentPick.applyName(o, lp.name.text);
                        if (e != null) return set(() => lp.err = tx(e));
                        Navigator.pop(c2, true);
                      },
                      child: const Tx('Записать займ'),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      );
      return ok == true;
    case 'usd':
      final was = money(need, c);
      o.amt = [Amt('USD', -usd)];
      o.log.add([now(), 'Выдано в долларах вместо $was (курс ${fmtNum(rate!)})']);
      return minusGuard(context, o);
    case 'ask':
      o
        ..st = 'draft'
        ..log.add([now(), 'В сейфе не хватает — спросить менеджера']);
      if (o.log.length == 1) o.log.insert(0, [now(), 'Записал: ${store.myName}']);
      try {
        await store.addOp(o);
      } catch (_) {}
      if (!context.mounted) return false;
      final msg = ScaffoldMessenger.of(context);
      Navigator.maybePop(context);
      msg.showSnackBar(const SnackBar(content: Tx('Сохранено в «Не оформлено». Менеджер увидит'), behavior: SnackBarBehavior.floating));
      return false;
    case 'exch':
      await openOpForm(context, type: T.exch);
      return false;
  }
  final why = TextEditingController();
  String err = '';
  final r = await showDialog<String>(
    context: context,
    builder: (dc) => StatefulBuilder(
      builder: (dc, upd) => AlertDialog(
        title: Tx(txf('В сейфе {0}, после записи будет {1}', [money(have, c), money(after, c)]), style: TextStyle(color: red, fontSize: 19)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Tx('Укажите причину — её увидят CEO и администратор.'),
          const SizedBox(height: 8),
          TextField(controller: why, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('например: обмен запишу через час'))),
          if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Tx(err, style: TextStyle(color: red, fontSize: 13))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc), child: const Tx('Отмена')),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: red, side: BorderSide(color: red)),
            onPressed: () => why.text.trim().isEmpty ? upd(() => err = tx('Напишите причину')) : Navigator.pop(dc, why.text.trim()),
            child: const Tx('Всё равно записать'),
          ),
        ],
      ),
    ),
  );
  if (r == null) return false;
  o.minusWhy = r.length > 200 ? r.substring(0, 200) : r;
  o.log.add([now(), 'Больше остатка: ${o.minusWhy}']);
  return true;
}

/// Отправить операцию сотрудника: на подтверждение (у менеджера — сразу подтверждена).
Future<void> sendOp(Op o, {String? photo}) async {
  final tr = store.isTreasurer;
  o.st = tr ? (o.who == store.me ? 'self' : 'ok') : 'pend';
  final ts = now();
  o.log.add([ts, 'Записал: ${store.myName}']);
  o.log.add([ts, tr ? (o.st == 'self' ? 'Самоподтверждение' : 'Подтвердил: ${store.myName}') : 'Отправлено на подтверждение']);
  await store.addOp(o, photoTmp: photo);
}

void _done(BuildContext context, Op? o) {
  final m = ScaffoldMessenger.of(context);
  Navigator.pop(context);
  m.showSnackBar(SnackBar(content: Tx(o == null || o.st == 'pend' ? 'Ушло на подтверждение' : 'Записано'), behavior: SnackBarBehavior.floating));
}

/// Текст лимита: «Лимит 500 $, с этой суммой будет ≈ 620 $».
(String, bool)? limitHint(String who, double add, String cur) {
  final d = store.data;
  final l = d.person(who)?.limUsd;
  if (l == null) return null;
  final k = d.rates()[cur];
  final held = d.heldUsd(who);
  if (k == null || add <= 0) return (txf('Лимит {0}, на руках ≈ {1}', [money(l, 'USD'), money(held.roundToDouble(), 'USD')]), false);
  final after = held + add / k.v;
  final over = after > l + 0.5;
  return (txf('Лимит {0}, с этой суммой будет ≈ {1}{2}', [money(l, 'USD'), money(after.roundToDouble(), 'USD'), over ? tx(' · нужно согласие финансового менеджера') : '']), over);
}

// ======================= Себе =======================

class SelfForm extends StatefulWidget {
  final BuildContext root; // экран, откуда открыли: на нём откроется форма зарплаты
  const SelfForm({super.key, required this.root});
  @override
  State<SelfForm> createState() => _SelfFormState();
}

class _SelfFormState extends State<SelfForm> {
  final a = TextEditingController(), note = TextEditingController();
  String mode = 'take', cur = 'USD', err = '';
  DateTime due = DateTime.now().add(const Duration(days: 7));
  bool saving = false;

  @override
  void initState() {
    super.initState();
    a.addListener(() => setState(() {}));
  }

  Future<void> _save() async {
    final n = parseNum(a.text) ?? 0;
    if (n <= 0) return setState(() => err = 'Введите сумму');
    final me = store.me;
    final o = Op(id: store.newId(), t: now(), by: me, who: me, type: mode == 'take' ? T.take : T.ret, note: note.text.trim());
    if (mode == 'take') {
      o
        ..amt = [Amt(cur, -n)]
        ..pur = 'Личное'
        ..due = DateTime(due.year, due.month, due.day, 23, 59).millisecondsSinceEpoch;
    } else {
      o.amt = [Amt(cur, n)];
    }
    if (!await minusGuard(context, o)) return;
    setState(() => saving = true);
    try {
      await sendOp(o);
    } catch (e) {
      return setState(() {
        saving = false;
        err = saveErr(e);
      });
    }
    if (mounted) _done(context, o);
  }

  @override
  Widget build(BuildContext context) {
    final d = store.data, me = store.me;
    final debt = debtTxt(d.pstat(me).d);
    final lh = mode == 'take' ? limitHint(me, parseNum(a.text) ?? 0, cur) : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Tx('Себе', style: TextStyle(fontSize: 22)),
      Chips(
        opts: const ['take', 'ret', 'sal'],
        value: mode,
        label: (k) => k == 'take' ? tx('Беру в долг') : (k == 'ret' ? 'Возвращаю' : 'Зарплата'),
        onSel: (v) {
          if (v == 'sal') {
            // Зарплата — своя форма: оклад месяца, сверх оклада — личный долг.
            final root = widget.root;
            Navigator.pop(context);
            if (root.mounted) openOpForm(root, type: T.sal, who: store.me);
            return;
          }
          setState(() => mode = v);
        },
      ),
      AmountField(a, cur, (v) => setState(() => cur = v)),
      if (mode == 'take')
        LineRow(
          onTap: () async {
            final x = await showDatePicker(context: context, initialDate: due, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 730)));
            if (x != null) setState(() => due = x);
          },
          left: const Muted('Верну до'),
          right: Tx('${due.day}.${two(due.month)}.${due.year}'),
        ),
      Padding(padding: const EdgeInsets.only(top: 8), child: Muted(txf('Мой долг сейчас: {0}', [debt.isEmpty ? tx('нет') : debt]), size: 13)),
      if (lh != null) Tx(lh.$1, style: TextStyle(fontSize: 13, color: lh.$2 ? warnC(context) : muted(context))),
      const FieldLabel('Контекст'),
      TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('по желанию'))),
      if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(err, style: TextStyle(color: errC(context)))),
      const SizedBox(height: 16),
      FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: saving ? null : _save, child: Tx(saving ? 'Сохраняю…' : 'Записать')),
    ]);
  }
}

// ======================= Не себе =======================

class NotSelfForm extends StatefulWidget {
  final BuildContext root;
  const NotSelfForm({super.key, required this.root});
  @override
  State<NotSelfForm> createState() => _NotSelfFormState();
}

class _NotSelfFormState extends State<NotSelfForm> {
  final a = TextEditingController(), note = TextEditingController(), forName = TextEditingController();
  final items = <(TextEditingController, TextEditingController)>[];
  final own = <String>[]; // «Для другого»: вписанные и утверждённые галочкой имена
  String dir = 'take', cur = 'TMT', kind = 'work', chk = 'now', forWho = 'ceo', src = 'left', dirn = directions.first, err = '', nameErr = '';
  String? photo, left; // left — расход, по которому возвращаю остаток
  bool saving = false, retNow = false;

  @override
  void initState() {
    super.initState();
    a.addListener(() => setState(() {}));
  }

  List<Op> get _open => store.data.leftoverOpen().where((o) => o.who == store.me).toList();
  List<Op> get _exch => store.data.openExch(store.me);
  String? xTake; // «С обмена»: к какому «взял на обмен»

  double _rest(Op o) => store.data.leftover(o) - store.data.returned(o);

  void _setLeft(Op o) {
    left = o.id;
    cur = o.amt.first.c;
    a.text = numIn(double.parse(_rest(o).toStringAsFixed(2)));
  }

  void _pickLeft(Op o) => setState(() => _setLeft(o));

  Future<void> _save() async {
    final n = parseNum(a.text) ?? 0;
    if (n <= 0) return setState(() => err = 'Введите сумму');
    final d = store.data, me = store.me;
    final o = Op(id: store.newId(), t: now(), by: me, who: me, type: dir == 'take' ? T.take : T.put, note: note.text.trim());
    if (dir == 'take') {
      o.amt = [Amt(cur, -n)];
      if (kind == 'exch') {
        o.pur = 'Обмен';
      } else if (kind == 'work') {
        o.pur = chk == 'now' ? 'Расход компании' : 'Подотчёт';
        o.items = [
          for (final (nm, pr) in items)
            if (nm.text.trim().isNotEmpty || (parseNum(pr.text) ?? 0) > 0) Item(nm.text.trim(), parseNum(pr.text) ?? 0),
        ];
      } else if (forWho == 'ceo') {
        final ceo = d.firstWith('ceo');
        if (ceo == null) return setState(() => err = 'Нет человека с правами CEO');
        o
          ..type = T.ceo
          ..who = ceo.id
          ..via = me
          ..dir = 'out'
          ..kind = 'Без возврата';
      } else if (own.contains(forWho)) {
        // Человек не из списка: деньги висят на взявшем, пока он не отчитается (как «Не из списка» у менеджера).
        o
          ..pur = 'Подотчёт'
          ..note = ['для: $forWho', if (note.text.trim().isNotEmpty) note.text.trim()].join(' · ');
      } else {
        return setState(() => err = tx('Выберите, для кого, или впишите имя и нажмите галочку'));
      }
    } else {
      if (src == 'left' && _open.isNotEmpty) {
        final x = _open.firstWhere((o) => o.id == left, orElse: () => _open.first);
        final rest = _rest(x);
        if (n > rest + 0.004) return setState(() => err = txf('Больше остатка: осталось {0} {1}', [fmtNum(rest), cl(x.amt.first.c)]));
        setState(() => saving = true);
        try {
          final r = await store.returnLeftover(x, n);
          if (mounted) _done(context, r);
        } catch (e) {
          setState(() {
            saving = false;
            err = saveErr(e);
          });
        }
        return;
      }
      if (src == 'exch') {
        final ex = _exch;
        if (ex.isEmpty) return setState(() => err = 'Нет взятого на обмен');
        final t0 = ex.firstWhere((x) => x.id == xTake, orElse: () => ex.first);
        o
          ..amt = [Amt(t0.amt.first.c == 'USD' ? 'TMT' : 'USD', n)]
          ..src = 'Обмен'
          ..xOf = t0.id;
        setState(() => saving = true);
        try {
          await sendOp(o);
        } catch (e) {
          return setState(() {
            saving = false;
            err = saveErr(e);
          });
        }
        if (mounted) _done(context, o);
        return;
      }
      o.amt = [Amt(cur, n)];
      o.src = src == 'rev' ? 'Выручка' : (src == 'left' ? 'Возврат' : 'Прочее');
      if (src == 'rev') o.dirn = dirn;
    }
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
    if (mounted) _done(context, o);
  }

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
            Expanded(flex: 2, child: TextField(controller: items[i].$2, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], decoration: InputDecoration(hintText: tx('цена')), onChanged: (_) => setState(() {}))),
            IconButton(onPressed: () => setState(() => items.removeAt(i)), icon: Icon(Icons.close, size: 18, color: muted(context)), tooltip: tx('Убрать')),
          ]),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => setState(() => items.add((TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add), label: const Tx('пункт')),
      ),
      if (items.isNotEmpty) Muted(total > 0 ? txf('Покупки {0} из {1}', [fmtNum(sum), fmtNum(total)]) : txf('Покупки {0}', [fmtNum(sum)]), size: 13),
      if (items.isNotEmpty && kind == 'work' && chk == 'now' && total - sum > 0.004)
        ReturnNowRow(left: double.parse((total - sum).toStringAsFixed(2)), cur: cur, on: retNow, onChanged: (v) => setState(() => retNow = v)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = store.data, me = store.me;
    final ceo = d.firstWith('ceo');
    // Утверждённое демо 27.12: только «CEO и семья» и любое имя, вписанное и утверждённое галочкой.
    final whoOpts = [if (ceo != null && ceo.id != me) 'ceo', ...own];
    if (whoOpts.isNotEmpty && !whoOpts.contains(forWho)) forWho = whoOpts.first;
    if (whoOpts.isEmpty) forWho = '';
    final open = _open;
    final f = <Widget>[];
    if (dir == 'take') {
      f.addAll([
        AmountField(a, cur, (v) => setState(() => cur = v)),
        Chips(opts: const ['work', 'other', 'exch'], value: kind, label: (k) => k == 'work' ? tx('Для работы') : (k == 'other' ? 'Для другого' : 'На обмен'), onSel: (v) => setState(() => kind = v)),
      ]);
      if (kind == 'exch') {
        f.addAll([
          const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Висит на вас, пока не вернёте обменянное: «Положил» → «С обмена». Курс сделки посчитается сам', size: 13)),
          const FieldLabel('Контекст'),
          TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('где меняете, по желанию'))),
        ]);
      } else if (kind == 'work') {
        f.addAll([
          Chips(opts: const ['now', 'later'], value: chk, label: (k) => k == 'now' ? tx('Чек сейчас') : tx('Чек потом'), onSel: (v) => setState(() => chk = v)),
          Padding(padding: const EdgeInsets.only(top: 6), child: Muted(chk == 'now' ? 'Сразу расход компании' : 'Висит на вас, пока не отчитаетесь чеком', size: 13)),
          const FieldLabel('Контекст'),
          TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('на что ушли деньги'))),
          ..._items(),
          if (chk == 'now') ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final p = await pickCheck(context);
                if (p != null) setState(() => photo = p);
              },
              icon: const Icon(Icons.receipt_long_outlined, size: 18),
              label: Tx(photo == null ? 'Фото чека' : 'Фото добавлено'),
            ),
            if (photo != null) Padding(padding: const EdgeInsets.only(top: 8), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(photo!), height: 140, width: double.infinity, fit: BoxFit.cover))),
          ],
        ]);
      } else {
        String label(String k) => k == 'ceo' ? 'CEO и семья' : k;
        void approve() {
          final n = forName.text.trim();
          if (n.isEmpty) return setState(() => nameErr = tx('Напишите имя'));
          setState(() {
            if (n.toLowerCase() == tx('CEO и семья').toLowerCase() && ceo != null && ceo.id != me) {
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

        f.addAll([
          if (whoOpts.isNotEmpty) Chips(opts: whoOpts, value: forWho, label: label, onSel: (v) => setState(() => forWho = v)),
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
              child: Muted(forWho == 'ceo' ? 'Без возврата · на вас долга нет' : txf('{0} не из списка: деньги висят на вас, пока не отчитаетесь', [forWho]), size: 13),
            ),
          const FieldLabel('Контекст'),
          TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('по желанию'))),
        ]);
      }
    } else {
      final ex = _exch;
      if (src == 'exch' && ex.isEmpty) src = 'left';
      f.add(Chips(
          opts: [if (ex.isNotEmpty) 'exch', 'left', 'rev', 'oth'],
          value: src,
          label: (k) => k == 'exch' ? tx('С обмена') : (k == 'left' ? 'Остаток с работы' : (k == 'rev' ? 'Выручка' : 'Другое')),
          onSel: (v) => setState(() {
                src = v;
                if (v == 'left' && open.isNotEmpty) _setLeft(open.firstWhere((o) => o.id == left, orElse: () => open.first));
              })));
      if (src == 'exch') {
        final t0 = ex.firstWhere((x) => x.id == xTake, orElse: () => ex.first);
        for (final o in ex) {
          final sel = o.id == t0.id;
          f.add(Padding(
            padding: const EdgeInsets.only(top: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => xTake = o.id),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(border: Border.all(color: sel ? accent(context) : lineC(context)), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Expanded(child: Tx(txf('Взял на обмен {0}', ['${fmtNum(o.amt.first.a.abs())} ${cl(o.amt.first.c)}']))),
                  Muted(when(o.t), size: 13),
                ]),
              ),
            ),
          ));
        }
        final other = t0.amt.first.c == 'USD' ? 'TMT' : 'USD';
        final n = parseNum(a.text) ?? 0;
        final took = t0.amt.first.a.abs();
        final u = t0.amt.first.c == 'USD' ? took : n, z = t0.amt.first.c == 'USD' ? n : took;
        final k = u > 0 && z > 0 ? z / u : null;
        final ref = t0.rk ?? d.rates()['TMT']?.v;
        final p = k == null || ref == null || ref <= 0 ? null : (k - ref) / ref * 100;
        f.addAll([
          const FieldLabel('Сколько получили'),
          TextField(controller: a, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin), decoration: InputDecoration(hintText: '0', suffixText: cl(other))),
          if (k != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Tx(
                p == null ? txf('Курс сделки {0}', [numTxt(double.parse(k.toStringAsFixed(2)))]) : txf('Курс сделки {0} · в терминале {1} ({2}{3} %)', [numTxt(double.parse(k.toStringAsFixed(2))), numTxt(ref!), p >= 0 ? '+' : '−', p.abs().toStringAsFixed(1)]),
                style: TextStyle(fontSize: 13, color: p != null && p.abs() > 1 ? warnC(context) : muted(context)),
              ),
            ),
        ]);
      } else if (src == 'left') {
        if (open.isEmpty) {
          f.add(const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Открытых расходов с остатком нет. Запишется как возврат в сейф.', size: 13)));
          if (d.pstat(me).v.values.any((x) => x.abs() > 0.004))
            f.add(Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                onPressed: () {
                  final root = widget.root;
                  Navigator.pop(context);
                  if (root.mounted) openOpForm(root, type: T.rep, who: me);
                },
                child: const Tx('Отчитаться по подотчёту'),
              ),
            ));
        } else {
          for (final o in open) {
            final sel = (left ?? open.first.id) == o.id;
            final c0 = o.amt.first.c;
            f.add(Padding(
              padding: const EdgeInsets.only(top: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _pickLeft(o),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(border: Border.all(color: sel ? accent(context) : lineC(context)), borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Expanded(child: Tx(o.note.isNotEmpty ? o.note : d.title(o))), Muted(day(o.t), size: 13)]),
                    Muted(txf('взял {0} · по чеку {1} · осталось {2} {3}', [fmtNum(o.amt.first.a.abs()), fmtNum(o.amt.first.a.abs() - d.leftover(o)), fmtNum(_rest(o)), cl(c0)]), size: 13),
                  ]),
                ),
              ),
            ));
          }
        }
      }
      final x = src == 'left' && open.isNotEmpty ? open.firstWhere((o) => o.id == left, orElse: () => open.first) : null;
      if (x != null) {
        f.add(const FieldLabel('Сумма'));
        f.add(TextField(controller: a, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin), decoration: InputDecoration(hintText: '0', suffixText: cl(x.amt.first.c))));
        final rest = _rest(x) - (parseNum(a.text) ?? 0);
        f.add(Padding(padding: const EdgeInsets.only(top: 6), child: Muted(rest.abs() <= 0.004 ? 'После записи · закрыто полностью' : (rest > 0 ? txf('После записи останется {0}', [fmtNum(rest)]) : 'Больше остатка'), size: 13)));
      } else if (src != 'exch') {
        f.add(AmountField(a, cur, (v) => setState(() => cur = v)));
      }
      if (src == 'rev') {
        f.add(const FieldLabel('Направление'));
        f.add(Chips(opts: directions, value: dirn, onSel: (v) => setState(() => dirn = v)));
      }
      f.add(const FieldLabel('Контекст'));
      f.add(TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: tx('по желанию'))));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Tx('Не себе', style: TextStyle(fontSize: 22)),
      Chips(opts: const ['take', 'put'], value: dir, label: (k) => k == 'take' ? tx('Взял') : tx('Положил'), onSel: (v) => setState(() {
            dir = v;
            err = '';
            if (v == 'put' && src == 'left' && open.isNotEmpty) _setLeft(open.firstWhere((o) => o.id == left, orElse: () => open.first));
          })),
      ...f,
      if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(err, style: TextStyle(color: errC(context)))),
      const SizedBox(height: 16),
      FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: saving ? null : _save, child: Tx(saving ? 'Сохраняю…' : 'Записать')),
    ]);
  }
}
