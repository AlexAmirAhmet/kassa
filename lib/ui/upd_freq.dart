import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';
import '../update.dart';
import 'common.dart';
import 'frame.dart';

/// «Ещё → Частота обновлений» (администратор, демо утверждено 28.12): администратор получает сборку сразу,
/// остальные — через выбранный срок; «Отправить всем сейчас» — для срочного исправления.
class UpdateFreqScreen extends StatefulWidget {
  const UpdateFreqScreen({super.key});
  @override
  State<UpdateFreqScreen> createState() => _UpdateFreqState();
}

class _UpdateFreqState extends State<UpdateFreqScreen> {
  UpdateInfo? info;
  int own = 5;
  bool custom = false, saving = false;
  String err = '';

  Map get upd => store.data.cfg['upd'] is Map ? store.data.cfg['upd'] as Map : const {};
  int get days => (upd['d'] as num?)?.toInt() ?? 0;

  @override
  void initState() {
    super.initState();
    custom = ![0, 1, 3, 7].contains(days);
    if (custom) own = days;
    if (kUpdateUrl.isNotEmpty) {
      fetchUpdateInfo(kUpdateUrl).then((i) {
        if (mounted) setState(() => info = i);
      }).catchError((_) {});
    }
  }

  Future<void> _save(int d, {bool? now}) async {
    setState(() {
      saving = true;
      err = '';
    });
    try {
      await store.setUpdFreq(d, now: now);
    } catch (e) {
      err = saveErr(e);
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final d = days;
            final i = info;
            final sentNow = i != null && ((upd['now'] as num?)?.toInt() ?? 0) >= i.firstNewT(i.build);
            final due = i == null ? null : updateDueAt(i, admin: false, upd: upd, current: i.build - 1);
            String others() {
              if (i == null) return '—';
              if (d == 0 || sentNow) return tx('сразу');
              return due == null ? tx('уже доступна') : day(due);
            }

            Widget chip(String label, int v, {bool isCustom = false}) {
              final on = isCustom ? custom : (!custom && d == v);
              return Padding(
                padding: const EdgeInsets.only(right: 6, bottom: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    side: BorderSide(color: on ? sysBlue(c) : muted(c).withValues(alpha: 0.4)),
                    foregroundColor: on ? sysBlue(c) : Theme.of(c).colorScheme.onSurface,
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: saving
                      ? null
                      : () {
                          setState(() => custom = isCustom);
                          _save(isCustom ? own : v);
                        },
                  child: Tx(label, style: const TextStyle(fontSize: 14)),
                ),
              );
            }

            return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
              const H1('Частота обновлений'),
              const Muted('Ты получаешь обновление сразу, как только сборка готова. Остальным — по сроку ниже.'),
              const FieldLabel('Остальным приходит'),
              Wrap(children: [
                chip('Сразу', 0),
                chip('Через день', 1),
                chip('Раз в 3 дня', 3),
                chip('Раз в неделю', 7),
                chip('Свой срок', own, isCustom: true),
              ]),
              if (custom) ...[
                const FieldLabel('Свой срок, дней'),
                Row(children: [
                  IconButton.outlined(onPressed: saving || own <= 1
                          ? null
                          : () {
                              setState(() => own--);
                              _save(own);
                            }, icon: const Icon(Icons.remove)),
                  SizedBox(width: 48, child: Text('$own', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22))),
                  IconButton.outlined(onPressed: saving || own >= 60
                          ? null
                          : () {
                              setState(() => own++);
                              _save(own);
                            }, icon: const Icon(Icons.add)),
                  const SizedBox(width: 10),
                  const Muted('от 1 до 60', size: 13),
                ]),
              ],
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(border: Border.all(color: edgeC(c), width: edgeW(c)), borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Muted('Сейчас', size: 13),
                  const SizedBox(height: 6),
                  _row(tx('Готова сборка'), i == null ? '—' : '${i.build}${i.t > 0 ? ' · ${day(i.t)}' : ''}'),
                  _row(tx('У тебя'), tx('сразу')),
                  _row(tx('У остальных'), others()),
                  if (i != null && d > 0 && !sentNow && due != null)
                    Padding(padding: const EdgeInsets.only(top: 8), child: Muted(txf('Если до {0} выйдет ещё сборка, придёт сразу последняя.', [day(due)]), size: 13)),
                ]),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: saving ? null : () => _save(d, now: !sentNow),
                child: Tx(sentNow ? 'Отменить отправку всем' : 'Отправить всем сейчас'),
              ),
              const SizedBox(height: 6),
              const Muted('Для срочного исправления: обновление придёт всем сразу, без ожидания срока.', size: 13),
              if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: TextStyle(color: Theme.of(c).colorScheme.error))),
              Align(alignment: Alignment.centerLeft, child: SheetBack(() => Navigator.pop(context))),
            ]);
          },
        ),
      );

  Widget _row(String a, String b) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(children: [Expanded(child: Text(a, style: const TextStyle(fontSize: 15))), Text(b, style: const TextStyle(fontSize: 15))]),
      );
}
