import 'package:flutter/material.dart';

import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import 'common.dart';

/// «Откуда деньги» (сборка 42, демо «colleague-loans» утверждено 30.12): «Из сейфа» или «Занял у коллеги».
/// Имя — руками (любое, даже не из Vault), под полем подсказки из списка людей.
/// Займ у коллеги идёт отдельно от кассы: сейф, журнал кассы и итоги отчётов его не видят.
class LentPick {
  bool col = false;
  final name = TextEditingController();
  String err = '';

  /// Можно ли занять у коллеги для такой записи: только деньги «из кассы».
  static bool fits(Op o) => const {T.take, T.sal, T.ceo}.contains(o.type) && o.amt.any((x) => x.a < 0) && o.pur != 'Обмен';

  List<Widget> build(BuildContext context, void Function(VoidCallback) set, {required String who, String? cur, bool showSafe = true}) => [
        const FieldLabel('Откуда деньги'),
        Chips(
          opts: const ['safe', 'col'],
          value: col ? 'col' : 'safe',
          label: (k) => k == 'safe' ? tx('Из сейфа') : tx('Занял у коллеги'),
          onSel: (v) => set(() {
            col = v == 'col';
            err = '';
          }),
        ),
        if (!col && showSafe && cur != null) Padding(padding: const EdgeInsets.only(top: 6), child: Muted(txf('В сейфе сейчас: {0}', [money(store.safeNow()[cur] ?? 0, cur)]), size: 13)),
        if (col) ...nameField(context, set, who: who),
      ];

  List<Widget> nameField(BuildContext context, void Function(VoidCallback) set, {required String who}) {
    final q = name.text.trim().toLowerCase();
    final sug = q.isEmpty
        ? const <Person>[]
        : store.data.people.where((p) => p.st == 'on' && p.id != who && p.n.toLowerCase().startsWith(q) && p.n.toLowerCase() != q).take(6).toList();
    return [
      const FieldLabel('У кого заняли'),
      TextField(
        controller: name,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => set(() => err = ''),
        decoration: InputDecoration(hintText: tx('имя'), errorText: err.isEmpty ? null : err),
      ),
      if (sug.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in sug)
              ActionChip(
                label: Text(p.n),
                onPressed: () => set(() {
                  name.text = p.n;
                  name.selection = TextSelection.collapsed(offset: p.n.length);
                }),
              ),
          ]),
        ),
      Padding(padding: const EdgeInsets.only(top: 6), child: const Muted('Запишется в «Займы у коллег», в кассу не попадёт', size: 13)),
    ];
  }

  /// Перед записью: если «Занял у коллеги» — проставить займ. Возвращает текст ошибки или null.
  String? apply(Op o, void Function(VoidCallback) set) {
    if (!col) return null;
    final e = applyName(o, name.text);
    if (e != null) set(() => err = tx(e));
    return e;
  }

  /// Проставить займ у коллеги по имени: человек из Vault — подтвердит «Дал», иначе имя как вписали.
  static String? applyName(Op o, String raw) {
    final n = raw.trim();
    if (n.isEmpty) return 'Напишите, у кого заняли';
    if (!fits(o)) return 'Здесь занять у коллеги нельзя';
    final who = o.type == T.ceo && o.via != null ? o.via! : o.who;
    final p = store.data.people.where((p) => p.st == 'on' && p.n.trim().toLowerCase() == n.toLowerCase()).firstOrNull;
    if (p != null && p.id == who) return 'Нельзя занять у самого себя';
    o
      ..cl = true
      ..lentBy = p?.id
      ..lender = p == null ? n : null
      ..lentAck = false;
    return null;
  }
}
