import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../i18n.dart';
import '../store.dart';
import '../sync.dart';
import 'common.dart';
import 'frame.dart';

// Администратор: «Сброс учёта» (утверждённое демо 27.12) и копия базы на телефон.

const _resetInfo = [
  ('Что это', 'Полная очистка учёта на сервере. Стирает всё, что записано в Vault, и учёт начинается с нуля.'),
  ('Когда нужно', 'Только в крайнем случае: учёт запутан так, что исправлять записи по одной бессмысленно, или нужно начать новый период с чистого листа.'),
  ('Что сотрётся', 'Все операции «В кассу» и «Из кассы», обмены, займы, зарплаты, пересчёты сейфа, заявки и вопросы, обращения, фото чеков, отчёты Excel. Остаток сейфа станет нулём.'),
  ('Что останется', 'Люди, их права и входы (коды и отпечатки), записные книжки «Связи», архив до Vault, настройки.'),
  ('Копия перед сбросом', 'Перед сбросом сервер сам делает копию всей базы. По ней всё можно вернуть — только через Claude.'),
  ('Что увидят люди', 'У всех приложение обновится само: журнал пустой, остаток ноль. Сделанное до сброса в приложении не видно.'),
  ('Как пользоваться', 'Прочитать всё, отметить галочку, ответить «да, сбросить», вписать слово СБРОС и нажать красную кнопку.'),
];

class ResetScreen extends StatefulWidget {
  const ResetScreen({super.key});
  @override
  State<ResetScreen> createState() => _ResetScreenState();
}

class _ResetScreenState extends State<ResetScreen> {
  bool ck = false, busy = false, done = false;
  final word = TextEditingController();
  String err = '';

  bool get ready => ck && word.text.trim().toUpperCase() == 'СБРОС';

  Future<void> _go() async {
    if (!ready || busy) return;
    setState(() {
      busy = true;
      err = '';
    });
    final e = await store.serverReset('СБРОС');
    if (!mounted) return;
    setState(() {
      busy = false;
      if (e == null) {
        done = true;
      } else {
        err = e;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final red = errC(context);
    return Scaffold(
      appBar: AppBar(title: const Tx('Сброс учёта')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        if (done)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(12)),
            child: const Tx('Учёт сброшен. Копия до сброса сохранена на сервере.'),
          )
        else ...[
          const Muted('Прочитайте каждый пункт.'),
          const SizedBox(height: 4),
          for (final i in _resetInfo)
            Container(
              margin: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(12)),
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Tx(i.$1, style: TextStyle(fontWeight: kMid)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedAlignment: Alignment.centerLeft,
                  children: [Tx(i.$2, style: const TextStyle(fontSize: 14, height: 1.45))],
                ),
              ),
            ),
          const SizedBox(height: 16),
          // Красное поле, красный шрифт, восклицательный знак.
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: red.withValues(alpha: 0.10), border: Border.all(color: red, width: 1.5), borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Tx('!', style: TextStyle(fontSize: 24, height: 1, fontWeight: FontWeight.w700, color: red)),
              const SizedBox(width: 10),
              Expanded(child: Tx('Внимание! Весь учёт будет стёрт у всех. Вернуть его можно только из копии через Claude.', style: TextStyle(fontSize: 15, color: red))),
            ]),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: red,
            value: ck,
            onChanged: (v) => setState(() {
              ck = v ?? false;
              word.clear();
            }),
            title: const Tx('Я прочитал и понимаю, что весь учёт будет стёрт'),
          ),
          if (ck) ...[
            const Divider(),
            Tx('Вы точно хотите всё сбросить?', style: TextStyle(fontSize: 17, fontWeight: kMid, color: red)),
            const SizedBox(height: 4),
            const Muted('Впишите слово СБРОС'),
            const SizedBox(height: 8),
            TextField(controller: word, autocorrect: false, enableSuggestions: false, textCapitalization: TextCapitalization.characters, onChanged: (_) => setState(() {})),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Tx(err, style: TextStyle(color: red))),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: red,
                foregroundColor: Colors.white,
                disabledBackgroundColor: red.withValues(alpha: 0.3),
                disabledForegroundColor: Colors.white70,
                side: BorderSide.none,
              ),
              onPressed: ready && !busy ? _go : null,
              child: Tx(busy ? 'Сбрасываю…' : 'Да, сбросить всё'),
            ),
          ],
        ],
      ]),
    );
  }
}

/// Последняя скачанная копия базы (для напоминания по воскресеньям).
Future<File> _lastFile() async => File('${(await getApplicationDocumentsDirectory()).path}/backup-last.txt');

Future<int> backupLast() async {
  try {
    final f = await _lastFile();
    if (await f.exists()) return int.tryParse((await f.readAsString()).trim()) ?? 0;
  } catch (_) {}
  return 0;
}

/// Воскресенье и копию не скачивали 6 дней — напомнить администратору.
Future<bool> backupDue() async {
  final n = DateTime.now();
  if (n.weekday != DateTime.sunday) return false;
  return n.millisecondsSinceEpoch - await backupLast() > 6 * 86400000;
}

/// Скачать копию базы: сохранить в телефон (или поделиться).
Future<void> downloadBackup(BuildContext context) async {
  try {
    final (name, bytes) = await store.backupGet();
    final saved = await FilePicker.platform.saveFile(dialogTitle: tx('Сохранить копию базы'), fileName: name, bytes: Uint8List.fromList(bytes));
    if (saved == null) {
      final tmp = File('${(await getTemporaryDirectory()).path}/$name');
      await tmp.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(tmp.path)], text: name));
    }
    await (await _lastFile()).writeAsString('${DateTime.now().millisecondsSinceEpoch}');
    if (context.mounted) toast(context, txf('Копия базы сохранена: {0}', [name]));
  } catch (e) {
    if (context.mounted) toast(context, txf('Не получилось: {0}', [e is ApiException ? tx(e.message) : tx('Нет связи с сервером')]));
  }
}

/// Блок на вкладке «Сервер» у администратора.
class AdminSafetyBlock extends StatefulWidget {
  const AdminSafetyBlock({super.key});
  @override
  State<AdminSafetyBlock> createState() => _AdminSafetyBlockState();
}

class _AdminSafetyBlockState extends State<AdminSafetyBlock> {
  int last = 0;
  bool due = false, busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await backupLast(), d = await backupDue();
    if (mounted) {
      setState(() {
        last = l;
        due = d;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const H2('Копия базы'),
        if (due)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(border: Border.all(color: warnC(context)), borderRadius: BorderRadius.circular(12)),
            child: Tx('Воскресенье: скачайте недельную копию базы в телефон.', style: TextStyle(color: warnC(context))),
          ),
        Muted(last == 0 ? 'В телефон ещё не скачивали. Сервер и так делает копию каждую ночь.' : txf('Последняя в телефоне: {0}', [when(last)]), size: 13),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: busy || store.checking
              ? null
              : () async {
                  setState(() => busy = true);
                  await downloadBackup(context);
                  await _load();
                  if (mounted) setState(() => busy = false);
                },
          icon: const Icon(Icons.download_outlined),
          label: Tx(busy ? 'Готовлю копию…' : 'Скачать копию'),
        ),
        const H2('Сброс учёта'),
        LineRow(
          onTap: () => Navigator.push(context, VRoute(builder: (_) => const ResetScreen())),
          left: const TwoLine('Сброс учёта', 'Только администратор · с инструкцией'),
          right: Icon(Icons.chevron_right, color: muted(context)),
        ),
      ]);
}

/// Коннектор для Claude (утверждённое демо 27.12): статус, ссылка, выключатель, что видит Claude.
class McpBlock extends StatefulWidget {
  const McpBlock({super.key});
  @override
  State<McpBlock> createState() => _McpBlockState();
}

class _McpBlockState extends State<McpBlock> {
  Map<String, dynamic>? st;
  String err = '';
  bool busy = false;

  static const _see = [
    ('Обращения', 'Все обращения к администратору: тема, текст, статус, ответ.'),
    ('Ошибки и падения', 'Последние падения приложения у людей и журнал сервера. IP-адреса и секреты скрыты.'),
    ('Синхронизация и входы', 'Кто когда был на связи, у кого не ушли данные, неудачные входы.'),
    ('Сейф и записи', 'Остаток по валютам, записи журнала, заявки, займы, зарплаты и оклады.'),
    ('Курсы', 'Курс дня с историей и учётный курс CEO.'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([bool? on]) async {
    setState(() => busy = true);
    try {
      final r = await store.mcp(on);
      if (mounted) {
        setState(() {
          st = r;
          err = '';
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => err = e.message);
    } catch (_) {
      if (mounted) setState(() => err = 'Нет связи с сервером');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = st;
    final ready = s?['ready'] == true, on = s?['on'] == true;
    final last = (s?['last'] as num?)?.toInt() ?? 0;
    final g = factGreen(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const H2('Коннектор для Claude'),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: ready && on ? g : muted(context))),
            const SizedBox(width: 8),
            Expanded(child: Tx(s == null ? (err.isEmpty ? 'Проверяю…' : err) : (!ready ? 'Ещё не установлен на сервере' : (on ? 'Включён · только чтение' : 'Выключен')), style: const TextStyle(fontSize: 15))),
          ]),
          if (ready)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Muted(on ? (last == 0 ? 'Claude ещё не обращался' : txf('Последний запрос Claude: {0}', [when(last)])) : 'Claude ничего не видит, пока выключено', size: 13),
            ),
          if (ready) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () async {
                // Всегда свежая ссылка с сервера (без перезапуска приложения).
                await _load();
                final u = (st?['url'] ?? '') as String;
                if (u.isEmpty) return;
                await Clipboard.setData(ClipboardData(text: u));
                if (context.mounted) toast(context, 'Ссылка скопирована — вставьте её в Claude');
              },
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: const Tx('Скопировать ссылку для Claude'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Tx('Коннектор включён'),
              value: on,
              onChanged: busy || store.checking ? null : (v) => _load(v),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 4),
      const Muted('Что видит Claude', size: 13),
      for (final i in _see)
        Container(
          margin: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(12)),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              title: Tx(i.$1, style: TextStyle(fontWeight: kMid, fontSize: 15)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              expandedAlignment: Alignment.centerLeft,
              children: [Tx(i.$2, style: const TextStyle(fontSize: 14, height: 1.45))],
            ),
          ),
        ),
      const Padding(padding: EdgeInsets.only(top: 10), child: Muted('Изменить или удалить через коннектор ничего нельзя.', size: 13)),
    ]);
  }
}
