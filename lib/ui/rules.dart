import 'package:flutter/material.dart';

import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';

// Правила кассы (сборка 38, решение 28.12): пока только на русском.
// Каждый при первом входе после обновления отмечает «Прочитал», администратор видит, кто прочитал.

/// Версия правил — время выхода текста (28.12.2026). Поменяли текст — поставили новое время, и все прочитают заново.
const kRulesVer = 1798398000000;

const kRules = <(String, String)>[
  ('«Из кассы» — только реально взятое из сейфа', 'Записываем только те деньги, которые взяли из сейфа, и сразу, в тот же момент.'),
  ('Сейф закрыт — «Занял у коллеги»', 'Если сейф был закрыт и деньги на работу дал коллега, в записи выбираем «Откуда деньги → Занял у коллеги». Сейф не меняется, компания вернёт коллеге из сейфа. Личный долг коллеге в кассу не записываем.'),
  ('Менеджер подтверждает только то, что видел', 'Финансовый менеджер подтверждает запись, только если сам выдал деньги или видел своими глазами. Иначе — «На уточнение».'),
  ('Ошиблись — сразу «Просьба исправить»', 'Не ждём: открываем запись и нажимаем «Просьба исправить» с причиной.'),
  ('Пересчёт сейфа каждый вечер', 'Финансовый менеджер пересчитывает сейф каждый вечер перед уходом и записывает пересчёт в Vault.'),
];

bool rulesRead(Person? p) => (p?.rulesAck ?? 0) >= kRulesVer;

class RulesScreen extends StatelessWidget {
  final bool ask; // открыто после входа: внизу «Прочитал», назад не уйти
  const RulesScreen({super.key, this.ask = false});

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !ask,
        child: Scaffold(
          appBar: AppBar(title: const Tx('Правила кассы'), automaticallyImplyLeading: !ask),
          body: AnimatedBuilder(
            animation: store,
            builder: (context, _) {
              final d = store.data;
              final me = d.person(store.me);
              return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                if (ask) const Padding(padding: EdgeInsets.only(bottom: 8), child: Muted('Прочитайте правила и нажмите «Прочитал» внизу.', size: 14)),
                for (var i = 0; i < kRules.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 26, child: Tx('${i + 1}.', style: TextStyle(fontWeight: kMid))),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(kRules[i].$1, style: TextStyle(fontSize: 16, fontWeight: kMid)),
                          const SizedBox(height: 4),
                          Text(kRules[i].$2, style: const TextStyle(fontSize: 15, height: 1.35)),
                        ]),
                      ),
                    ]),
                  ),
                const SizedBox(height: 20),
                if (!store.demo && me != null && !rulesRead(me))
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: () async {
                      await store.ackRules();
                      if (ask && context.mounted) Navigator.pop(context);
                    },
                    child: const Tx('Прочитал'),
                  )
                else if (me != null && rulesRead(me))
                  Muted(txf('Вы прочитали: {0}', [when(me.rulesAck!)]), size: 13),
                if (store.isAdmin) ...[
                  const H2('Кто прочитал'),
                  for (final p in d.people.where((p) => p.st == 'on'))
                    LineRow(
                      left: Tx(p.n),
                      right: rulesRead(p) ? Muted(when(p.rulesAck!), size: 13) : Tx('не прочитал', style: TextStyle(fontSize: 13, color: warnC(context))),
                    ),
                ],
              ]);
            },
          ),
        ),
      );
}

bool _rulesShown = false;

/// После входа: кто ещё не прочитал правила — открыть их один раз за запуск.
Future<void> askRules(BuildContext context) async {
  if (_rulesShown || !store.loggedIn || store.checking || store.demo) return;
  final me = store.data.person(store.me);
  if (me == null || rulesRead(me)) return;
  _rulesShown = true;
  await Navigator.push(context, VRoute(builder: (_) => const RulesScreen(ask: true)));
}
