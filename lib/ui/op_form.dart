import '../i18n.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'emp_forms.dart';
import 'lent_pick.dart';
import 'frame.dart';

const _curs = kCurs; // ман, $, ₽, € — листаются в поле суммы; другая валюта — только у старых записей
String _cl(String c) => c == 'Другая' ? 'Другая' : cl(c);

/// Выбор типа операции, потом форма.
/// chooseType — исправление, где ошиблись видом записи или человеком: сначала выбрать вид заново.
Future<void> openOpForm(BuildContext context, {String? type, String? who, Op? draft, Op? fix, String? ceoDir, bool chooseType = false, VoidCallback? back}) async {
  var t = chooseType ? null : (type ?? fix?.type);
  final chose = t == null; // вид выбирают в окне ниже — «Назад» из формы вернёт к выбору
  t ??= await sheet<String>(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tx(chooseType ? 'Какая это была запись' : 'Новая операция', style: const TextStyle(fontSize: 22)),
      const SizedBox(height: 12),
      TileGrid(
        gap: 8,
        minHeight: 64,
        children: [
          for (final e in T.names.entries.where((e) => store.uiRole == 'treasurer' || [T.take, T.put, T.ret, T.rep, T.sal].contains(e.key) || (store.role == 'ceo' && e.key == T.ceo)))
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.pop(c, e.key),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Tx(e.value, style: TextStyle(fontWeight: kMid)),
                Tx(T.hints[e.key]!, style: TextStyle(fontSize: 12, color: muted(c))),
              ]),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerLeft, child: SheetBack(() => Navigator.pop(c))),
    ]),
  );
  if (t == null || !context.mounted) return;
  final tt = t;
  final again = back ?? (chose ? () => openOpForm(context, who: who, draft: draft, fix: fix, ceoDir: ceoDir, chooseType: chooseType) : null);
  await sheet(context, (c) => OpForm(type: tt, who: who, draft: draft, fix: fix, ceoDir: ceoDir, back: again));
}

class OpForm extends StatefulWidget {
  final String type;
  final String? who;
  final Op? draft; // дооформить голосовой черновик
  final Op? fix; // исправить подтверждённую запись (сторно + новая)
  final String? ceoDir; // «Дал» / «Забрал» — с кнопок кассы
  final VoidCallback? back; // «← Назад»: на шаг назад; нет — на главную
  const OpForm({super.key, required this.type, this.who, this.draft, this.fix, this.ceoDir, this.back});
  @override
  State<OpForm> createState() => _OpFormState();
}

class _OpFormState extends State<OpForm> {
  final a = TextEditingController(), r = TextEditingController(), ga = TextEditingController(), ra = TextEditingController();
  final dealer = TextEditingController(), note = TextEditingController(), cx = TextEditingController(), why = TextEditingController();
  late String who = widget.who ?? store.me;
  String c = 'TMT', gc = 'USD', rc = 'TMT';
  final items = <(TextEditingController, TextEditingController)>[];
  String forWho = 'ceo', forPur = 'Личное';
  final forName = TextEditingController();
  String pur = 'Личное', src = 'Выручка', dirn = 'Мойка', dir = 'Дал', kind = '', pay = 'Сейф';
  String month = months[DateTime.now().month - 1];
  bool ceoDebt = false;
  final lp = LentPick(); // «Откуда деньги» (сборка 42)
  bool get _canLent => widget.fix == null && (widget.type == T.take || (widget.type == T.sal && pay == 'Сейф') || (widget.type == T.ceo && dir == 'Забрал'));
  DateTime due = DateTime.now().add(const Duration(days: 7));
  DateTime at = DateTime.now();
  bool atEdited = false;
  String? photo;
  String err = '';
  bool saving = false, retNow = false; // retNow — «Вернули сразу» остаток расхода

  @override
  void initState() {
    super.initState();
    kind = widget.type == T.ceo ? 'Вклад' : 'Зарплата';
    a.addListener(() {
      if (mounted && items.isNotEmpty) setState(() {});
    });
    final d = widget.draft;
    for (final it in d?.items ?? <Item>[]) {
      items.add((TextEditingController(text: it.n), TextEditingController(text: numIn(it.a))));
    }
    if (d != null && d.amt.isNotEmpty) {
      a.text = fmtNum(d.amt[0].a.abs()).replaceAll('\u00A0', '');
      c = d.amt[0].c;
      at = DateTime.fromMillisecondsSinceEpoch(d.t);
    }
    final f = widget.fix;
    if (f != null) _prefill(f);
    if (widget.ceoDir != null) dir = widget.ceoDir!;
    for (final x in [a, r, ga, ra, cx, why]) {
      x.addListener(() => setState(() {}));
    }
  }

  String cur(String v) => v == 'Другая' ? cx.text.trim().toUpperCase() : v;

  /// Исправление: всё как в исходной записи.
  void _prefill(Op f) {
    String setCur(String code) {
      if (_curs.contains(code)) return code;
      cx.text = code;
      return 'Другая';
    }

    String txt(double v) => numIn(v.abs());
    final main = f.type == T.rep ? f.spent : (f.type == T.sal && f.pay == 'ceo' ? f.pa : (f.amt.isNotEmpty ? f.amt.first : null));
    if (main != null) {
      a.text = txt(main.a);
      c = setCur(main.c);
    }
    who = f.who;
    // Записали как движение CEO «через» человека, а на деле брал он сам: исправляем на него.
    if (f.type == T.ceo && widget.type != T.ceo && f.via != null) who = f.via!;
    if (f.type == T.take && f.via != null && f.via != f.who) {
      who = f.via!;
      pur = 'Для другого';
      forWho = f.who;
      forPur = f.pur ?? 'Личное';
    } else if (f.pur != null) {
      pur = f.pur!;
    }
    if (f.due != null) due = DateTime.fromMillisecondsSinceEpoch(f.due!);
    if (f.src != null) src = f.src!;
    if (f.dirn != null) dirn = f.dirn!;
    if (f.dealer != null) dealer.text = f.dealer!;
    if (f.dir != null) dir = f.dir == 'in' ? 'Дал' : 'Забрал';
    if (f.kind != null) kind = f.kind!;
    if (f.month != null) month = f.month!;
    pay = f.pay == 'ceo' ? 'CEO лично' : 'Сейф';
    ceoDebt = f.ceoDebt;
    note.text = f.note;
    if (f.type == T.rep && f.amt.isNotEmpty) r.text = txt(f.amt.first.a);
    if (f.type == T.exch && f.amt.length >= 2) {
      ga.text = txt(f.amt[0].a);
      gc = setCur(f.amt[0].c);
      ra.text = txt(f.amt[1].a);
      rc = setCur(f.amt[1].c);
    }
    items
      ..clear()
      ..addAll([for (final it in f.items) (TextEditingController(text: it.n), TextEditingController(text: numIn(it.a)))]);
    at = DateTime.fromMillisecondsSinceEpoch(f.t);
    atEdited = true;
  }

  Widget _who() {
    final ps = store.data.ranked(store.data.people.where((p) => p.st == 'on'));
    if (store.uiRole != 'treasurer' || ps.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const FieldLabel('Кто'), Tx(store.data.nm(who), style: const TextStyle(fontSize: 17))]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const FieldLabel('Кто'),
      DropdownButtonFormField<String>(
        initialValue: ps.any((p) => p.id == who) ? who : ps.first.id,
        items: [for (final p in ps) DropdownMenuItem(value: p.id, child: Tx(p.n))],
        onChanged: (v) => setState(() => who = v ?? who),
        decoration: const InputDecoration(),
      ),
    ]);
  }

  Widget _amount(TextEditingController ctl, String curVal, ValueChanged<String> onCur, String label) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FieldLabel(label),
        MoneyField(ctl, curVal, (v) => setState(() => onCur(v)), curs: [..._curs, if (!_curs.contains(curVal)) curVal], label: _cl),
        if (curVal == 'Другая')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: cx,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(hintText: tx('Код валюты, например EUR')),
            ),
          ),
      ]);

  Widget _note([String label = 'Комментарий', String hint = 'Пара слов контекста']) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FieldLabel(label),
        TextField(controller: note, decoration: InputDecoration(hintText: hint), textCapitalization: TextCapitalization.sentences),
      ]);

  Future<void> _pickDue() async {
    final d = await showDatePicker(
      context: context,
      initialDate: due,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (d != null) setState(() => due = d);
  }

  Future<void> _pickAt() async {
    final d = await showDatePicker(
      context: context,
      initialDate: at,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );
    if (d == null || !mounted) return;
    final tm = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(at));
    if (!mounted) return;
    setState(() {
      at = DateTime(d.year, d.month, d.day, tm?.hour ?? at.hour, tm?.minute ?? at.minute);
      atEdited = true;
    });
  }

  Future<void> _pickPhoto() async {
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
    if (src == null) return;
    try {
      // Чек сжимается до ~100–150 КБ: текст читается, сервер не забивается.
      final f = await ImagePicker().pickImage(source: src, imageQuality: 60, maxWidth: 1280, maxHeight: 1280);
      if (f != null) setState(() => photo = f.path);
    } catch (_) {
      setState(() => err = 'Не удалось получить фото');
    }
  }

  Future<void> _save() async {
    final n = parseNum(a.text) ?? 0;
    final cc = cur(c);
    final t = atEdited ? at.millisecondsSinceEpoch : now();
    final type = widget.type;
    void fail(String m) => setState(() => err = m);
    final fx = widget.fix;
    if (fx != null && why.text.trim().isEmpty) return fail('Напишите причину исправления');
    if (type != T.exch) {
      if (n <= 0) return fail('Введите сумму');
      if (cc.isEmpty) return fail('Укажите код валюты');
    }
    final o = Op(id: store.newId(), t: t, by: store.me, who: who, type: type, note: note.text.trim());
    switch (type) {
      case T.take:
        o.amt = [Amt(cc, -n)];
        o.pur = pur;
        if (pur == 'Для другого') {
          // Взял для другого: на ком числится — решает получатель.
          final nm = forName.text.trim();
          final taker = who;
          o.via = taker;
          if (forWho == 'ceo') {
            final ceo = store.data.firstWith('ceo');
            if (ceo == null) return fail('Нет человека с правами CEO');
            o
              ..type = T.ceo
              ..who = ceo.id
              ..dir = 'out'
              ..kind = 'Без возврата'
              ..pur = null
              ..note = [if (nm.isNotEmpty) 'кому: $nm', if (note.text.trim().isNotEmpty) note.text.trim()].join(' · ');
          } else if (forWho == 'other') {
            if (nm.isEmpty) return fail('Напишите, для кого');
            o
              ..who = taker
              ..via = null
              ..pur = 'Подотчёт'
              ..note = ['для: $nm', if (note.text.trim().isNotEmpty) note.text.trim()].join(' · ');
          } else {
            o
              ..who = forWho
              ..pur = forPur
              ..note = [if (nm.isNotEmpty) nm, if (note.text.trim().isNotEmpty) note.text.trim()].join(' · ');
            if (forPur == 'Личное') o.due = DateTime(due.year, due.month, due.day, 23, 59).millisecondsSinceEpoch;
          }
        } else if (pur == 'Личное') {
          o.due = DateTime(due.year, due.month, due.day, 23, 59).millisecondsSinceEpoch;
        }
        break;
      case T.put:
        o.amt = [Amt(cc, n)];
        o.src = src;
        if (src == 'Выручка') o.dirn = dirn;
        break;
      case T.ret:
        o.amt = [Amt(cc, n)];
        break;
      case T.rep:
        if (photo == null && fx == null) return fail('Для отчёта нужно фото чека');
        o.spent = Amt(cc, n);
        final back = parseNum(r.text) ?? 0;
        if (back > 0) o.amt = [Amt(cc, back)];
        break;
      case T.exch:
        final g = parseNum(ga.text) ?? 0, rr = parseNum(ra.text) ?? 0;
        final gcc = cur(gc), rcc = cur(rc);
        if (g <= 0 || rr <= 0) return fail('Введите обе суммы');
        if (gcc.isEmpty || rcc.isEmpty) return fail('Укажите код валюты');
        if (gcc == rcc) return fail('Валюты должны отличаться');
        o.amt = [Amt(gcc, -g), Amt(rcc, rr)];
        o.dealer = dealer.text.trim().isEmpty ? 'без имени' : dealer.text.trim();
        o.who = store.me;
        break;
      case T.xfer:
        o.who = kOtherSafe;
        o.amt = [Amt(cc, n)];
        break;
      case T.ceo:
        final ceo = store.data.firstWith('ceo');
        if (store.isTreasurer && ceo == null) return fail('Нет человека с правами CEO');
        o.who = store.isTreasurer && !store.selfSpace ? ceo!.id : store.me;
        o.dir = dir == 'Дал' ? 'in' : 'out';
        o.kind = kind;
        o.amt = [Amt(cc, o.dir == 'in' ? n : -n)];
        break;
      case T.sal:
        o.kind = kind;
        o.month = month;
        o.pay = pay == 'CEO лично' ? 'ceo' : 'safe';
        if (o.pay == 'safe') {
          o.amt = [Amt(cc, -n)];
        } else {
          o.pa = Amt(cc, n);
          o.ceoDebt = ceoDebt;
        }
        break;
    }
    final tr = store.isTreasurer;
    o.st = tr ? (o.who == store.me ? 'self' : 'ok') : 'pend';
    final ts = now();
    if (type == T.xfer) o.log.add([ts, '$kOtherSafeName: отдала']);
    if (fx != null) {
      if (o.type == T.ceo && fx.type == T.ceo && o.who == fx.who && fx.via != null) {
        o
          ..via = fx.via
          ..ack = fx.ack;
      }
      o.log.add([ts, 'Исправление записал: ${store.myName} — ${why.text.trim()}']);
    } else {
      o.log.add([ts, 'Записал: ${store.myName}${atEdited ? ' (время операции указано вручную)' : ''}']);
    }
    if (tr) {
      o.log.add([ts, o.st == 'self' ? 'Самоподтверждение' : (type == T.xfer ? '${store.myName}: получил' : 'Подтвердил: ${store.myName}')]);
    } else {
      o.log.add([ts, 'Отправлено на подтверждение']);
    }
    o.items = [
      for (final (n, a) in items)
        if (n.text.trim().isNotEmpty || (parseNum(a.text) ?? 0) > 0) Item(n.text.trim(), parseNum(a.text) ?? 0),
    ];
    if (_canLent && lp.apply(o, setState) != null) return;
    if (fx == null && widget.draft == null && context.mounted && !await minusGuard(context, o)) return;
    setState(() => saving = true);
    try {
      if (fx != null) {
        await store.fixDone(fx, o, why.text.trim(), photoTmp: photo);
      } else if (widget.draft != null) {
        await store.completeDraft(widget.draft!, o, photoTmp: photo);
      } else {
        final ex = _salExcess();
        if (ex != null && ex > 0.004 && o.amt.isNotEmpty) {
          // ЗП сверх оклада: разница — личный долг, входит в лимит.
          final n = o.amt.first.a.abs(), cc0 = o.amt.first.c;
          final part = double.parse((n - ex).toStringAsFixed(2));
          final debt = Op(
            id: '${store.newId()}d',
            t: o.t,
            by: o.by,
            who: o.who,
            type: T.take,
            pur: 'Личное',
            amt: [Amt(cc0, -double.parse(ex.toStringAsFixed(2)))],
            note: 'ЗП сверх оклада · ${o.month ?? ''}',
            st: o.st,
            salOf: part > 0.004 ? o.id : null,
            log: [...o.log, [ts, 'Сверх оклада — личный долг']],
          );
          if (o.lent) {
            debt
              ..cl = o.cl
              ..lentBy = o.lentBy
              ..lender = o.lender; // займ у коллеги: и часть сверх оклада тоже не из сейфа
          }
          if (part > 0.004) {
            o.amt = [Amt(cc0, -part)];
            await store.addOp(o, photoTmp: photo);
            await store.addOp(debt);
          } else {
            await store.addOp(debt, photoTmp: photo);
          }
        } else {
          await store.addOp(o, photoTmp: photo);
          // «Вернули сразу»: остаток вернули вместе со списком покупок
          if (retNow && o.type == T.take && o.pur == 'Расход компании') {
            final l = store.data.leftover(o);
            if (l > 0.004) await store.returnLeftover(o, double.parse(l.toStringAsFixed(2)));
          }
        }
      }
    } catch (e) {
      setState(() {
        saving = false;
        err = saveErr(e);
      });
      return;
    }
    if (!mounted) return;
    final m = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    m.showSnackBar(SnackBar(content: Tx(o.st == 'fixwait' ? 'Исправление ждёт «да» CEO' : (o.st == 'pend' ? 'Заявка отправлена на подтверждение' : (fx != null ? 'Исправлено' : 'Записано'))), behavior: SnackBarBehavior.floating));
  }

  /// Оклад: (оклад, уже взято за месяц, осталось в валюте операции). null — оклад не задан.
  (Amt, double?, double?)? _salState() {
    if (widget.type != T.sal || pay != 'Сейф') return null;
    final d = store.data;
    final sal = d.person(who)?.sal;
    if (sal == null) return null;
    final taken = d.salTaken(who, d.salKeyFor(now(), month), sal.c);
    if (taken == null) return (sal, null, null);
    final rest = sal.a - taken;
    return (sal, taken, d.conv(rest < 0 ? 0 : rest, sal.c, cur(c)));
  }

  /// Сколько из этой ЗП сверх оклада, в валюте операции.
  double? _salExcess() {
    if (widget.type != T.sal || pay != 'Сейф' || widget.fix != null || widget.draft != null) return null;
    final st = _salState();
    final n = parseNum(a.text) ?? 0;
    if (st == null || st.$3 == null || n <= 0) return null;
    final ex = n - st.$3!;
    return ex > 0.004 ? ex : null;
  }

  List<Widget> _salHint() {
    if (pay != 'Сейф') return [];
    final st = _salState();
    if (st == null) {
      return [Padding(padding: const EdgeInsets.only(top: 6), child: Tx('Оклад не задан: ЗП не сверяется с окладом. Оклад задаёт CEO в «Лимитах».', style: TextStyle(color: warnC(context), fontSize: 13)))];
    }
    final (sal, taken, rest) = st;
    if (taken == null) return [Muted(txf('Оклад {0} {1}. Нет курса, чтобы сверить с окладом.', [fmtNum(sal.a), cl(sal.c)]), size: 13)];
    final out = <Widget>[Muted(txf('Оклад {0} {1}: за {2} уже взято {3}, осталось {4}', [fmtNum(sal.a), cl(sal.c), tx(month).toLowerCase(), fmtNum(taken), fmtNum(sal.a - taken < 0 ? 0 : sal.a - taken)]), size: 13)];
    final ex = _salExcess();
    if (ex != null) {
      out.add(Tx(txf('Сверх оклада {0} {1} запишется как личный долг и войдёт в лимит.', [fmtNum(ex), cl(cur(c))]), style: TextStyle(color: warnC(context), fontSize: 13)));
      final p = store.data.person(who);
      final l = p?.limUsd;
      final k = store.data.rates()[cur(c)];
      if (l != null && k != null) {
        final after = store.data.heldUsd(who) + ex / k.v;
        if (after > l + 0.5) {
          out.add(Tx(txf('Сверх лимита: у {0} лимит {1}, с этой суммой будет ≈ {2}. Нужно согласие финансового менеджера.', [p!.n, money(l, 'USD'), money(after.roundToDouble(), 'USD')]), style: TextStyle(color: errC(context), fontSize: 13)));
        }
      }
    }
    return out;
  }

  String? _limitWarn() {
    if (widget.type != T.take || pur == 'Для другого') return null;
    final d = store.data;
    final p = d.person(who);
    final l = p?.limUsd;
    final n = parseNum(a.text) ?? 0;
    final k = d.rates()[cur(c)];
    if (l == null || n <= 0 || k == null) return null;
    final after = d.heldUsd(who) + n / k.v;
    if (after <= l + 0.5) return null;
    return txf('Сверх лимита: у {0} лимит {1}, с этой суммой будет ≈ {2}. Нужно согласие финансового менеджера.', [p!.n, money(l, 'USD'), money(after.roundToDouble(), 'USD')]);
  }

  /// «Контекст»: что купили и почём — сколько угодно пунктов, итог и остаток.
  List<Widget> _items(double total, String cur) {
    var sum = 0.0;
    for (final (_, a) in items) {
      sum += parseNum(a.text) ?? 0;
    }
    final left = total - sum;
    return [
      const FieldLabel('Контекст: что купили (необязательно)'),
      for (var i = 0; i < items.length; i++)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Expanded(flex: 3, child: TextField(controller: items[i].$1, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: txf('Пункт {0}', [i + 1])), onChanged: (_) => setState(() {}))),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: TextField(controller: items[i].$2, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], decoration: InputDecoration(hintText: tx('цена'), suffixText: cl(cur)), onChanged: (_) => setState(() {}))),
            IconButton(onPressed: () => setState(() => items.removeAt(i)), icon: const Icon(Icons.close), tooltip: tx('Убрать')),
          ]),
        ),
      TextButton.icon(onPressed: () => setState(() => items.add((TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add), label: const Tx('пункт')),
      if (items.isNotEmpty)
        Muted(
          total > 0
              ? txf('Расписано {0} из {1} {2}{3}', [fmtNum(sum), fmtNum(total), cl(cur), left.abs() > 0.004 ? ' · ${left > 0 ? tx(tx('остаток')) : tx(tx('больше суммы на'))} ${fmtNum(left.abs())}' : tx(' · всё сходится')])
              : txf('Итого по пунктам: {0} {1}', [fmtNum(sum), cl(cur)]),
          size: 13,
        ),
      if (items.isNotEmpty && pur == 'Расход компании' && widget.fix == null && total > 0 && left > 0.004) ReturnNowRow(left: left, cur: cur, on: retNow, onChanged: (v) => setState(() => retNow = v)),
    ];
  }

  /// «Для другого»: CEO (или его семья), сотрудник из списка, человек не из списка.
  List<Widget> _forOther() {
    final d = store.data;
    final ceo = d.firstWith('ceo');
    final emps = d.ranked(d.people.where((p) => p.st == 'on' && p.id != who && p.rights != 'ceo'));
    final opts = [if (ceo != null && ceo.id != who) 'ceo', for (final p in emps) p.id, 'other'];
    if (!opts.contains(forWho)) forWho = opts.first;
    String label(String k) => k == 'ceo' ? txf('CEO ({0}) или семья', [ceo?.n ?? '']) : k == 'other' ? 'Не из списка' : d.nm(k);
    return [
      const FieldLabel('Для кого'),
      Chips(opts: opts, value: forWho, label: label, onSel: (v) => setState(() => forWho = v)),
      if (forWho == 'ceo') const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Запишется как движение CEO «забрал». Долга на вас не будет.', size: 13)),
      if (forWho != 'ceo' && forWho != 'other') ...[
        Chips(opts: const ['Личное', 'Подотчёт'], value: forPur, label: (k) => k == 'Личное' ? tx('В долг') : tx('Подотчёт'), onSel: (v) => setState(() => forPur = v)),
        Padding(padding: const EdgeInsets.only(top: 8), child: Muted(txf('Долг ляжет на {0}, когда он подтвердит «получил». До этого числится на вас.', [d.nm(forWho)]), size: 13)),
      ],
      if (forWho == 'other') const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Числится на вас как подотчёт, пока не отчитаетесь чеком.', size: 13)),
      FieldLabel(forWho == 'other' ? 'Для кого именно' : 'Кому именно (необязательно)'),
      TextField(controller: forName, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: forWho == 'ceo' ? tx('Например: супруге') : tx('Имя или пара слов'))),
    ];
  }

  String? _rate() {
    final g = parseNum(ga.text) ?? 0, rr = parseNum(ra.text) ?? 0;
    if (g <= 0 || rr <= 0 || cur(gc) == cur(rc)) return null;
    return txf('Курс: {0}', [rateTxt(Amt(cur(gc), -g), Amt(cur(rc), rr))]);
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final f = <Widget>[];
    switch (type) {
      case T.take:
        f.addAll([
          _who(),
          _amount(a, c, (v) => c = v, 'Сумма'),
          if (_limitWarn() != null) Padding(padding: const EdgeInsets.only(top: 8), child: Tx(_limitWarn()!, style: TextStyle(color: warnC(context)))),
          const FieldLabel('Цель'),
          Chips(opts: purposes, value: pur, onSel: (v) => setState(() => pur = v)),
          if (pur == 'Для другого') ..._forOther(),
          if (pur == 'Подотчёт' || pur == 'Расход компании' || (pur == 'Для другого' && forWho == 'other')) ..._items(parseNum(a.text) ?? 0, cur(c)),
          _note(pur == 'Для другого' ? 'Комментарий' : 'На что', pur == 'Для другого' ? 'Пара слов, если нужно' : 'Например: закупка химии для мойки'),
          if (pur == 'Личное' || (pur == 'Для другого' && forWho != 'ceo' && forWho != 'other' && forPur == 'Личное')) ...[
            const FieldLabel('Вернуть до'),
            OutlinedButton(onPressed: _pickDue, child: Tx('${due.day}.${two(due.month)}.${due.year}')),
          ],
          if (pur == 'Подотчёт') const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Потом нужен отчёт: сколько потратил по чеку и сколько вернул.')),
          if (_canLent) ...lp.build(context, setState, who: who, cur: c),
        ]);
        break;
      case T.put:
        f.addAll([
          _who(),
          _amount(a, c, (v) => c = v, 'Сумма'),
          const FieldLabel('Источник'),
          Chips(opts: const ['Выручка', 'Возврат', 'Прочее'], value: src, onSel: (v) => setState(() => src = v)),
          if (src == 'Выручка') ...[
            const FieldLabel('Направление'),
            Chips(opts: directions, value: dirn, onSel: (v) => setState(() => dirn = v)),
          ],
          _note(),
        ]);
        break;
      case T.ret:
        f.addAll([_who(), _amount(a, c, (v) => c = v, 'Сколько вернул'), _note()]);
        break;
      case T.rep:
        f.addAll([
          _who(),
          _amount(a, c, (v) => c = v, 'Потратил по чеку'),
          ..._items(parseNum(a.text) ?? 0, cur(c)),
          const FieldLabel('Вернул остаток в сейф, в той же валюте'),
          TextField(controller: r, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin), decoration: const InputDecoration(hintText: '0')),
          const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Без фото чека отчёт не сохранится.')),
          _note(),
        ]);
        break;
      case T.exch:
        f.addAll([
          _amount(ga, gc, (v) => gc = v, 'Отдали'),
          _amount(ra, rc, (v) => rc = v, 'Получили'),
          if (_rate() != null) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(_rate()!, style: TextStyle(color: muted(context)))),
          const FieldLabel('У кого меняли'),
          Autocomplete<String>(
            optionsBuilder: (v) => store.data.dealers().where((d) => d.toLowerCase().contains(v.text.toLowerCase())),
            onSelected: (v) => dealer.text = v,
            fieldViewBuilder: (c, ctl, fn, onSub) => TextField(
              controller: ctl,
              focusNode: fn,
              onChanged: (v) => dealer.text = v,
              decoration: InputDecoration(hintText: tx('Имя доллариста')),
              textCapitalization: TextCapitalization.words,
            ),
          ),
          _note(),
        ]);
        break;
      case T.xfer:
        f.addAll([
          _amount(a, c, (v) => c = v, 'Сколько принял из другой кассы'),
          _note(),
        ]);
        break;
      case T.ceo:
        f.addAll([
          FieldLabel(store.isTreasurer && !store.selfSpace ? 'CEO: ${store.data.firstWith('ceo')?.n ?? tx(tx('не назначен'))}' : 'Движение'),
          Chips(opts: const ['Дал', 'Забрал'], value: dir, onSel: (v) => setState(() {
                dir = v;
                kind = v == 'Дал' ? 'Вклад' : 'Без возврата';
              })),
          const FieldLabel('Вид'),
          Chips(opts: dir == 'Дал' ? const ['Вклад', 'Инвестиция', 'Долг'] : const ['Без возврата', 'Возврат долга'], value: kind, onSel: (v) => setState(() => kind = v)),
          _amount(a, c, (v) => c = v, 'Сумма'),
          if (_canLent) ...lp.build(context, setState, who: who, cur: c),
          _note(),
        ]);
        break;
      case T.sal:
        f.addAll([
          _who(),
          const FieldLabel('Что'),
          Chips(opts: const ['Зарплата', 'Аванс'], value: kind, onSel: (v) => setState(() => kind = v)),
          const FieldLabel('За месяц'),
          DropdownButtonFormField<String>(
            initialValue: month,
            items: [for (final m in months) DropdownMenuItem(value: m, child: Tx(m))],
            onChanged: (v) => setState(() => month = v ?? month),
          ),
          if (store.uiRole == 'treasurer') ...[
            const FieldLabel('Кто выдал'),
            Chips(opts: const ['Сейф', 'CEO лично'], value: pay, onSel: (v) => setState(() => pay = v)),
          ],
          if (pay == 'CEO лично') ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: ceoDebt,
              onChanged: (v) => setState(() => ceoDebt = v ?? false),
              title: const Tx('Это долг компании перед CEO'),
            ),
            const Muted('Без галочки считается вкладом CEO. Остаток сейфа не меняется.'),
          ],
          _amount(a, c, (v) => c = v, 'Сумма'),
          ..._salHint(),
          if (_canLent) ...lp.build(context, setState, who: who, cur: c),
          _note(),
        ]);
        break;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tx(widget.fix != null ? txf('Исправить: {0}', [T.titles[type] ?? type]) : (T.titles[type] ?? type), style: const TextStyle(fontSize: 22)),
      if (widget.fix != null) ...[
        Muted(store.data.inReport(widget.fix!.t)
            ? 'Запись уже в отчёте CEO: исправление вступит после его «да». Исходная останется в журнале с пометкой «исправлено».'
            : 'Исходная запись останется в журнале с пометкой «исправлено». В журнал уйдут сторно и новая запись.', size: 13),
        const FieldLabel('Причина исправления'),
        TextField(controller: why, decoration: InputDecoration(hintText: tx('Например: ошибся в сумме'))),
      ],
      if (widget.draft != null) const Muted('Дооформить черновик: добавьте цель, чек и пару слов. Сумму можно поправить.'),
      ...f,
      const FieldLabel('Когда'),
      OutlinedButton.icon(
        onPressed: _pickAt,
        icon: const Icon(Icons.schedule, size: 18),
        label: Tx(atEdited ? '${at.day}.${two(at.month)}.${at.year} ${two(at.hour)}:${two(at.minute)}' : 'Сейчас · изменить, если запись с бумажки'),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _pickPhoto,
            icon: const Icon(Icons.receipt_long_outlined, size: 18),
            label: Tx(photo == null ? 'Фото чека' : 'Фото добавлено'),
          ),
        ),
      ]),
      if (photo != null) ...[
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(photo!), height: 180, width: double.infinity, fit: BoxFit.cover)),
      ],
      if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Tx(err, style: TextStyle(color: errC(context)))),
      const SizedBox(height: 16),
      Row(children: [
        SheetBack(() {
          final again = widget.back;
          Navigator.pop(context);
          again?.call();
        }),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: saving ? null : _save,
            child: Tx(saving ? 'Сохраняю…' : (widget.fix != null ? 'Записать исправление' : 'Записать')),
          ),
        ),
      ]),
    ]);
  }
}
