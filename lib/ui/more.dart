import '../i18n.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';

import '../link.dart';
import '../models.dart';
import '../store.dart';
import '../update.dart';
import 'common.dart';
import 'frame.dart';
import 'rules.dart';
import 'handover.dart';
import 'help.dart';
import 'lock.dart';
import 'roles.dart';
import 'server.dart';
import 'tabs.dart';
import 'trainer.dart';
import 'col_loans.dart';
import 'xls.dart';

class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  void _go(BuildContext c, Widget w) => Navigator.push(c, VRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    Widget item(String t, String s, Widget w) => LineRow(
          onTap: () => _go(context, w),
          left: TwoLine(t, s),
          right: Icon(Icons.chevron_right, color: muted(context)),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      const H1('Ещё'),
      if (store.loggedIn && !store.deputy) handoverRow(context),
      item('Отчёт CEO', 'Сводка за период', const ReportScreen()),
      item('Отчёты Excel', 'Автоотчёты, утверждение, выгрузка', const XlsScreen()),
      item('Пересчёт сейфа', 'Ввести факт и сверить с расчётом', const RecountScreen()),
      item('Курсы валют', 'Курс к доллару для общей суммы', const RatesScreen()),
      item('Начальные долги', 'Перенести долги из старого учёта', const OldDebtsScreen()),
      item('Пользователи', 'Добавить, пригласить, отключить',
          store.loggedIn ? Scaffold(appBar: AppBar(), body: const AdminUsersTab(manager: true)) : const UsersScreen()),
      item('Лимиты', 'Сколько можно держать без согласия, в \$', const LimitsScreen()),
      item('Займы у коллег', colOwedTxt(store.data) == null ? 'Отдельно от кассы' : txf('Должны коллегам: {0}', [colOwedTxt(store.data)!]), const ColLoansScreen()),
      item('Тренажёр', 'Задания на настоящих экранах, в демо', const TrainerScreen()),
      item('Обращение к администратору', 'Ошибка, вопрос, предложение', const TicketsScreen()),
      item('Вход в приложение', 'Отпечаток пальца, запасной PIN', const LockSettingsScreen()),
      item('Сервер', store.loggedIn ? 'Вход: ${store.sync.login}' : 'Вход и синхронизация', const ServerScreen()),
      item('Обновления', txf('Версия {0} · сборка {1}', [kVersionName, kBuild]), const UpdateScreen()),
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
      if (!store.loggedIn) ...[
        const SizedBox(height: 24),
        HoldButton(
          label: tx('Сбросить тестовые данные · удерживать 3 с'),
          title: tx('Сбросить тестовые данные?'),
          text: tx('Удалятся все операции, пересчёты и фото чеков в этом телефоне. Вернуть данные будет нельзя.'),
          onConfirm: (c) async {
            await store.resetTest();
            if (c.mounted) toast(c, 'Тестовые данные сброшены');
          },
        ),
        const SizedBox(height: 10),
        const Muted('Без входа на сервер данные хранятся только в этом телефоне.', size: 13),
      ],
    ]);
  }
}

Scaffold _page(BuildContext c, String title, List<Widget> Function() children) => Scaffold(
      appBar: AppBar(title: Tx(title)),
      body: AnimatedBuilder(
        animation: store,
        builder: (_, __) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: children()),
      ),
    );

// ---------------- Отчёт CEO ----------------
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String per = 'Неделя';
  final comment = TextEditingController();

  (int, int) _range() {
    final n = DateTime.now();
    final e = n.millisecondsSinceEpoch;
    switch (per) {
      case 'Сегодня':
        return (DateTime(n.year, n.month, n.day).millisecondsSinceEpoch, e);
      case 'Неделя':
        return (n.subtract(const Duration(days: 7)).millisecondsSinceEpoch, e);
      case 'Месяц':
        return (DateTime(n.year, n.month, 1).millisecondsSinceEpoch, e);
      case 'Квартал':
        return (DateTime(n.year, ((n.month - 1) ~/ 3) * 3 + 1, 1).millisecondsSinceEpoch, e);
      default:
        return (DateTime(n.year, 1, 1).millisecondsSinceEpoch, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Tx('Отчёт CEO')),
      body: AnimatedBuilder(
        animation: store,
        builder: (c, _) {
          final d = store.data;
          final (s, e) = _range();
          final sm = d.summary(s, e);
          var mx = 1.0;
          for (final k in sm.end.keys) {
            mx = [mx, sm.inn[k] ?? 0, -(sm.out[k] ?? 0)].reduce((a, b) => a > b ? a : b);
          }
          final ceo = sm.ops.where((o) => o.type == T.ceo || o.pay == 'ceo').toList();
          final ex = sm.ops.where((o) => o.type == T.exch).toList();
          final debts = d.people.where((p) => nz(d.pstat(p.id).d) || nz(d.pstat(p.id).v)).toList();
          final rcs = d.rc.where((r) => r.t >= s && r.diff.isNotEmpty).length;
          Widget bar(double v, Color col) => Container(
                height: 6,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(color: lineC(c), borderRadius: BorderRadius.circular(3)),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(widthFactor: (v / mx).clamp(0, 1), child: Container(decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3)))),
              );
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
            const Muted('Собирается сам из операций.'),
            Chips(opts: const ['Сегодня', 'Неделя', 'Месяц', 'Квартал', 'Год'], value: per, onSel: (v) => setState(() => per = v)),
            const SizedBox(height: 8),
            Muted('${day(s)} — ${day(e)}'),
            for (final k in sm.end.keys.where((k) => (sm.end[k] ?? 0).abs() > 0.004 || (sm.st[k] ?? 0).abs() > 0.004))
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
            const SizedBox(height: 6),
            const Muted('Было → стало. Обмены считаются отдельно, ниже.', size: 13),
            const H2('Движения CEO'),
            if (ceo.isEmpty) const Muted('не было'),
            for (final o in ceo) OpTile(o),
            const H2('Обмены'),
            if (ex.isEmpty) const Muted('не было'),
            for (final o in ex) OpTile(o),
            const H2('Кто сколько взял'),
            if (sm.took.isEmpty) const Muted('никто'),
            for (final en in sm.took.entries) LineRow(left: Tx(d.nm(en.key)), right: Tx(debtTxt(en.value))),
            const H2('Долги и подотчёт сейчас'),
            if (debts.isEmpty) const Muted('долгов нет'),
            for (final p in debts)
              LineRow(
                left: Tx('${p.n}${d.pstat(p.id).over ? tx(' · просрочено') : ''}'),
                right: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  if (nz(d.pstat(p.id).d)) Tx(txf('долг {0}', [debtTxt(d.pstat(p.id).d)])),
                  if (nz(d.pstat(p.id).v)) Tx(txf('подотчёт {0}', [debtTxt(d.pstat(p.id).v)])),
                ]),
              ),
            const H2('Требует внимания'),
            LineRow(left: const Tx('Просроченные возвраты'), right: Tx(d.people.where((p) => d.pstat(p.id).over).map((p) => p.n).join(', ').ifEmpty('нет'))),
            LineRow(left: const Tx('Расхождения при пересчёте'), right: Tx(rcs == 0 ? 'нет' : '$rcs')),
            const SizedBox(height: 16),
            if (store.loggedIn) ...[
              const FieldLabel('Комментарий для CEO'),
              TextField(controller: comment, maxLines: 3, minLines: 2, decoration: InputDecoration(hintText: tx('Например: по просрочке поговорю'))),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () async {
                  await store.sendReport(per, s, e, comment.text.trim());
                  comment.clear();
                  if (c.mounted) toast(c, 'Отчёт отправлен CEO');
                },
                child: const Tx('Отправить CEO'),
              ),
              const H2('Отправленные'),
              for (final r in (store.data.reports.toList()..sort((a, b) => b.t.compareTo(a.t))))
                LineRow(
                  left: TwoLine('${r.per} · ${day(r.s)} — ${day(r.e)}', txf('отправлен {0}{1}', [when(r.t), r.c.isNotEmpty ? ' · ${r.c}' : ''])),
                  right: statusDot(c, r.st == 'Отправлен' ? 'отправлен' : txf('прочитан {0}', [r.rt != null ? day(r.rt!) : '']), r.st == 'Отправлен' ? warnC(c) : muted(c)),
                ),
            ] else
              const Muted('Чтобы отправить отчёт CEO, войдите на сервер: Ещё → Сервер.', size: 13),
            const SizedBox(height: 10),
            TextButton.icon(onPressed: () => Navigator.push(c, VRoute(builder: (_) => const XlsScreen())), icon: const Icon(Icons.table_chart_outlined), label: const Tx('Отчёты Excel')),
          ]);
        },
      ),
    );
  }
}

extension on String {
  String ifEmpty(String v) => isEmpty ? v : this;
}

// ---------------- Пересчёт ----------------
class RecountScreen extends StatefulWidget {
  final bool start;
  const RecountScreen({super.key, this.start = false});
  @override
  State<RecountScreen> createState() => _RecountScreenState();
}

class _RecountScreenState extends State<RecountScreen> {
  final ctl = <String, TextEditingController>{};
  final otherCode = TextEditingController(), otherAmt = TextEditingController();

  List<String> _curs() {
    final s = <String>{'TMT', 'USD'};
    if (!widget.start) s.addAll(store.data.balance().keys);
    return s.toList();
  }

  TextEditingController _c(String k) => ctl.putIfAbsent(k, () => TextEditingController()..addListener(() => setState(() {})));

  Future<void> _save() async {
    final b = store.data.balance();
    final fact = <String, double>{};
    for (final k in _curs()) {
      final v = parseNum(_c(k).text);
      if (widget.start) {
        if (v != null && v > 0) fact[k] = v;
      } else {
        fact[k] = v ?? (b[k] ?? 0);
      }
    }
    final oc = otherCode.text.trim().toUpperCase(), oa = parseNum(otherAmt.text);
    if (oc.isNotEmpty && oa != null) fact[oc] = oa;
    if (widget.start) {
      if (fact.isEmpty) {
        toast(context, 'Введите хотя бы одну сумму');
        return;
      }
      await store.start(fact);
    } else {
      await store.addRecount(fact);
    }
    if (!mounted) return;
    final diff = store.data.rc.last.diff;
    Navigator.pop(context);
    toast(context, widget.start ? 'Учёт начат' : (diff.isEmpty ? 'Пересчёт сохранён. Всё совпало' : 'Пересчёт сохранён. Есть расхождение'));
  }

  @override
  Widget build(BuildContext context) {
    final b = store.data.balance();
    return _page(context, widget.start ? 'Остаток в сейфе' : 'Пересчёт сейфа', () => [
      Muted(widget.start
          ? 'Пересчитайте наличные и введите, сколько лежит по каждой валюте. Пустое поле — валюты нет.'
          : 'Пересчитайте наличные и введите, сколько реально лежит. Пустое поле — значит совпало.'),
      for (final k in _curs()) ...[
        FieldLabel(widget.start ? cl(k) : txf('{0} · по расчёту {1}', [cl(k), fmtNum(b[k] ?? 0)])),
        TextField(
          controller: _c(k),
          keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()],
          style: TextStyle(fontSize: 26, fontWeight: kThin),
          decoration: InputDecoration(hintText: widget.start ? '0' : fmtNum(b[k] ?? 0)),
        ),
        if (!widget.start && parseNum(_c(k).text) != null)
          Builder(builder: (c) {
            final df = parseNum(_c(k).text)! - (b[k] ?? 0);
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: df.abs() < 0.005 ? const Muted('Совпадает') : Tx(txf('Расхождение {0}', [money(df, k, sign: true)]), style: TextStyle(color: errC(c))),
            );
          }),
      ],
      const FieldLabel('Другая валюта'),
      Row(children: [
        SizedBox(width: 110, child: TextField(controller: otherCode, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(hintText: 'EUR'))),
        const SizedBox(width: 10),
        Expanded(child: TextField(controller: otherAmt, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], decoration: InputDecoration(hintText: tx('Сумма')))),
      ]),
      const SizedBox(height: 20),
      FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: _save, child: Tx(widget.start ? 'Начать учёт' : 'Сохранить пересчёт')),
      if (!widget.start) ...[
        const H2('История пересчётов'),
        for (final r in store.data.rc.reversed)
          LineRow(
            left: Tx(when(r.t)),
            right: r.diff.isEmpty ? const Muted('совпало') : Tx(r.diff.entries.map((e) => money(e.value, e.key, sign: true)).join(', '), style: TextStyle(color: errC(context))),
          ),
      ],
    ]);
  }
}

// ---------------- Пользователи ----------------
class UsersScreen extends StatelessWidget {
  const UsersScreen({super.key});

  Future<void> _add(BuildContext c) async {
    final n = TextEditingController();
    final pos = TextEditingController();
    final ok = await showDialog<bool>(
      context: c,
      builder: (dc) => StatefulBuilder(
        builder: (dc, set) => AlertDialog(
          title: const Tx('Новый пользователь'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: n, autofocus: true, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: tx('Имя'))),
            const SizedBox(height: 12),
            TextField(controller: pos, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: tx('Должность (необязательно)'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dc, false), child: const Tx('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Tx('Добавить')),
          ],
        ),
      ),
    );
    if (ok == true && n.text.trim().isNotEmpty) await store.addPerson(n.text.trim(), pos.text.trim());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Пользователи')),
        floatingActionButton: store.loggedIn ? null : FloatingActionButton.extended(onPressed: () => _add(context), icon: const Icon(Icons.add), label: const Tx('Добавить')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
            for (final p in store.data.ranked())
              LineRow(
                left: TwoLine(p.n, [p.r, p.st == 'on' ? 'активен' : p.st == 'wait' ? 'ждёт утверждения CEO' : p.st == 'rejected' ? 'отклонён' : 'отключён'].where((x) => x.isNotEmpty).join(' · ')),
                right: p.rights != 'employee' || p.id == store.me || p.st == 'wait' || p.st == 'rejected'
                    ? null
                    : TextButton(
                        onPressed: () => store.setPersonSt(p, p.st == 'on' ? 'off' : 'on'),
                        child: Tx(p.st == 'on' ? 'Отключить' : 'Включить'),
                      ),
              ),
            const SizedBox(height: 14),
            const Muted('Отключённый не попадает в списки выбора, но вся его история и долги остаются. Новых людей добавляет администратор, утверждает CEO. Нужен новый человек — напишите обращение администратору.', size: 13),
          ]),
        ),
      );
}

// ---------------- Мои операции ----------------
class MineScreen extends StatelessWidget {
  const MineScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return _page(context, 'Мои операции', () {
      final d = store.data;
      final s = d.pstat(store.me);
      return [
      KV('Мой долг', debtTxt(s.d).isEmpty ? 'нет' : debtTxt(s.d)),
      KV('Подотчёт', debtTxt(s.v).isEmpty ? 'нет' : debtTxt(s.v)),
      const SizedBox(height: 8),
      for (final o in d.sorted().where((o) => o.who == store.me)) OpTile(o),
      const SizedBox(height: 14),
      const Muted('Свои операции финансовый менеджер подтверждает сам. Они помечены «самоподтверждение».', size: 13),
    ];
    });
  }
}

// ---------------- Лимиты ----------------
class LimitsScreen extends StatelessWidget {
  const LimitsScreen({super.key});
  @override
  Widget build(BuildContext context) => _page(context, 'Лимиты', () => [
        const Muted('Сколько человек может держать у себя без согласия (личный долг и подотчёт), в долларах. Лимиты задаёт CEO.'),
        const SizedBox(height: 8),
        for (final p in store.data.ranked(store.data.people.where((p) => p.st == 'on')))
          LineRow(
            left: TwoLine(p.n, p.r),
            right: p.limUsd == null ? const Muted('без лимита') : Tx(money(p.limUsd!, 'USD')),
          ),
      ]);
}

// ---------------- Начальные долги (из старого учёта) ----------------
class OldDebtsScreen extends StatefulWidget {
  const OldDebtsScreen({super.key});
  @override
  State<OldDebtsScreen> createState() => _OldDebtsScreenState();
}

class _OldDebtsScreenState extends State<OldDebtsScreen> {
  final a = TextEditingController(), note = TextEditingController();
  String? who;
  String cur = 'TMT';
  DateTime at = DateTime.now();
  String err = '';

  Future<void> _save() async {
    final n = parseNum(a.text) ?? 0;
    if (who == null) return setState(() => err = 'Выберите человека');
    if (n <= 0) return setState(() => err = 'Введите сумму');
    final t = DateTime(at.year, at.month, at.day, 12).millisecondsSinceEpoch;
    final o = Op(
      id: store.newId(),
      t: t,
      by: store.me,
      who: who!,
      type: T.take,
      amt: [Amt(cur, -n)],
      pur: 'Личное',
      st: 'ok',
      legacy: true,
      note: ['перенесено из старого учёта', if (note.text.trim().isNotEmpty) note.text.trim()].join(' · '),
      log: [
        [now(), txf('Перенёс из старого учёта: {0}', [store.myName])]
      ],
    );
    try {
      await store.addOp(o);
    } on Blocked {
      return;
    }
    if (!mounted) return;
    toast(context, txf('Долг перенесён: {0}', [store.data.nm(who!)]));
    setState(() {
      a.clear();
      note.clear();
      err = '';
    });
  }

  @override
  Widget build(BuildContext context) => _page(context, 'Начальные долги', () {
        final d = store.data;
        final ps = d.ranked(d.people.where((p) => p.st == 'on'));
        final moved = d.sorted().where((o) => o.note.startsWith('перенесено из старого учёта')).toList();
        return [
          const Muted('Кто сколько должен на сегодня по старому учёту. Записывается как личный долг с пометкой «перенесено». Остаток сейфа не меняется: деньги ушли ещё до Vault, поэтому старый долг вводится вместе с настоящим остатком.'),
          const FieldLabel('Кто должен'),
          Chips(opts: [for (final p in ps) p.id], value: who ?? '', label: d.nm, onSel: (v) => setState(() => who = v)),
          const FieldLabel('Сумма долга'),
          TextField(controller: a, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin), decoration: const InputDecoration(hintText: '0')),
          Chips(opts: const ['TMT', 'USD'], value: cur, label: cl, onSel: (v) => setState(() => cur = v)),
          const FieldLabel('Когда взял'),
          OutlinedButton(
            onPressed: () async {
              final v = await showDatePicker(context: context, initialDate: at, firstDate: DateTime(2015), lastDate: DateTime.now());
              if (v != null) setState(() => at = v);
            },
            child: Tx(day(at.millisecondsSinceEpoch)),
          ),
          const FieldLabel('Комментарий'),
          TextField(controller: note, decoration: InputDecoration(hintText: tx('Необязательно'))),
          if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(err, style: TextStyle(color: errC(context)))),
          const SizedBox(height: 16),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: _save, child: const Tx('Перенести долг')),
          if (moved.isNotEmpty) ...[const H2('Уже перенесено'), for (final o in moved) OpTile(o)],
        ];
      });
}

// ---------------- Курсы валют ----------------
class RatesScreen extends StatelessWidget {
  const RatesScreen({super.key});

  Future<void> _edit(BuildContext context, String c, Rate? cur) async {
    final ctl = TextEditingController(text: cur?.src == 'manual' ? numTxt(cur!.v) : '');
    await sheet(
      context,
      (sc) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tx(txf('Курс: {0}', [cl(c)]), style: const TextStyle(fontSize: 22)),
        const Muted('Сколько этой валюты за 1 \$. Ручной курс нужен, только если обменов этой валюты ещё не было: курс из обмена важнее.'),
        FieldLabel('1 \$ = … ${cl(c)}'),
        TextField(controller: ctl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [GroupDigits()], style: TextStyle(fontSize: 26, fontWeight: kThin)),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () async {
            final v = parseNum(ctl.text);
            await store.setManualRate(c, v != null && v > 0 ? v : null);
            if (sc.mounted) Navigator.pop(sc);
          },
          child: const Tx('Сохранить'),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => _page(context, 'Курсы валют', () {
        final d = store.data;
        final r = d.rates();
        final cs = <String>{...d.balance().keys, 'TMT', 'RUB', ...((d.cfg['rates'] as Map?) ?? {}).keys.cast<String>()}..remove('USD');
        return [
          const Muted('По этим курсам считается общая сумма в долларах и лимиты. Берётся курс последнего обмена; если обменов не было — ручной.'),
          const SizedBox(height: 8),
          for (final c in cs)
            LineRow(
              onTap: () => _edit(context, c, r[c]),
              left: TwoLine(cl(c), r[c] == null ? 'нет курса' : (r[c]!.src == 'exch' ? txf('из обмена {0}', [day(r[c]!.t)]) : txf('вручную {0}', [day(r[c]!.t)]))),
              right: Tx(r[c] == null ? '—' : '1 \$ = ${numTxt(r[c]!.v)} ${cl(c)}'),
            ),
        ];
      });
}

// ---------------- Обновления ----------------
int _promptedBuild = 0;

/// Окно «Доступна новая версия» у всех ролей: одно нажатие — и скачивание пошло.
Future<void> promptUpdate(BuildContext context) async {
  final u = updateAvail.value;
  if (u == null || _promptedBuild == u.build) return;
  _promptedBuild = u.build;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Tx(txf('Доступна версия {0}', [u.name])),
      content: Tx(u.notes.isEmpty ? 'Обновление займёт минуту. Данные останутся.' : u.notes),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Tx('Позже')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Tx('Обновить')),
      ],
    ),
  );
  if (ok == true && context.mounted) Navigator.push(context, VRoute(builder: (_) => const UpdateScreen(auto: true)));
}

Future<void> checkUpdateSilently() async {
  if (kUpdateUrl.isEmpty) return;
  try {
    final i = await fetchUpdateInfo(kUpdateUrl);
    updateAvail.value = i.isNewerThan(kBuild) && updDue(i) == null ? i : null;
  } catch (_) {}
}

/// Срок по «Частоте обновлений» из настроек сервера (null — обновляться можно).
int? updDue(UpdateInfo i) => updateDueAt(i, admin: store.isAdmin, upd: store.data.cfg['upd'] is Map ? store.data.cfg['upd'] as Map : null);

class UpdateScreen extends StatefulWidget {
  final bool auto; // сразу начать скачивание (из окна «Доступна новая версия»)
  const UpdateScreen({super.key, this.auto = false});
  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> with WidgetsBindingObserver {
  UpdateInfo? _info;
  String _status = '';
  bool _busy = false;
  double? _progress;
  // Окно установки Android не открылось (бывает на Xiaomi): через 5 секунд — «Установить через браузер».
  bool _away = false, _browser = false;
  Timer? _wait;

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) _away = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _wait?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  Future<void> _check() async {
    if (kUpdateUrl.isEmpty) {
      setState(() => _status = 'Сервер обновлений не настроен в этой сборке.');
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Проверяю обновления…';
    });
    try {
      final i = await fetchUpdateInfo(kUpdateUrl);
      final due = i.isNewerThan(kBuild) ? updDue(i) : null;
      updateAvail.value = i.isNewerThan(kBuild) && due == null ? i : null;
      if (!mounted) return;
      setState(() {
        _info = updateAvail.value;
        _status = due != null ? txf('Новая версия придёт {0}.', [day(due)]) : (_info == null ? 'У вас последняя версия.' : '');
      });
      if (widget.auto && _info != null) {
        _busy = false;
        _update();
        return;
      }
    } catch (_) {
      if (mounted) setState(() => _status = 'Не удалось проверить обновления. Проверьте интернет.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _update() {
    final i = _info;
    if (i == null) return;
    setState(() {
      _busy = true;
      _progress = 0;
      _status = 'Скачиваю…';
    });
    OtaUpdate()
        .execute(i.apkUrl(kUpdateUrl), destinationFilename: 'vault-update.apk', sha256checksum: i.sha256.isEmpty ? null : i.sha256)
        .listen((e) {
      if (!mounted) return;
      final s = e.status.name;
      setState(() {
        if (s == 'DOWNLOADING') {
          final p = double.tryParse(e.value ?? '');
          _progress = p == null ? null : p / 100;
          _status = txf('Скачиваю… {0}%', [e.value ?? '']);
        } else if (s.startsWith('INSTALL')) {
          _progress = 1;
          _status = 'Файл проверен. Подтвердите установку.';
          _busy = false;
          _away = false;
          _wait?.cancel();
          _wait = Timer(const Duration(seconds: 5), () {
            if (mounted && !_away) setState(() => _browser = true);
          });
        } else if (s == 'CHECKSUM_ERROR') {
          _status = 'Файл повреждён при скачивании. Попробуйте ещё раз.';
          _busy = false;
        } else if (s == 'PERMISSION_NOT_GRANTED_ERROR') {
          _status = 'Разрешите приложению устанавливать обновления и нажмите ещё раз.';
          _busy = false;
        } else if (s.endsWith('ERROR') || s == 'CANCELED') {
          _status = txf('Не получилось обновить ({0}). Попробуйте ещё раз.', [s]);
          _busy = false;
        }
      });
    }, onError: (_) {
      if (mounted) {
        setState(() {
          _status = 'Не получилось обновить. Попробуйте ещё раз.';
          _busy = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final i = _info;
    return Scaffold(
      appBar: AppBar(title: const Tx('Обновления')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Tx(txf('Версия {0} · сборка {1}', [kVersionName, kBuild]), style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 20),
          if (i != null) ...[
            Tx(txf('Доступна версия {0}', [i.name]), style: const TextStyle(fontSize: 20)),
            if (i.notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Muted(i.notes, size: 15)),
            const SizedBox(height: 16),
          ],
          if (_progress != null && _busy) ...[LinearProgressIndicator(value: _progress), const SizedBox(height: 12)],
          if (_status.isNotEmpty) Muted(_status, size: 15),
          if (_browser && i != null) ...[
            const SizedBox(height: 14),
            const Muted('Окно установки не открылось? Скачайте файл через браузер и откройте его — Vault обновится, данные и вход сохранятся.', size: 14),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => openUrl(i.apkUrl(kUpdateUrl)),
              icon: const Icon(Icons.open_in_browser),
              label: const Tx('Установить через браузер'),
            ),
          ],
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: i != null
                ? FilledButton(onPressed: _busy ? null : _update, child: const Tx('Обновить'))
                : OutlinedButton(onPressed: _busy ? null : _check, child: const Tx('Проверить обновления')),
          ),
        ]),
      ),
    );
  }
}
