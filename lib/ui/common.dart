import '../i18n.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../store.dart';
import 'frame.dart';
import 'op_form.dart';
import 'roles.dart';

Color muted(BuildContext c) => Theme.of(c).colorScheme.onSurface.withValues(alpha: 0.6);
Color lineC(BuildContext c) => Theme.of(c).colorScheme.onSurface.withValues(alpha: 0.12);
Color accent(BuildContext c) => Theme.of(c).colorScheme.primary;
/// Доллары по факту и цифра курса — зелёные (исключение из правила цвета).
Color factGreen(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? const Color(0xFF5CC98B) : const Color(0xFF1F9A5B);
/// Расчётная сумма — оранжевая: оценка, не факт (исключение из правила цвета).
Color estOrange(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? const Color(0xFFF0A050) : const Color(0xFFD06A12);
Color errC(BuildContext c) => Theme.of(c).colorScheme.error;
Color warnC(BuildContext c) =>
    Theme.of(c).brightness == Brightness.dark ? const Color(0xFFE2B65C) : const Color(0xFFA86A12);

const _mon = ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'];
String two(int n) => n.toString().padLeft(2, '0');
DateTime dt(int t) => DateTime.fromMillisecondsSinceEpoch(t);
String hm(int t) => '${two(dt(t).hour)}:${two(dt(t).minute)}';
String day(int t) => '${dt(t).day} ${tx(_mon[dt(t).month - 1])}';
bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
String when(int t) {
  final n = DateTime.now();
  if (sameDay(dt(t), n)) return txf('сегодня {0}', [hm(t)]);
  if (sameDay(dt(t), n.subtract(const Duration(days: 1)))) return txf('вчера {0}', [hm(t)]);
  return '${day(t)} ${hm(t)}';
}

String dayLabel(int t) {
  final n = DateTime.now();
  if (sameDay(dt(t), n)) return 'Сегодня';
  if (sameDay(dt(t), n.subtract(const Duration(days: 1)))) return 'Вчера';
  return day(t);
}

int now() => DateTime.now().millisecondsSinceEpoch;

void toast(BuildContext c, String m) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Tx(m), behavior: SnackBarBehavior.floating));
}

class H2 extends StatelessWidget {
  final String text;
  const H2(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 8),
        child: Tx(text, style: TextStyle(color: muted(context), fontSize: 15, fontWeight: kMid)),
      );
}

class H1 extends StatelessWidget {
  final String text;
  const H1(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 12),
        child: Tx(text, style: TextStyle(fontSize: 28, fontWeight: kThin, height: 1.1)),
      );
}

class Muted extends StatelessWidget {
  final String text;
  final double size;
  const Muted(this.text, {super.key, this.size = 14});
  @override
  Widget build(BuildContext context) => Tx(text, style: TextStyle(color: muted(context), fontSize: size));
}

/// Строка списка с линией снизу.
class LineRow extends StatelessWidget {
  final Widget left;
  final Widget? right;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  const LineRow({super.key, required this.left, this.right, this.onTap, this.onDoubleTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        onDoubleTap: onDoubleTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lineC(context)))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(child: left),
            if (right != null) ...[const SizedBox(width: 12), right!],
          ]),
        ),
      );
}

class TwoLine extends StatelessWidget {
  final String title;
  final String? sub;
  const TwoLine(this.title, [this.sub, Key? key]) : super(key: key);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tx(title, style: TextStyle(fontSize: 15, fontWeight: kMid, height: 1.35)),
        if (sub != null && sub!.isNotEmpty) Tx(sub!, style: TextStyle(color: muted(context), fontSize: 13)),
      ]);
}

List<Widget> amtTexts(BuildContext c, Op o, {double size = 15}) {
  final s = TextStyle(fontSize: size, fontWeight: size > 20 ? kThin : FontWeight.w400);
  if (o.amt.isNotEmpty) {
    return o.amt
        .map((x) => Tx(money(x.a, x.c, sign: true), style: s))
        .toList();
  }
  if (o.spent != null) return [Tx(txf('чек {0}', [money(o.spent!.a, o.spent!.c)]), style: s)];
  if (o.pa != null) return [Tx(txf('{0} мимо сейфа', [money(o.pa!.a, o.pa!.c)]), style: s)];
  return [];
}

Widget statusDot(BuildContext c, String text, Color color) => Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 5),
      Tx(text, style: TextStyle(color: color, fontSize: 13)),
    ]);

Widget opStatus(BuildContext c, Op o) {
  // Правило цвета: обычные статусы серые; жёлтым — только то, что требует действия.
  final color = o.st == 'query' || o.st == 'fixwait' ? warnC(c) : muted(c);
  final fixed = o.fixedBy != null && store.data.voided(o);
  return statusDot(c, fixed ? 'исправлено' : (statusNames[o.st] ?? o.st), color);
}

class OpTile extends StatelessWidget {
  final Op o;
  const OpTile(this.o, {super.key});
  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final cancelled = !o.active || store.data.voided(o);
    return Opacity(
      opacity: cancelled ? 0.55 : 1,
      child: LineRow(
        onTap: () => showOpSheet(context, o),
        left: TwoLine(d.title(o), '${when(o.t)}${o.note.isNotEmpty ? ' · ${o.note}' : ''}'),
        right: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (linksOf(o).isNotEmpty) LinkIcon(o),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: amtTexts(context, o)),
          ]),
          opStatus(context, o),
          if (store.sync.photosUp.contains(o.id)) statusDot(context, 'фото не отправлено', warnC(context)),
        ]),
      ),
    );
  }
}

class Chips extends StatelessWidget {
  final List<String> opts;
  final String value;
  final ValueChanged<String> onSel;
  final String Function(String)? label;
  const Chips({super.key, required this.opts, required this.value, required this.onSel, this.label});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in opts)
            ChoiceChip(
              label: Tx(label?.call(o) ?? o),
              selected: o == value,
              showCheckmark: false,
              onSelected: (_) => onSel(o),
            ),
        ]),
      );
}

class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
        child: Tx(text, style: TextStyle(color: muted(context), fontSize: 13)),
      );
}

Future<T?> sheet<T>(BuildContext context, Widget Function(BuildContext) b) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), child: b(c)),
      ),
    );

class KV extends StatelessWidget {
  final String k;
  final String v;
  const KV(this.k, this.v, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 120, child: Tx(k, style: TextStyle(color: muted(context), fontSize: 15))),
          Expanded(child: Tx(v, style: const TextStyle(fontSize: 15))),
        ]),
      );
}

void showOpSheet(BuildContext context, Op o) {
  final d = store.data;
  sheet(context, (c) {
    final photo = o.photo != null && File(o.photo!).existsSync() ? File(o.photo!) : null;
    final remote = o.photo != null && photo == null && store.loggedIn;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tx(d.title(o), style: const TextStyle(fontSize: 22, height: 1.2)),
      const SizedBox(height: 6),
      opStatus(c, o),
      const SizedBox(height: 8),
      ...amtTexts(c, o, size: 30),
      const SizedBox(height: 10),
      KV('Кто', d.whoName(o)),
      KV('Записал', d.nm(o.by)),
      if (o.dep != null) KV('Замещал', d.nm(o.dep!)),
      ..._fixInfo(c, context, o),
      for (final l in linksOf(o))
        LineRow(
          onTap: () {
            Navigator.pop(c);
            showOpSheet(context, l.$1);
          },
          left: Row(children: [
            Icon(Icons.subdirectory_arrow_right, size: 18, color: muted(c)),
            const SizedBox(width: 8),
            Expanded(child: Tx(l.$2, style: const TextStyle(fontSize: 14))),
          ]),
          right: Icon(Icons.chevron_right, color: muted(c)),
        ),
      if (o.items.isNotEmpty) ...[
        const H2('Контекст'),
        for (final it in o.items) KV(it.n.isEmpty ? '—' : it.n, fmtNum(it.a)),
        Builder(builder: (c) {
          final sum = o.items.fold(0.0, (s, it) => s + it.a);
          final base = (o.spent ?? (o.amt.isNotEmpty ? o.amt.first : null));
          final tot = base == null ? 0.0 : base.a.abs();
          return Muted(txf('Итого {0}{1}', [fmtNum(sum), tot > 0 ? txf(' из {0} {1}', [fmtNum(tot), cl(base!.c)]) : '']), size: 13);
        }),
        ..._leftoverInfo(c, context, o),
      ],
      ..._salInfo(o),
      ..._exchInfo(context, o),
      if (o.via != null && o.via != o.who) KV('Взял', '${d.nm(o.via!)}${o.waitAck ? tx(tx(tx(' · ждёт «получил»'))) : (o.ack ? tx(tx(tx(' · получатель подтвердил'))) : '')}'),
      KV('Когда', when(o.t)),
      if (o.note.isNotEmpty) KV('Комментарий', o.note),
      if (o.due != null) KV('Вернуть до', day(o.due!)),
      if (o.spent != null) KV('Потратил', txf('{0} по чеку', [money(o.spent!.a, o.spent!.c)])),
      if (o.pa != null) KV('Выдано', txf('{0} лично CEO, {1}', [money(o.pa!.a, o.pa!.c), o.ceoDebt ? tx('в долг') : tx('как вклад')])),
      if (o.dealer != null) KV('Долларист', o.dealer!),
      if (o.type == T.loan) ...[
        if (o.agreed != null) KV('Договорился', o.agreed!),
        KV('Возвращать', o.retAny ? tx('можно в другой валюте по курсу дня') : tx('в той же валюте')),
        KV('Осталось', money(d.loanLeft(o), o.amt.first.c)),
      ],
      if (o.leq != null) KV('Засчитано', money(o.leq!.a.abs(), o.leq!.c)),
      if (o.lent) KV('Откуда деньги', txf('занял у {0} · в кассу не входит', [d.lenderOf(o)])),
      if (o.lentBy != null) KV('Коллега', o.lentAck ? tx('подтвердил: дал') : tx('ещё не подтвердил')),
      if (o.minusWhy != null) KV('Больше остатка', o.minusWhy!),
      if (photo != null) ...[
        const SizedBox(height: 12),
        ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(photo)),
      ],
      if (remote)
        FutureBuilder<File?>(
          future: photoFile(o),
          builder: (c, snap) => Padding(
            padding: const EdgeInsets.only(top: 12),
            child: snap.connectionState != ConnectionState.done
                ? const Muted('Загружаю фото чека…')
                : snap.data == null
                    ? Muted(snap.hasError ? 'Фото пока не загружено на сервер' : 'Фото недоступно')
                    : ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(snap.data!)),
          ),
        ),
      if (o.q != null && o.st == 'query') Padding(padding: const EdgeInsets.only(top: 10), child: Tx(txf('Уточнение: {0}', [o.q]), style: TextStyle(color: errC(c)))),
      if (store.sync.photosUp.contains(o.id)) Padding(padding: const EdgeInsets.only(top: 10), child: Tx('Фото чека ещё не дошло до сервера. Оно хранится в телефоне и уйдёт само, когда будет связь.', style: TextStyle(color: warnC(c)))),
      if (store.isTreasurer && !store.selfSpace && (o.st == 'pend' || o.st == 'query'))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Wrap(spacing: 8, children: [
            if (askSafe(o)) Padding(padding: const EdgeInsets.only(bottom: 8), child: Tx('Вы выдали эти деньги из сейфа?', style: TextStyle(fontWeight: kMid))),
            FilledButton(onPressed: () async { await store.confirmOp(o); if (c.mounted) Navigator.pop(c); }, child: Tx(askSafe(o) ? 'Да, выдал' : (o.type == T.xfer ? 'Получил' : 'Подтвердить'))),
            if (askSafe(o))
              OutlinedButton(onPressed: () async { await store.queryOp(o, tx('Деньги не из сейфа? Выберите «Занял у коллеги»')); if (c.mounted) Navigator.pop(c); }, child: const Tx('Нет — на уточнение'))
            else if (o.st == 'pend')
              OutlinedButton(onPressed: () async { await queryDialog(c, o); if (c.mounted) Navigator.pop(c); }, child: const Tx('На уточнение')),
          ]),
        ),
      if ((!store.isTreasurer || store.selfSpace) && o.who == store.me && o.st == 'query')
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FilledButton(onPressed: () { Navigator.pop(c); fixSheet(context, o); }, child: const Tx('Исправить')),
        ),
      const H2('История'),
      for (final l in o.log)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Muted(when((l[0] as num).toInt()), size: 13),
            Tx('${l[1]}', style: const TextStyle(fontSize: 14)),
          ]),
        ),
      if (store.canCancelMine(o))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: errC(c), minimumSize: const Size.fromHeight(48)),
            onPressed: () async {
              final why = await askReason(c, 'Отменить мою заявку?', 'Заявка останется в журнале с пометкой «отменил автор».');
              if (why == null) return;
              await store.cancelMine(o, why);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Tx('Отменить мою заявку'),
          ),
        ),
      if (store.canFix(o)) ...[
        const SizedBox(height: 12),
        FilledButton.tonal(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => fixChoice(context, o, c),
          child: const Tx('Исправить ошибку'),
        ),
        const SizedBox(height: 6),
        Muted(d.inReport(o.t)
            ? 'Запись уже в отчёте CEO: исправление вступит после его «да».'
            : 'Запись не переписывается: в журнал уйдут сторно и исправленная запись.', size: 13),
      ],
      if (store.canAskFix(o))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () async {
              final why = await askReason(c, 'Запросить исправление?', 'Финансовый менеджер увидит вашу просьбу и исправит запись.', ok: tx('Отправить'), hint: tx('Что не так, например: сумма 500, а не 5000'));
              if (why == null) return;
              await store.askFix(o, why);
              if (c.mounted) {
                Navigator.pop(c);
                toast(context, 'Просьба отправлена финансовому менеджеру');
              }
            },
            child: const Tx('Запросить исправление'),
          ),
        ),
      if (o.active && !o.done && o.type != T.open && store.isTreasurer && !store.selfSpace) ...[
        const SizedBox(height: 12),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: errC(c)),
          onPressed: () => _cancelDialog(c, o),
          child: const Tx('Отменить операцию'),
        ),
        const SizedBox(height: 6),
        const Muted('Запись не удаляется: она остаётся в журнале с пометкой «отменено» и перестаёт влиять на остаток.', size: 13),
      ],
    ]);
  });
}

Future<void> _cancelDialog(BuildContext c, Op o) async {
  final ctl = TextEditingController();
  final ok = await showDialog<bool>(
    context: c,
    builder: (dc) => AlertDialog(
      title: const Tx('Отменить операцию?'),
      content: TextField(
        controller: ctl,
        autofocus: true,
        decoration: InputDecoration(labelText: tx('Причина'), hintText: tx('Например: ошибся в сумме')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dc, false), child: const Tx('Назад')),
        FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Tx('Отменить')),
      ],
    ),
  );
  if (ok == true) {
    await store.cancelOp(o, ctl.text.trim().isEmpty ? 'без причины' : ctl.text.trim());
    if (c.mounted) {
      Navigator.pop(c);
      toast(c, 'Операция отменена');
    }
  }
}


/// Кнопка «удерживать 3 секунды», потом подтверждение (для опасных действий).
class HoldButton extends StatefulWidget {
  final String label, title, text;
  final Future<void> Function(BuildContext) onConfirm;
  const HoldButton({super.key, required this.label, required this.title, required this.text, required this.onConfirm});
  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  Timer? _t;
  double _p = 0;

  void _down() {
    _p = 0;
    _t?.cancel();
    _t = Timer.periodic(const Duration(milliseconds: 50), (t) {
      setState(() => _p += 50 / 3000);
      if (_p >= 1) {
        t.cancel();
        _p = 0;
        _confirm();
      }
    });
  }

  void _up() {
    _t?.cancel();
    setState(() => _p = 0);
  }

  Future<void> _confirm() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Tx(widget.title),
        content: Tx(widget.text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Tx('Отмена')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: errC(c)), onPressed: () => Navigator.pop(c, true), child: const Tx('Сбросить')),
        ],
      ),
    );
    if (ok == true && mounted) await widget.onConfirm(context);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _down(),
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: Container(
          height: 48,
          decoration: BoxDecoration(border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(12)),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            FractionallySizedBox(widthFactor: _p.clamp(0, 1), child: Container(color: errC(context).withValues(alpha: 0.25))),
            Center(child: Tx(_p > 0 ? 'Держите…' : widget.label, style: TextStyle(color: errC(context), fontSize: 14))),
          ]),
        ),
      );
}


/// Спросить причину (обязательно). null — передумал.
Future<String?> askReason(BuildContext context, String title, String text, {String ok = 'Отменить заявку', String hint = 'Причина, например: ошибся, перезапишу'}) async {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Tx(title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Tx(text),
          const SizedBox(height: 12),
          TextField(controller: ctl, autofocus: true, onChanged: (_) => set(() {}), decoration: InputDecoration(hintText: hint)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Tx('Назад')),
          FilledButton(onPressed: ctl.text.trim().isEmpty ? null : () => Navigator.pop(c, ctl.text.trim()), child: Tx(ok)),
        ],
      ),
    ),
  );
}


/// Что видно в карточке про исправление: сторно, новая запись, исходная, просьба автора.
List<Widget> _fixInfo(BuildContext c, BuildContext root, Op o) {
  final d = store.data;
  Widget link(String label, Op? x) => x == null
      ? const SizedBox.shrink()
      : Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () {
              Navigator.pop(c);
              showOpSheet(root, x);
            },
            child: Tx(label),
          ),
        );
  String sum(Op x) => [
        for (final a in x.amt) money(a.a, a.c),
        if (x.spent != null) txf('потратил {0}', [money(x.spent!.a, x.spent!.c)]),
        if (x.pa != null) txf('выдано {0}', [money(x.pa!.a, x.pa!.c)]),
      ].join(', ');
  final out = <Widget>[];
  final orig = d.op(o.fixOf ?? o.rev);
  if (orig != null) {
    out.add(const H2('Исправление'));
    out.add(KV('Причина', o.fixWhy ?? '—'));
    if (o.fixOf != null) {
      out.add(KV('Было', '${d.title(orig)} · ${sum(orig)}'));
      out.add(KV('Стало', '${d.title(o).replaceAll(tx(tx(tx(' · исправление'))), '')} · ${sum(o)}'));
    } else {
      out.add(KV('Отменяет', '${d.title(orig)} · ${sum(orig)}'));
    }
    if (o.st == 'fixwait') out.add(Tx('Запись уже была в отчёте: ждёт «да» CEO', style: TextStyle(color: warnC(c))));
    out.add(link('Открыть исходную запись', orig));
    if (store.role == 'ceo' && o.st == 'fixwait') {
      out.add(Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(spacing: 8, children: [
          FilledButton(
              onPressed: () async {
                await store.decideFix(o, true);
                if (c.mounted) Navigator.pop(c);
                if (root.mounted) toast(root, 'Исправление утверждено');
              },
              child: const Tx('Утвердить')),
          OutlinedButton(
              onPressed: () async {
                await store.decideFix(o, false);
                if (c.mounted) Navigator.pop(c);
                if (root.mounted) toast(root, 'Исправление отклонено');
              },
              child: const Tx('Отклонить')),
        ]),
      ));
    }
  }
  final nw = d.op(o.fixedBy);
  // Новая запись открывается строкой со стрелкой «Исправлено записью от …» — без дубля.
  if (nw != null && (nw.st == 'fixwait' || nw.rev != null)) {
    out.add(Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Tx(nw.st == 'fixwait' ? 'Исправление ждёт «да» CEO' : 'Исправлено: операции не было', style: TextStyle(color: nw.st == 'fixwait' ? warnC(c) : errC(c))),
    ));
  }
  if (o.fixReq != null && o.fixedBy == null) {
    out.add(Padding(padding: const EdgeInsets.only(top: 8), child: Tx('Просят исправить: ${o.fixReq}', style: TextStyle(color: warnC(c)))));
  }
  return out;
}

/// Финменеджер: исправить данные или «операции не было».
Future<void> fixChoice(BuildContext root, Op o, [BuildContext? sheetCtx]) async {
  final c = sheetCtx ?? root;
  void close() {
    if (sheetCtx != null && sheetCtx.mounted) Navigator.pop(sheetCtx);
  }

  final ch = await showModalBottomSheet<String>(
    context: c,
    showDragHandle: true,
    useSafeArea: true,
    builder: (s) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Tx('Исправить ошибку', style: TextStyle(fontSize: 22)),
        const SizedBox(height: 12),
        if (o.type != T.loan && o.type != T.lret) ...[
          FilledButton(onPressed: () => Navigator.pop(s, 'edit'), child: const Tx('Исправить данные')),
          Muted(o.type == T.ceo ? 'Сумма, валюта, дата и вид движения CEO. Человек здесь всегда CEO — если брал другой человек, нажмите кнопку ниже.' : 'Сумма, валюта, человек, цель, дата — форма откроется с данными записи.', size: 13),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => Navigator.pop(s, 'type'), child: const Tx('Другой вид записи или другой человек')),
          const Muted('Например: записали как движение CEO, а на деле сотрудник взял себе в долг. Выберите вид записи заново — старая получит сторно.', size: 13),
          const SizedBox(height: 12),
        ] else ...[
          const Muted('Займ исправляется так: «Операции не было», затем запишите займ или возврат заново.', size: 13),
          const SizedBox(height: 12),
        ],
        OutlinedButton(onPressed: () => Navigator.pop(s, 'none'), child: const Tx('Операции не было')),
        const Muted('Только сторно: запись перестаёт влиять на остаток и долги.', size: 13),
      ]),
    ),
  );
  if (ch == null || !c.mounted) return;
  if (ch == 'edit' || ch == 'type') {
    close();
    await openOpForm(root, fix: o, chooseType: ch == 'type');
    return;
  }
  final why = await askReason(c, 'Операции не было?', 'Будет записано сторно. Исходная запись останется в журнале с пометкой «исправлено».', ok: tx('Записать сторно'), hint: tx('Причина, например: записали дважды'));
  if (why == null) return;
  try {
    await store.fixDone(o, null, why);
  } on Blocked {
    return;
  }
  close();
  if (root.mounted) toast(root, store.data.inReport(o.t) ? 'Сторно ждёт «да» CEO' : 'Сторно записано');
}


/// Остаток «Расхода компании»: сколько не расписано по Контексту и вернули ли его.
List<Widget> _leftoverInfo(BuildContext c, BuildContext root, Op o) {
  final d = store.data;
  final left = d.leftover(o);
  if (left <= 0) return [];
  final cur = o.amt.first.c;
  final back = d.returned(o);
  final rest = left - back;
  final rets = d.returnsOf(o);
  final out = <Widget>[
    KV('Остаток', '${fmtNum(left)} ${cl(cur)}'),
    for (final r in rets) KV('Вернул', '${fmtNum(r.amt.first.a)} ${cl(cur)} · ${when(r.t)}${r.st == 'pend' ? tx(tx(tx(' · ждёт подтверждения'))) : ''}'),
  ];
  final can = o.done || o.st == 'pend';
  if (rest > 0.004 && can && (o.who == store.me || (store.isTreasurer && !store.selfSpace)) && o.fixedBy == null) {
    out.add(Padding(
      padding: const EdgeInsets.only(top: 8),
      child: FilledButton.tonal(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: () async {
          try {
            await store.returnLeftover(o, double.parse(rest.toStringAsFixed(2)));
          } on Blocked {
            return;
          }
          if (c.mounted) Navigator.pop(c);
          if (root.mounted) toast(root, txf('Остаток {0} {1} записан в сейф', [fmtNum(rest), cl(cur)]));
        },
        child: Tx(txf('Вернул остаток {0} {1}', [fmtNum(rest), cl(cur)])),
      ),
    ));
  } else if (rest <= 0.004) {
    out.add(Muted('Остаток вернули в сейф', size: 13));
  }
  return out;
}

/// ЗП: сколько взято из оклада за месяц.
List<Widget> _salInfo(Op o) {
  if (o.type != T.sal) return [];
  final d = store.data;
  final p = d.person(o.who);
  final sal = p?.sal;
  if (sal == null) return [const KV('Оклад', 'не задан')];
  final taken = d.salTaken(o.who, d.salKey(o), sal.c);
  if (taken == null) return [KV('Оклад', '${fmtNum(sal.a)} ${cl(sal.c)}')];
  return [KV('Оклад', txf('взял {0} из {1} {2} за {3}', [fmtNum(taken), fmtNum(sal.a), cl(sal.c), tx(o.month ?? '').toLowerCase()]))];
}


/// Обмен через человека: курс сделки и отклонение от курса терминала.
List<Widget> _exchInfo(BuildContext context, Op o) {
  final d = store.data;
  if (o.type == T.take && o.pur == 'Обмен') {
    final r = d.exchReturn(o);
    if (r == null) return [KV('Обмен', tx('ждёт возврата обменянного'))];
    final k = d.dealRate(r);
    return [KV('Обмен', txf('вернул {0}{1}', ['${fmtNum(r.amt.first.a.abs())} ${cl(r.amt.first.c)}', k == null ? '' : txf(' · курс сделки {0}', [numTxt(k)])]))];
  }
  if (o.xOf == null) return [];
  final take = d.ops.where((x) => x.id == o.xOf).firstOrNull;
  final k = d.dealRate(o);
  final ref = take?.rk ?? d.rates()['TMT']?.v;
  final out = <Widget>[];
  if (take != null && take.amt.isNotEmpty) out.add(KV('Взял на обмен', '${fmtNum(take.amt.first.a.abs())} ${cl(take.amt.first.c)} · ${when(take.t)}'));
  if (k != null) {
    final p = ref == null || ref <= 0 ? null : (k - ref) / ref * 100;
    out.add(KV('Курс сделки', numTxt(k)));
    if (p != null) {
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Tx(txf('В терминале было {0} ({1}{2} %)', [numTxt(ref!), p >= 0 ? '+' : '−', p.abs().toStringAsFixed(1)]), style: TextStyle(fontSize: 13, color: p.abs() > 1 ? warnC(context) : muted(context))),
      ));
    }
  }
  return out;
}


/// «Вернули сразу»: список покупок и сдача пришли вместе — расход закрывается одной записью.
class ReturnNowRow extends StatelessWidget {
  final double left;
  final String cur;
  final bool on;
  final ValueChanged<bool> onChanged;
  const ReturnNowRow({super.key, required this.left, required this.cur, required this.on, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final amount = '${fmtNum(left)} ${cl(cur)}';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        Expanded(child: Tx(on ? txf('Остаток {0} · вернули сразу', [amount]) : txf('Остаток {0}', [amount]), style: TextStyle(fontSize: 14, color: on ? accent(context) : null))),
        if (on)
          TextButton(onPressed: () => onChanged(false), child: const Tx('отменить'))
        else
          OutlinedButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Tx('Вернули сразу?'),
                  content: Tx(txf('Остаток {0} вернули в сейф? Расход закроется.', [amount])),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Tx('Нет')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Tx('Да')),
                  ],
                ),
              );
              if (ok == true) onChanged(true);
            },
            child: const Tx('Вернули сразу'),
          ),
      ]),
    );
  }
}


String _amtShort(Op o) => o.amt.isEmpty ? '' : o.amt.map((x) => money(x.a, x.c, sign: true)).join(' · ');

/// Связанные операции: возврат ↔ расход, исправление ↔ исправленная запись, ЗП сверх оклада ↔ долг, обмен.
List<(Op, String)> linksOf(Op o) {
  final d = store.data;
  Op? f(String? id) => id == null ? null : d.ops.where((x) => x.id == id).firstOrNull;
  final out = <(Op, String)>[];
  void add(Op? x, String label) {
    if (x != null && x.id != o.id && !out.any((e) => e.$1.id == x.id)) out.add((x, label));
  }

  final r = f(o.retOf);
  if (r != null) add(r, txf('К расходу от {0} · {1}', [day(r.t), _amtShort(r)]));
  final x = f(o.xOf);
  if (x != null) add(x, txf('Взял на обмен {0} · {1}', [day(x.t), _amtShort(x)]));
  final s = f(o.salOf);
  if (s != null) add(s, txf('К зарплате от {0} · {1}', [day(s.t), _amtShort(s)]));
  final ln = f(o.loanOf);
  if (ln != null) add(ln, txf('К займу от {0} · {1}', [day(ln.t), _amtShort(ln)]));
  final fo = f(o.fixOf);
  if (fo != null) add(fo, txf('Исправляет запись от {0} · {1}', [day(fo.t), _amtShort(fo)]));
  final fb = f(o.fixedBy);
  if (fb != null) add(fb, txf('Исправлено записью от {0} · {1}', [day(fb.t), _amtShort(fb)]));
  for (final y in d.ops) {
    if (!y.active || y.id == o.id) continue;
    if (y.retOf == o.id) add(y, txf('Вернул остаток {0} · {1}', [day(y.t), _amtShort(y)]));
    if (y.salOf == o.id) add(y, txf('Сверх оклада — долг · {0}', [_amtShort(y)]));
    if (y.xOf == o.id) add(y, txf('Вернул с обмена {0} · {1}', [day(y.t), _amtShort(y)]));
    if (y.loanOf == o.id && y.rev == null) add(y, txf('Вернули по займу {0} · {1}', [day(y.t), _amtShort(y)]));
  }
  return out;
}

/// Серая стрелка-ссылка в строке списка: открывает связанную операцию.
class LinkIcon extends StatelessWidget {
  final Op o;
  const LinkIcon(this.o, {super.key});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          final l = linksOf(o);
          if (l.isNotEmpty) showOpSheet(context, l.first.$1);
        },
        child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.subdirectory_arrow_right, size: 16, color: muted(context))),
      );
}

/// Поле суммы (утверждённое демо 27.12): одна рамка, справа за тонкой чертой валюта.
/// Свайп по валюте вверх — следующая (ман → $ → ₽ → €), вниз — предыдущая; всегда ровно на одну.
class MoneyField extends StatefulWidget {
  final TextEditingController ctl;
  final String cur;
  final ValueChanged<String> onCur;
  final List<String> curs;
  final String Function(String)? label;
  final ValueChanged<String>? onChanged;
  const MoneyField(this.ctl, this.cur, this.onCur, {super.key, this.curs = kCurs, this.label, this.onChanged});
  @override
  State<MoneyField> createState() => _MoneyFieldState();
}

class _MoneyFieldState extends State<MoneyField> {
  final _focus = FocusNode();
  double _dy = 0;
  int _dir = 1;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _step(int d) {
    final l = widget.curs;
    if (l.length < 2) return;
    final i = l.indexOf(widget.cur);
    final n = l[((i < 0 ? 0 : i) + d + l.length) % l.length];
    setState(() => _dir = d);
    widget.onCur(n);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final lab = widget.label ?? cl;
    final big = TextStyle(fontSize: 26, fontWeight: kThin);
    return Container(
      height: 60,
      decoration: BoxDecoration(
        border: Border.all(color: _focus.hasFocus ? c.primary : c.outline.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              child: TextField(
                controller: widget.ctl,
                focusNode: _focus,
                onChanged: widget.onChanged,
                keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()],
                style: big,
                decoration: InputDecoration.collapsed(hintText: '0', hintStyle: big.copyWith(color: muted(context))),
              ),
            ),
          ),
        ),
        Container(width: 1, margin: const EdgeInsets.symmetric(vertical: 12), color: c.outline.withValues(alpha: 0.6)),
        Semantics(
          label: tx('Валюта, свайп вверх или вниз'),
          value: lab(widget.cur),
          onIncrease: widget.curs.length > 1 ? () => _step(1) : null,
          onDecrease: widget.curs.length > 1 ? () => _step(-1) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (_) => _dy = 0,
            onVerticalDragUpdate: (d) => _dy += d.delta.dy,
            onVerticalDragEnd: (_) {
              if (_dy.abs() >= 12) _step(_dy < 0 ? 1 : -1);
              _dy = 0;
            },
            child: SizedBox(
              width: 88,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                ClipRect(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    transitionBuilder: (w, a) => SlideTransition(
                      position: Tween<Offset>(begin: Offset(0, _dir > 0 ? 0.6 : -0.6), end: Offset.zero).animate(a),
                      child: FadeTransition(opacity: a, child: w),
                    ),
                    child: Text(lab(widget.cur), key: ValueKey(widget.cur), style: big),
                  ),
                ),
                if (widget.curs.length > 1) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.unfold_more, size: 16, color: muted(context))),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Карточки «X занял у вас N — Подтвердите: вы дали» (сейф был закрыт).
List<Widget> lentAskCards(BuildContext context) {
  final d = store.data, me = store.me;
  final list = d.sorted().where((o) => o.lentBy == me && o.who != me && o.waitLent).toList();
  return [
    for (final o in list)
      Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border.all(color: accent(context)), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Tx(txf('{0} занял у вас', [d.nm(o.who)]), style: TextStyle(fontWeight: kMid)),
          ...amtTexts(context, o, size: 24),
          Muted('${when(o.t)}${o.note.isNotEmpty ? ' · ${o.note}' : ''}'),
          const Padding(padding: EdgeInsets.only(top: 4), child: Muted('Сейф был закрыт. Компания должна вам эту сумму и вернёт из сейфа.', size: 13)),
          const SizedBox(height: 10),
          FilledButton(onPressed: () => store.lentAckOp(o), child: const Tx('Да, я дал')),
        ]),
      ),
  ];
}

/// Сетка плиток по 2 в ряд: высота ряда — по самому высокому содержимому, ничего не обрезается
/// на маленьком экране и при крупном шрифте телефона (вместо GridView с фиксированными пропорциями).
class TileGrid extends StatelessWidget {
  final List<Widget> children;
  final double gap, minHeight;
  const TileGrid({super.key, required this.children, this.gap = 10, this.minHeight = 0});
  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < children.length; i += 2)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: ConstrainedBox(constraints: BoxConstraints(minHeight: minHeight), child: children[i])),
                SizedBox(width: gap),
                Expanded(child: i + 1 < children.length ? ConstrainedBox(constraints: BoxConstraints(minHeight: minHeight), child: children[i + 1]) : const SizedBox()),
              ]),
            ),
          ),
      ]);
}

/// Текст ошибки сохранения. Режим проверки — без текста: окно «Это не ваша территория» уже всё сказало.
String saveErr(Object e) => e is Blocked ? '' : txf('Не удалось сохранить: {0}', [e]);

/// «← Назад» внизу окна-шага (утверждено 28.12): на один шаг назад, с первого шага — на главную.
/// Закрыть всё — смахнуть окно вниз, как раньше.
class SheetBack extends StatelessWidget {
  final VoidCallback onTap;
  const SheetBack(this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => TextButton.icon(
        style: TextButton.styleFrom(minimumSize: const Size(0, 52), foregroundColor: sysBlue(context)),
        onPressed: onTap,
        icon: const Icon(Icons.arrow_back, size: 18),
        label: const Tx('Назад'),
      );
}

/// Баланс месячного лимита: «баланс +150 \$» или «долг 250 \$».
String mlBalTxt(double b) => b < -0.004 ? txf('долг {0}', [money(-b, 'USD')]) : txf('баланс +{0}', [money(b, 'USD')]);

/// Суммы с пробелами при вводе (пожелание Мердана 29.12): 1 000, 25 000, 1 250 000; копейки через запятую.
/// Пробел только для глаз: parseNum его убирает — записывается то же число.
class GroupDigits extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final raw = newValue.text;
    final cur = newValue.selection.baseOffset < 0 ? raw.length : newValue.selection.baseOffset.clamp(0, raw.length);
    var neg = false, sep = -1;
    final buf = StringBuffer();
    var keptBefore = 0; // сколько значимых символов (цифры, запятая, минус) стояло до курсора
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      final isDigit = ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;
      var keep = false;
      if (isDigit) {
        keep = true;
      } else if ((ch == ',' || ch == '.') && sep < 0) {
        sep = buf.length;
        keep = true;
      } else if (ch == '-' && buf.isEmpty && !neg) {
        neg = true;
        if (i < cur) keptBefore++;
        continue;
      }
      if (keep) {
        buf.write(isDigit ? ch : ',');
        if (i < cur) keptBefore++;
      }
    }
    final s = buf.toString();
    final ip = sep < 0 ? s : s.substring(0, sep);
    final fp = sep < 0 ? '' : s.substring(sep);
    final out = StringBuffer(neg ? '-' : '');
    for (var i = 0; i < ip.length; i++) {
      if (i > 0 && (ip.length - i) % 3 == 0) out.write(' ');
      out.write(ip[i]);
    }
    out.write(fp);
    final text = out.toString();
    // Курсор: после того же числа значимых символов.
    var pos = 0, seen = 0;
    while (pos < text.length && seen < keptBefore) {
      if (text[pos] != ' ') seen++;
      pos++;
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: pos));
  }
}

/// Число для поля ввода — сразу с пробелами: 1 000, 1 250,5.
String numIn(double v) => GroupDigits().formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: numTxt(v), selection: TextSelection.collapsed(offset: numTxt(v).length))).text;
