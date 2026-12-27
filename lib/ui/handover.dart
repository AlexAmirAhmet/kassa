import 'package:flutter/material.dart';

import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';

// «Передать должность» (утверждённое демо 27.12): менеджер всегда один.

const _rights = [
  ('Подтверждать заявки сотрудников', 'Проверяет каждую заявку: «Подтвердить» или «На уточнение» с вопросом. Напоминает дооформить записи из диктофона. Исправляет подтверждённые записи через «Исправить ошибку», если запись уже в отчёте — исправление ждёт «да» CEO.'),
  ('Касса: «В кассу» и «Из кассы»', 'Записывает всё, что приходит в сейф и уходит из него: выручка, от CEO, из другой кассы, расходы компании, на обмен, для другого, возврат долга компании. Может записывать за себя и за других людей («Записываю за»).'),
  ('Обмен валют', 'Записывает обмен у доллариста: сколько отдали, сколько получили, курс сделки. Подтверждает возвраты с обмена от сотрудников.'),
  ('Зарплата и месячные лимиты', 'Выдаёт зарплату из сейфа. Видит месячные лимиты, балансы и долги сверх лимита.'),
  ('Займы в кассу', 'Записывает новые займы, возвращает их частями или целиком, следит за сроками.'),
  ('Курс дня', 'Вписывает курс доллара к манату в течение дня. Курс видят все, по нему считаются подсказки и обмены.'),
  ('Пересчёт сейфа', 'Пересчитывает наличные и сверяет факт с расчётом. Расхождение сразу видит CEO.'),
  ('Отчёты Excel и отчёт CEO', 'Проверяет и утверждает автоотчёты Excel за неделю, месяц, квартал, год. Отправляет отчёт CEO.'),
  ('Люди', 'Добавляет новых сотрудников и приглашает их по ссылке. Права выбирает только администратор.'),
  ('Ответственность', 'С момента передачи и до возврата за деньги в сейфе и все записи отвечает замещающий. Каждое его действие помечено «замещал {0}», после возвращения {0} видит всё, что было сделано.'),
];

String _dmy(String d) {
  final x = DateTime.tryParse(d);
  return x == null ? d : '${two(x.day)}.${two(x.month)}.${x.year}';
}

/// Кому можно передать: активные люди со входом, кроме себя и администратора.
List<Person> handCandidates() {
  final d = store.data;
  return d.people.where((p) => p.id != store.me && p.st == 'on' && p.rights != 'admin' && p.id != 'me').toList()..sort((a, b) => a.n.compareTo(b.n));
}

class HandoverScreen extends StatefulWidget {
  const HandoverScreen({super.key});
  @override
  State<HandoverScreen> createState() => _HandoverScreenState();
}

class _HandoverScreenState extends State<HandoverScreen> {
  final q = TextEditingController(), note = TextEditingController();
  String? who;
  String to = 'date';
  DateTime? until;
  String err = '';
  bool busy = false;

  Future<void> _pickDate() async {
    final n = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: DateTime(n.year, n.month, n.day), lastDate: DateTime(n.year + 1, 12, 31), initialDate: until ?? DateTime(n.year, n.month, n.day).add(const Duration(days: 7)));
    if (d != null) setState(() => until = d);
  }

  Future<void> _go() async {
    if (who == null || (to == 'date' && until == null)) {
      setState(() => err = who == null ? 'Выберите, кому передать' : 'Выберите последний день замены');
      return;
    }
    if (!guardOk(context)) return;
    setState(() => busy = true);
    final u = to == 'date' ? '${until!.year}-${two(until!.month)}-${two(until!.day)}' : null;
    await store.handOver(who!, u, note.text);
    if (!mounted) return;
    toast(context, txf('Должность передана: {0}', [store.data.nm(who!)]));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final d = store.data, cs = Theme.of(context).colorScheme;
    final s = q.text.trim().toLowerCase();
    final hits = s.isEmpty ? <Person>[] : handCandidates().where((p) => p.n.toLowerCase().contains(s)).toList();
    return Scaffold(
      appBar: AppBar(title: const Tx('Передать должность')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        const Muted('С момента передачи и до возврата менеджер — тот, кому вы передали.'),
        const FieldLabel('Кому'),
        if (who != null)
          Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(border: Border.all(color: cs.primary), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(child: Tx(d.nm(who!), style: const TextStyle(fontSize: 16))),
              TextButton(onPressed: () => setState(() {
                who = null;
                q.clear();
              }), child: const Tx('Изменить')),
            ]),
          )
        else ...[
          TextField(controller: q, decoration: InputDecoration(hintText: tx('начните писать имя')), onChanged: (_) => setState(() => err = '')),
          if (hits.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(12)),
              child: Column(children: [
                for (final p in hits)
                  ListTile(
                    dense: true,
                    title: Tx(p.n, style: const TextStyle(fontSize: 16)),
                    subtitle: p.r.isEmpty ? null : Tx(p.r),
                    onTap: () => setState(() {
                      who = p.id;
                      err = '';
                    }),
                  ),
              ]),
            )
          else if (s.isNotEmpty)
            const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Никого не нашлось', size: 13)),
        ],
        const FieldLabel('До какого числа'),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: const Tx('До даты'), selected: to == 'date', onSelected: (_) => setState(() => to = 'date')),
          ChoiceChip(label: const Tx('До отмены'), selected: to == 'cancel', onSelected: (_) => setState(() => to = 'cancel')),
        ]),
        if (to == 'date') ...[
          const FieldLabel('Последний день замены'),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), alignment: Alignment.centerLeft),
            onPressed: _pickDate,
            icon: const Icon(Icons.event_outlined),
            label: Tx(until == null ? 'Выбрать дату' : '${two(until!.day)}.${two(until!.month)}.${until!.year}'),
          ),
        ] else
          const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Пока вы сами не нажмёте «Вернуть должность»', size: 13)),
        const SizedBox(height: 14),
        Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: cs.onSurface.withValues(alpha: 0.25))),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.push(context, VRoute(builder: (_) => const RightsScreen())),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                const Expanded(child: Tx('Ознакомиться с правами и обязанностями', style: TextStyle(fontSize: 15))),
                Icon(Icons.chevron_right, color: muted(context)),
              ]),
            ),
          ),
        ),
        const FieldLabel('Комментарий'),
        TextField(controller: note, maxLength: 200, decoration: InputDecoration(hintText: tx('например: отпуск, болею'), counterText: '')),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Tx(err, style: TextStyle(color: errC(context)))),
        const SizedBox(height: 16),
        FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: busy ? null : _go, child: const Tx('Передать должность')),
      ]),
    );
  }
}

class RightsScreen extends StatelessWidget {
  const RightsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Права и обязанности')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          const Muted('Всё это переходит к замещающему целиком. Нажмите на пункт — подробности.'),
          for (final r in _rights)
            Container(
              margin: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(border: Border.all(color: lineC(context)), borderRadius: BorderRadius.circular(12)),
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Tx(r.$1, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedAlignment: Alignment.centerLeft,
                  children: [Text(txf(r.$2, [store.myName]), style: const TextStyle(fontSize: 14, height: 1.45))],
                ),
              ),
            ),
        ]),
      );
}

/// У передавшего в «Ещё»: карточка и «Вернуть должность».
class PausedCard extends StatelessWidget {
  const PausedCard({super.key});
  @override
  Widget build(BuildContext context) {
    final h = store.data.hand!;
    final until = h['until'] as String?;
    final note = (h['note'] ?? '').toString();
    final t0 = (h['t0'] as num?)?.toInt();
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(border: Border.all(color: factGreen(context)), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Tx(txf('Вы передали должность: {0}', [store.data.nm(h['to'] as String)]), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
        const SizedBox(height: 4),
        Muted([
          if (t0 != null) txf('с {0}', ['${day(t0)} ${hm(t0)}']),
          until == null ? tx('до отмены') : txf('до {0} включительно', [_dmy(until)]),
          if (note.isNotEmpty) note,
        ].join(' · '), size: 13),
        const SizedBox(height: 6),
        Muted(txf('Сейчас менеджер — {0}: он отвечает за всё. Ваши права на паузе.', [store.data.nm(h['to'] as String)]), size: 13),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), foregroundColor: sysBlue(context), side: BorderSide(color: sysBlue(context))),
          onPressed: () async {
            if (!guardOk(context)) return;
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Tx('Вернуть должность?'),
                content: Tx(txf('{0} перестанет быть менеджером, ваши права вернутся сразу.', [store.data.nm(h['to'] as String)])),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Tx('Отмена')),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: const Tx('Вернуть')),
                ],
              ),
            );
            if (ok == true) {
              await store.handBack();
              if (context.mounted) toast(context, 'Должность возвращена');
            }
          },
          child: const Tx('Вернуть должность'),
        ),
      ]),
    );
  }
}

/// Строка в «Ещё» у менеджера.
Widget handoverRow(BuildContext context) => LineRow(
      onTap: () => Navigator.push(context, VRoute(builder: (_) => const HandoverScreen())),
      left: const TwoLine('Передать должность', 'Кто заменяет вас, когда вас нет'),
      right: Icon(Icons.chevron_right, color: muted(context)),
    );
