import 'package:flutter/material.dart';

import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import '../sync.dart';
import '../trainer.dart';
import 'common.dart';
import 'cash.dart' show kInGreen, kOutRed;
import 'frame.dart';

/// Роль тренажёра: какое меню у человека на экране.
String trainRole() {
  if (store.selfSpace) return 'employee';
  final r = store.role;
  return const {'treasurer', 'ceo', 'admin'}.contains(r) ? r : 'employee';
}

/// «Ещё → Тренажёр»: список заданий своей роли, пройдено N из M.
class TrainerScreen extends StatelessWidget {
  final String? openQuiz;
  const TrainerScreen({super.key, this.openQuiz});

  @override
  Widget build(BuildContext context) {
    if (openQuiz != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final t = trainer.tasks.where((t) => t.id == openQuiz).firstOrNull;
        if (t != null && context.mounted) showQuiz(context, t);
      });
    }
    return Scaffold(
      appBar: AppBar(),
      body: AnimatedBuilder(
        animation: Listenable.merge([store, trainer]),
        builder: (c, _) {
          trainer.role = trainRole();
          final ts = trainer.tasks;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
            const H1('Тренажёр'),
            if (!store.demo) ...[
              const Muted('Задания делаются на настоящих экранах Vault, в демо-копии: ничего не уходит в учёт.'),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => store.enterDemo(),
                child: const Tx('Начать в демо'),
              ),
              const SizedBox(height: 16),
            ] else
              Muted(txf('Пройдено {0} из {1}', [trainer.passed, ts.length])),
            const SizedBox(height: 8),
            for (final (i, t) in ts.indexed)
              LineRow(
                onTap: !store.demo
                    ? null
                    : () {
                        if (t.quiz) {
                          showQuiz(c, t);
                        } else {
                          trainer.start(t);
                          Navigator.of(c).popUntil((r) => r.isFirst);
                        }
                      },
                left: TwoLine('${i + 1}. ${tx(t.title)}', t.quiz ? tx('Вопрос') : tx('Задание')),
                right: trainer.res[t.id] == true
                    ? const Icon(Icons.check, color: kInGreen)
                    : trainer.res[t.id] == false
                        ? Icon(Icons.close, color: muted(c))
                        : Icon(Icons.chevron_right, color: muted(c)),
              ),
            if (store.isAdmin && !store.checking)
              LineRow(
                onTap: () => Navigator.push(c, VRoute(builder: (_) => const TrainerResultsScreen())),
                left: const TwoLine('Кто прошёл', 'Итоги тренажёра всех людей'),
                right: Icon(Icons.chevron_right, color: muted(c)),
              ),
            const SizedBox(height: 12),
            const Muted('Результат увидит администратор: Ещё → Тренажёр → кто прошёл.', size: 13),
          ]);
        },
      ),
    );
  }
}

/// Вопрос с вариантами: ответ, затем объяснение.
Future<void> showQuiz(BuildContext context, TrainTask t) async {
  int? pick;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final done = pick != null;
        final ok = pick == t.answer;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Muted(tx(t.title), size: 13),
            const SizedBox(height: 6),
            Text(tx(t.question!), style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 14),
            for (final (i, o) in t.options.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    alignment: Alignment.centerLeft,
                    side: BorderSide(color: done && i == pick ? (ok ? kInGreen : kOutRed) : edgeC(c), width: done && i == pick ? 2 : edgeW(c)),
                    foregroundColor: Theme.of(c).colorScheme.onSurface,
                  ),
                  onPressed: done
                      ? null
                      : () {
                          trainer.answer(t, i);
                          set(() => pick = i);
                        },
                  child: Text(tx(o), style: const TextStyle(fontSize: 15)),
                ),
              ),
            if (done) ...[
              const SizedBox(height: 4),
              Row(children: [
                Icon(ok ? Icons.check : Icons.close, color: ok ? kInGreen : kOutRed),
                const SizedBox(width: 8),
                Tx(ok ? 'Верно' : 'Не совсем так', style: const TextStyle(fontSize: 17)),
              ]),
              const SizedBox(height: 6),
              Text(tx(t.explain), style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 14),
              Row(children: [
                SheetBack(() => Navigator.pop(c)),
                const Spacer(),
                if (!ok) TextButton(onPressed: () => set(() => pick = null), child: const Tx('Ещё раз')),
                FilledButton(onPressed: () => Navigator.pop(c), child: const Tx('Продолжить')),
              ]),
            ] else
              Align(alignment: Alignment.centerLeft, child: SheetBack(() => Navigator.pop(c))),
          ]),
        );
      },
    ),
  );
}

/// Плашка задания сверху на всех экранах (только в демо, пока идёт задание).
class TrainerBar extends StatefulWidget {
  final Widget child;
  const TrainerBar({super.key, required this.child});
  @override
  State<TrainerBar> createState() => _TrainerBarState();
}

class _TrainerBarState extends State<TrainerBar> {
  bool hint = false;
  String? last;

  void _toList() {
    trainer.stop();
    navKey.currentState?.popUntil((r) => r.isFirst);
    navKey.currentState?.push(VRoute(builder: (_) => const TrainerScreen()));
  }

  void _next(TrainTask t) {
    final ts = trainer.tasks;
    final i = ts.indexWhere((x) => x.id == t.id);
    final n = ts.skip(i + 1).where((x) => trainer.res[x.id] != true).firstOrNull ?? ts.skip(i + 1).firstOrNull;
    if (n == null) return _toList();
    if (n.quiz) {
      trainer.stop();
      navKey.currentState?.popUntil((r) => r.isFirst);
      navKey.currentState?.push(VRoute(builder: (_) => TrainerScreen(openQuiz: n.id)));
      return;
    }
    navKey.currentState?.popUntil((r) => r.isFirst);
    trainer.start(n);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([store, trainer]),
        builder: (c, _) {
          final t = trainer.cur;
          if (t != null && !store.demo) {
            WidgetsBinding.instance.addPostFrameCallback((_) => trainer.stop());
          }
          if (t == null || !store.demo) return widget.child;
          if (last != t.id) {
            last = t.id;
            hint = false;
          }
          final mq = MediaQuery.of(c);
          final v = trainer.verdict;
          final cs = Theme.of(c).colorScheme;
          final n = trainer.tasks.indexWhere((x) => x.id == t.id) + 1;
          final bar = Material(
            color: cs.surfaceContainerHigh,
            child: SafeArea(
              bottom: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: mq.size.height * 0.42),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Muted(txf('Тренажёр · задание {0}', [n]), size: 12),
                    const SizedBox(height: 2),
                    if (v == null) ...[
                      Text(tx(t.text), style: const TextStyle(fontSize: 15)),
                      if (hint) Padding(padding: const EdgeInsets.only(top: 6), child: Muted(txf('Подсказка: {0}', [tx(t.hint)]), size: 13)),
                      Row(children: [
                        TextButton(onPressed: () => setState(() => hint = !hint), child: const Tx('Подсказка')),
                        const Spacer(),
                        TextButton(onPressed: _toList, child: const Tx('К заданиям')),
                      ]),
                    ] else ...[
                      Row(children: [
                        Icon(v.isEmpty ? Icons.check : Icons.close, color: v.isEmpty ? kInGreen : kOutRed, size: 20),
                        const SizedBox(width: 6),
                        Tx(v.isEmpty ? 'Верно' : 'Не совсем так', style: const TextStyle(fontSize: 16)),
                      ]),
                      if (v.isEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(tx(t.title), style: const TextStyle(fontSize: 14))),
                      for (final e in v) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• ${tx(e)}', style: const TextStyle(fontSize: 14))),
                      if (v.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Muted(txf('Подсказка: {0}', [tx(t.hint)]), size: 13)),
                      Wrap(alignment: WrapAlignment.end, children: [
                        TextButton(onPressed: _toList, child: const Tx('К заданиям')),
                        if (v.isNotEmpty)
                          TextButton(
                              onPressed: () {
                                navKey.currentState?.popUntil((r) => r.isFirst);
                                trainer.start(t);
                              },
                              child: const Tx('Начать задание заново')),
                        TextButton(onPressed: () => _next(t), child: const Tx('Следующее задание')),
                      ]),
                    ],
                  ]),
                ),
              ),
            ),
          );
          return Column(children: [
            bar,
            Expanded(child: MediaQuery(data: mq.removePadding(removeTop: true).removeViewPadding(removeTop: true), child: widget.child)),
          ]);
        },
      );
}

/// Администратор: кто прошёл тренажёр.
class TrainerResultsScreen extends StatefulWidget {
  const TrainerResultsScreen({super.key});
  @override
  State<TrainerResultsScreen> createState() => _TrainerResultsState();
}

class _TrainerResultsState extends State<TrainerResultsScreen> {
  List<Map>? rows;
  String? err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await apiPost('/api/trainer', {'list': true}, token: store.sync.token);
      if (mounted) setState(() => rows = [for (final x in (r['rows'] as List? ?? [])) x as Map]);
    } catch (e) {
      if (mounted) setState(() => err = e.toString());
    }
  }

  static const _roleName = {'employee': 'Сотрудник', 'treasurer': 'Финансовый менеджер', 'ceo': 'CEO', 'admin': 'Администратор'};

  @override
  Widget build(BuildContext context) {
    final d = store.data;
    final byP = <String, (Set<String>, int, int, String)>{};
    for (final x in rows ?? const <Map>[]) {
      final p = (x['p'] ?? '').toString(), task = (x['task'] ?? '').toString(), ok = x['ok'] == true;
      final t = (x['t'] as num?)?.toInt() ?? 0;
      final cur = byP[p] ?? (<String>{}, 0, 0, (x['role'] ?? '').toString());
      if (ok) cur.$1.add(task);
      byP[p] = (cur.$1, cur.$2 + (ok ? 0 : 1), cur.$3 > t ? cur.$3 : t, cur.$4);
    }
    int total(String role) => trainTasks(role, d, '').length;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
        const H1('Кто прошёл'),
        if (err != null) Muted(err!),
        if (rows == null && err == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (rows != null && byP.isEmpty) const Muted('Пока никто не проходил тренажёр'),
        for (final e in byP.entries)
          LineRow(
            left: TwoLine(d.nm(e.key), '${tx(_roleName[e.value.$4] ?? '')} · ${when(e.value.$3)}'),
            right: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              Text('${e.value.$1.length} / ${total(e.value.$4)}', style: const TextStyle(fontSize: 18)),
              if (e.value.$2 > 0) Muted(txf('Ошибок: {0}', [e.value.$2]), size: 12),
            ]),
          ),
        Align(alignment: Alignment.centerLeft, child: SheetBack(() => Navigator.pop(context))),
      ]),
    );
  }
}
