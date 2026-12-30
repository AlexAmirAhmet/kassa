import '../i18n.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';

// Отчёты Excel: собираются сами на сервере, финменеджер утверждает, CEO видит архив.

const _auto = [
  ('d', 'День', 'каждый день, за вчера'),
  ('w', 'Неделя', 'понедельник 09:00, за прошлую неделю'),
  ('m', 'Месяц', '1-го числа, за прошлый месяц'),
  ('q', 'Квартал', 'в первый день квартала'),
  ('h', 'Полугодие', 'квартал и год его покрывают'),
  ('y', 'Год', '1 января'),
];

String _d(DateTime x) => '${x.year}-${two(x.month)}-${two(x.day)}';

class XlsScreen extends StatefulWidget {
  const XlsScreen({super.key});
  @override
  State<XlsScreen> createState() => _XlsScreenState();
}

class _XlsScreenState extends State<XlsScreen> {
  DateTime from = DateTime(DateTime.now().year, DateTime.now().month, 1), to = DateTime.now();
  bool busy = false;

  Future<void> _setAuto(String k, dynamic v) async {
    final a = store.auto..[k] = v;
    await store.setAuto(a);
  }

  Future<void> _make() async {
    setState(() => busy = true);
    try {
      final s = DateTime(from.year, from.month, from.day).millisecondsSinceEpoch;
      final e = DateTime(to.year, to.month, to.day, 23, 59, 59).millisecondsSinceEpoch;
      final id = await store.makeXls(s, e);
      if (!mounted) return;
      final x = store.data.xls.where((x) => x.id == id).firstOrNull;
      if (x != null) xlsSheet(context, x);
    } catch (e) {
      if (mounted) toast(context, txf('Не получилось: {0}', [e]));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _upload(BuildContext c) async {
    final r = await FilePicker.platform.pickFiles(withData: true);
    final f = r?.files.firstOrNull;
    if (f == null || f.bytes == null || !c.mounted) return;
    if (f.bytes!.length > 20 * 1024 * 1024) return toast(c, 'Файл больше 20 МБ');
    final label = TextEditingController(text: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''));
    final ok = await showDialog<bool>(
      context: c,
      builder: (dc) => AlertDialog(
        title: const Tx('За какой период?'),
        content: TextField(controller: label, autofocus: true, decoration: InputDecoration(hintText: tx('Например: 2025 год'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc, false), child: const Tx('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Tx('Загрузить')),
        ],
      ),
    );
    if (ok != true || !c.mounted) return;
    setState(() => busy = true);
    try {
      await store.archPut(f.name, label.text.trim().isEmpty ? f.name : label.text.trim(), f.bytes!);
      if (c.mounted) toast(c, 'Загружено в архив');
    } catch (e) {
      if (c.mounted) toast(c, txf('Не получилось: {0}', [e]));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<DateTime?> _pick(DateTime v) => showDatePicker(context: context, initialDate: v, firstDate: DateTime(2024), lastDate: DateTime.now());

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Отчёты Excel')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final tr = store.isTreasurer;
            final all = store.data.xls.toList()..sort((a, b) => b.e != a.e ? b.e.compareTo(a.e) : b.t.compareTo(a.t));
            final wait = all.where((x) => x.st == 'wait').toList(), ok = all.where((x) => x.st == 'ok').toList();
            final a = store.auto;
            Widget row(Xls x) => LineRow(
                  onTap: () => xlsSheet(c, x),
                  left: TwoLine(x.label, '${day(x.s)} — ${day(x.e)}'),
                  right: x.st == 'wait'
                      ? statusDot(c, 'ждёт утверждения', warnC(c))
                      : x.old
                          ? Muted('старая версия', size: 13)
                          : (x.v > 1 ? statusDot(c, txf('версия {0} · исправлено', [x.v]), accent(c)) : Muted(x.kind == 'r' ? 'выгрузка' : 'готов', size: 13)),
                );
            return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
              if (!store.loggedIn) const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Отчёты собирает сервер. Войдите: Ещё → Сервер.', size: 15)),
              Muted(tr ? 'В конце каждого периода сервер сам собирает отчёт и присылает вам на утверждение. После утверждения он виден CEO.' : 'Отчёты, утверждённые финансовым менеджером.'),
              const FieldLabel('Длинный текст в Excel'),
              Chips(opts: const ['wrap', 'link'], value: store.xlsLong, label: (k) => k == 'wrap' ? tx('Текст в ячейке') : tx('Гиперссылка'), onSel: (v) => store.setXlsLong(v)),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Muted(store.xlsLong == 'wrap' ? 'Длинный текст переносится на 2–3 строки прямо в ячейке' : 'В ячейке начало текста и «полностью» → лист «Комментарии»', size: 13),
              ),
              if (tr) ...[
                const H2('Ждут утверждения'),
                if (wait.isEmpty) const Muted('Всё утверждено'),
                for (final x in wait) row(x),
              ],
              const H2('Готовые'),
              if (ok.isEmpty) const Muted('Пока нет'),
              for (final x in ok.take(40)) row(x),
              if (tr) ...[
                const H2('Выгрузить за любые даты'),
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: () async { final v = await _pick(from); if (v != null) setState(() => from = v); }, child: Tx(txf('с {0}', [day(from.millisecondsSinceEpoch)])))),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton(onPressed: () async { final v = await _pick(to); if (v != null) setState(() => to = v); }, child: Tx(txf('по {0}', [day(to.millisecondsSinceEpoch)])))),
                ]),
                const SizedBox(height: 8),
                FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: busy || !store.loggedIn ? null : _make, child: Tx(busy ? 'Собираю…' : 'Собрать Excel')),
                const H2('Автоотчёты'),
                for (final (k, t, sub) in _auto)
                  SwitchListTile(contentPadding: EdgeInsets.zero, title: Tx(t), subtitle: Tx(sub), value: a[k] == true, onChanged: (v) => _setAuto(k, v)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Tx('Свой период'),
                  subtitle: Tx(a['cu'] == true ? txf('каждые {0} дн. с {1}, в {2}', [a['cn'] ?? 10, a['cf'] ?? '—', a['ct'] ?? '09:00']) : 'повтор каждые N дней'),
                  value: a['cu'] == true,
                  onChanged: (v) async {
                    if (v && a['cf'] == null) await _setAuto('cf', _d(DateTime.now()));
                    await _setAuto('cu', v);
                  },
                ),
                if (a['cu'] == true)
                  Row(children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: '${a['cn'] ?? 10}',
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: tx('Каждые, дней')),
                        onFieldSubmitted: (v) => _setAuto('cn', (int.tryParse(v) ?? 10).clamp(1, 366)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final v = await showDatePicker(context: c, initialDate: DateTime.tryParse('${a['cf']}') ?? DateTime.now(), firstDate: DateTime(2024), lastDate: DateTime(2100));
                          if (v != null) await _setAuto('cf', _d(v));
                        },
                        child: Tx(txf('с {0}', [a['cf'] ?? '—'])),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final p = ('${a['ct'] ?? '09:00'}').split(':');
                          final v = await showTimePicker(context: c, initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 9, minute: int.tryParse(p.last) ?? 0));
                          if (v != null) await _setAuto('ct', '${two(v.hour)}:${two(v.minute)}');
                        },
                        child: Tx(txf('в {0}', [a['ct'] ?? '09:00'])),
                      ),
                    ),
                  ]),
                const SizedBox(height: 8),
                const Muted('Отчёты собираются на сервере, даже если телефон выключен.', size: 13),
              ],
              const H2('Архив до Vault'),
              const Muted('Старые файлы учёта: Excel, PDF, фото. Хранятся на сервере, в остаток и долги не попадают.', size: 13),
              const SizedBox(height: 6),
              for (final x in (store.data.arch.toList()..sort((a, b) => b.t.compareTo(a.t))))
                LineRow(onTap: () => archSheet(c, x), left: TwoLine(x.label, txf('{0} · {1} КБ · {2}', [x.name, (x.size / 1024).round(), day(x.t)])), right: Icon(Icons.chevron_right, color: muted(c))),
              if (store.data.arch.isEmpty) const Muted('Пока пусто'),
              if (tr) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: store.loggedIn ? () => _upload(c) : null, icon: const Icon(Icons.upload_file), label: const Tx('Загрузить файл')),
              ],
            ]);
          },
        ),
      );
}

/// Карточка отчёта: утвердить, скачать, поделиться.
void xlsSheet(BuildContext context, Xls x) {
  sheet(context, (c) {
    Future<void> get(bool share) async {
      final m = ScaffoldMessenger.of(c);
      try {
        final (path, name) = await store.fetchXls(x.id);
        if (share) {
          await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')], text: x.label));
        } else {
          final saved = await FilePicker.platform.saveFile(dialogTitle: 'Сохранить отчёт', fileName: name, bytes: await File(path).readAsBytes());
          if (saved != null) m.showSnackBar(const SnackBar(content: Tx('Файл сохранён'), behavior: SnackBarBehavior.floating));
        }
      } catch (e) {
        m.showSnackBar(SnackBar(content: Tx(txf('Не получилось: {0}', [e])), behavior: SnackBarBehavior.floating));
      }
    }

    String sel = 'В кассу';
    return StatefulBuilder(
      builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tx(x.label, style: const TextStyle(fontSize: 22)),
        Muted('${day(x.s)} — ${day(x.e)}'),
        const SizedBox(height: 12),
        // Листы в файле (утверждённое демо 27.12): «В кассу» и «Из кассы» — просмотр прямо здесь.
        const Muted('Листы в файле', size: 13),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final n in const ['Сводка', 'Операции', 'В кассу', 'Из кассы', 'Люди', 'Займы'])
            ChoiceChip(
              label: Row(mainAxisSize: MainAxisSize.min, children: [
                Tx(n),
                if (n == 'В кассу' || n == 'Из кассы') Padding(padding: const EdgeInsets.only(left: 4), child: Tx('новый', style: TextStyle(fontSize: 11, color: factGreen(c)))),
              ]),
              selected: sel == n,
              onSelected: (_) => set(() => sel = n),
            ),
        ]),
        XlsPreview(x, sel),
        const SizedBox(height: 16),
        if (x.st == 'wait') ...[
          if (store.isTreasurer)
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () async {
                await store.approveXls(x);
                set(() {});
              },
              child: const Tx('Утвердить'),
            )
          else
            const Muted('Ждёт утверждения финансового менеджера.'),
          const SizedBox(height: 8),
          const Muted('Скачать можно после утверждения: тогда цифры в файле фиксируются.', size: 13),
        ] else ...[
          FilledButton.icon(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: () => get(false), icon: const Icon(Icons.download), label: const Tx('Скачать Excel')),
          const SizedBox(height: 8),
          OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: () => get(true), icon: const Icon(Icons.share_outlined), label: const Tx('Поделиться')),
          const SizedBox(height: 8),
          const Muted('«Поделиться» — обычное меню телефона: любой мессенджер, почта, облако.', size: 13),
        ],
      ]),
    );
  });
}


/// Файл из архива: скачать, поделиться, удалить (автор в течение суток или администратор).
void archSheet(BuildContext context, Arch x) {
  sheet(context, (c) {
    Future<void> get(bool share) async {
      final m = ScaffoldMessenger.of(c);
      try {
        final (path, name) = await store.archGet(x);
        if (share) {
          await SharePlus.instance.share(ShareParams(files: [XFile(path)], text: x.label));
        } else {
          final saved = await FilePicker.platform.saveFile(dialogTitle: 'Сохранить файл', fileName: name, bytes: await File(path).readAsBytes());
          if (saved != null) m.showSnackBar(const SnackBar(content: Tx('Файл сохранён'), behavior: SnackBarBehavior.floating));
        }
      } catch (e) {
        m.showSnackBar(SnackBar(content: Tx(txf('Не получилось: {0}', [e])), behavior: SnackBarBehavior.floating));
      }
    }

    final canDel = (store.isTreasurer && x.by == store.me && now() - x.t < 86400000) || (store.isAdmin && !store.checking);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tx(x.label, style: const TextStyle(fontSize: 22)),
      Muted(txf('{0} · загружен {1}', [x.name, when(x.t)])),
      const SizedBox(height: 16),
      FilledButton.icon(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: () => get(false), icon: const Icon(Icons.download), label: const Tx('Скачать')),
      const SizedBox(height: 8),
      OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: () => get(true), icon: const Icon(Icons.share_outlined), label: const Tx('Поделиться')),
      if (canDel) ...[
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            await store.archDel(x);
            if (c.mounted) Navigator.pop(c);
          },
          child: Tx('Удалить из архива', style: TextStyle(color: errC(c))),
        ),
      ],
    ]);
  });
}


/// Короткий просмотр листа «В кассу» или «Из кассы» по данным в телефоне (как в файле: без обменов).
class XlsPreview extends StatelessWidget {
  final Xls x;
  final String sheetName;
  const XlsPreview(this.x, this.sheetName, {super.key});

  @override
  Widget build(BuildContext context) {
    final inn = sheetName == 'В кассу';
    if (sheetName != 'В кассу' && sheetName != 'Из кассы') {
      return Padding(padding: const EdgeInsets.only(top: 10), child: Muted(txf('Лист «{0}» открывается в файле.', [tx(sheetName)]), size: 13));
    }
    final d = store.data;
    final rows = <(Op, Amt)>[];
    final tot = <String, double>{};
    for (final o in d.ops.where((o) => o.active && !o.legacy && !o.lent && o.type != T.exch && o.type != T.open && o.t >= x.s && o.t <= x.e).toList()..sort((a, b) => a.t.compareTo(b.t))) {
      for (final a in o.amt) {
        if (a.a.abs() < 0.004) continue;
        final inflow = !(o.retOf != null && o.rev == null) && a.a * (o.rev != null ? -1 : 1) > 0;
        if (inflow != inn) continue;
        rows.add((o, a));
        tot[a.c] = (tot[a.c] ?? 0) + a.a;
      }
    }
    final col = inn ? factGreen(context) : errC(context);
    // Как в файле (просьба Мердана 28.12): отдельная колонка на каждую валюту, итог по каждой.
    final curs = ['TMT', 'USD', ...{for (final (_, a) in rows) a.c}.where((c) => c != 'TMT' && c != 'USD')];
    Widget cell(String t, {TextStyle? st}) => SizedBox(width: 78, child: Text(t, textAlign: TextAlign.center, style: st ?? const TextStyle(fontSize: 14)));
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, border: Border.all(color: edgeC(context), width: edgeW(context)), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Tx(inn ? 'В кассу · приходы' : 'Из кассы · расходы', style: TextStyle(fontSize: 15, fontWeight: kMid)),
        if (rows.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Muted('За этот период записей нет', size: 13)),
        if (rows.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const Expanded(child: SizedBox()),
              for (final c in curs) cell(curWordX(c), st: TextStyle(fontSize: 12, color: muted(context))),
            ]),
          ),
        for (final (o, a) in rows.take(50))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 48, child: Muted('${two(dt(o.t).day)}.${two(dt(o.t).month)}', size: 13)),
              Expanded(child: Tx(d.title(o), style: const TextStyle(fontSize: 14))),
              for (final c in curs) cell(c == a.c ? fmtSigned(a.a) : '', st: TextStyle(fontSize: 14, color: col)),
            ]),
          ),
        if (rows.length > 50) Muted(txf('Ещё {0} — в файле', [rows.length - 50]), size: 13),
        if (tot.isNotEmpty) ...[
          Divider(color: edgeC(context)),
          Row(children: [
            Expanded(child: Tx('Итого', style: TextStyle(fontWeight: kMid))),
            for (final c in curs) cell(fmtSigned(tot[c] ?? 0), st: TextStyle(fontSize: 14, color: col, fontWeight: kMid)),
          ]),
        ],
      ]),
    );
  }
}

/// Колонка валюты в просмотре листа: «Манаты», «Доллары».
String curWordX(String c) => tx(const {'USD': 'Доллары', 'TMT': 'Манаты', 'RUB': 'Рубли', 'EUR': 'Евро'}[c] ?? c);

/// Число со знаком и пробелом между тысячами: «−6 000», «+1 800».
String fmtSigned(double v) => v.abs() < 0.004 ? '0' : '${v < 0 ? '−' : '+'}${fmtNum(v.abs())}';
