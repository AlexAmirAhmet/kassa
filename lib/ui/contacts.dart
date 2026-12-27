import '../i18n.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../link.dart';
import '../models.dart';
import '../store.dart';
import 'common.dart';

// Вкладка «Связь»: CEO, менеджер, администратор — онлайн, звонок, мессенджеры.
// У каждого своя записная книжка (видна только ему, хранится в его аккаунте на сервере).
// Стартовый набор — номера, которые внёс администратор; дальше каждый меняет у себя.

const kCnTypes = ['tel', 'wa', 'tg', 'imo', 'oth'];
const kCnNames = {'tel': 'Телефон', 'wa': 'WhatsApp', 'tg': 'Telegram', 'imo': 'imo', 'oth': 'Другое'};
const kPinMax = 4;

Color callGreen(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? const Color(0xFF5CC98B) : const Color(0xFF1F9A5B);

/// «+» и правка — у всех: каждый правит свою записную книжку.
bool canEditContacts(Person p) => true;

/// Копия человека для экрана: с контактами из моей записной книжки.
Person contactView(Person p) => Person(id: p.id, n: p.n, r: p.r, st: p.st, rights: p.rights, cn: [...store.data.contactsOf(p)]);

/// «● онлайн» — зелёный (исключение из правила цвета, 25.12).
Color onlineGreen(BuildContext c) => callGreen(c);

class ContactsTab extends StatefulWidget {
  const ContactsTab({super.key});
  @override
  State<ContactsTab> createState() => _ContactsTabState();
}

class _ContactsTabState extends State<ContactsTab> {
  Set<String> on = {};
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await store.onlineNow();
      if (mounted) setState(() => on = s);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    const order = {'ceo': 0, 'treasurer': 1, 'admin': 2};
    final ps = [
      for (final p in store.data.people.where((p) => p.st == 'on' && order.containsKey(p.rights)).toList()..sort((a, b) => order[a.rights]!.compareTo(order[b.rights]!))) contactView(p),
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        const H1('Связь'),
        Muted(store.editsStartSet ? 'Стартовые номера для всех: каждый может поменять у себя' : 'Ваша записная книжка: эти номера видите только вы', size: 13),
        for (final p in ps) _row(context, p),
        if (ps.isEmpty) const Padding(padding: EdgeInsets.only(top: 24), child: Center(child: Muted('Пока никого нет'))),
      ]),
    );
  }

  Widget _row(BuildContext context, Person p) {
    final online = on.contains(p.id);
    final pinned = p.cn.where((c) => c.pin).take(kPinMax).toList();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lineC(context)))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => _person(context, p),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Tx(p.n, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
            statusLine(context, p, online),
          ]),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in pinned) ContactButton(p, c),
          if (canEditContacts(p))
            SizedBox(
              width: 56,
              height: 48,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: () => addContact(context, p),
                child: Icon(Icons.add, size: 22, color: muted(context)),
              ),
            ),
          if (pinned.isEmpty && !canEditContacts(p)) const Padding(padding: EdgeInsets.only(top: 4), child: Muted('Номера ещё не внесены', size: 13)),
        ]),
      ]),
    );
  }

  void _person(BuildContext context, Person p) => sheet(
        context,
        (c) => StatefulBuilder(
          builder: (c, set) {
            final edit = canEditContacts(p);
            Future<void> save(List<Contact> cn) async {
              await store.saveContacts(p, cn);
              set(() {});
              if (mounted) setState(() {});
            }

            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Tx(p.n, style: const TextStyle(fontSize: 22)),
              statusLine(context, p, on.contains(p.id)),
              const SizedBox(height: 8),
              for (var i = 0; i < p.cn.length; i++)
                LineRow(
                  onTap: () => openContact(p, p.cn[i]),
                  left: Tx(contactLabel(p, p.cn[i])),
                  right: !edit
                      ? Icon(Icons.chevron_right, color: muted(context))
                      : Row(mainAxisSize: MainAxisSize.min, children: [
                          TextButton(
                            onPressed: () {
                              final cn = [...p.cn];
                              if (!cn[i].pin && cn.where((x) => x.pin).length >= kPinMax) {
                                toast(c, txf('На строке уже {0}', [kPinMax]));
                                return;
                              }
                              cn[i] = Contact(cn[i].t, cn[i].v, !cn[i].pin);
                              save(cn);
                            },
                            child: Tx(p.cn[i].pin ? 'закреплён' : 'закрепить', style: TextStyle(color: p.cn[i].pin ? accent(context) : muted(context))),
                          ),
                          IconButton(
                            tooltip: tx('Убрать'),
                            onPressed: () => save([...p.cn]..removeAt(i)),
                            icon: Icon(Icons.close, size: 18, color: muted(context)),
                          ),
                        ]),
                ),
              if (p.cn.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Muted('Контактов пока нет')),
              if (!store.editsStartSet && store.data.pcn.containsKey(p.id))
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () async {
                      await store.resetContacts(p);
                      set(() {});
                      if (mounted) setState(() {});
                    },
                    child: Tx('Вернуть номера администратора', style: TextStyle(color: muted(context), fontSize: 13)),
                  ),
                ),
              if (edit) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    await addContact(context, p);
                    set(() {});
                  },
                  icon: const Icon(Icons.add),
                  label: const Tx('Добавить контакт'),
                ),
              ],
            ]);
          },
        ),
      );
}

/// «● онлайн · должность» зелёным целиком или «○ офлайн · должность» серым целиком.
Widget statusLine(BuildContext c, Person p, bool online) {
  final pos = p.r.trim().isNotEmpty ? p.r.trim() : tx(rightsNames[p.rights] ?? '');
  return Text('${online ? '● ${tx(tx('онлайн'))}' : '○ ${tx(tx('офлайн'))}'} · $pos', style: TextStyle(fontSize: 13, color: online ? onlineGreen(c) : muted(c)));
}

String contactLabel(Person p, Contact c) {
  final name = tx(kCnNames[c.t] ?? c.t);
  switch (c.t) {
    case 'tel':
      final i = p.phones.indexOf(c.v.trim()) + 1;
      return '$name ${i > 0 ? '$i · ' : ''}${c.v}';
    case 'wa':
    case 'tg':
      final n = phoneOf(p, c.v);
      return n != null ? '$name · ${tx(tx('номер'))} ${c.v}' : '$name · ${c.v}';
    default:
      return c.v.isEmpty ? name : '$name · ${c.v}';
  }
}

/// Кнопка контакта 56×48: зелёная трубка с номером, значок WhatsApp, Telegram, imo.
class ContactButton extends StatelessWidget {
  final Person p;
  final Contact c;
  const ContactButton(this.p, this.c, {super.key});
  @override
  Widget build(BuildContext context) {
    Widget icon;
    switch (c.t) {
      case 'tel':
        final i = p.phones.indexOf(c.v.trim()) + 1;
        icon = Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.call_outlined, size: 22, color: callGreen(context)),
          if (i > 0) Text('$i', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        ]);
        break;
      case 'wa':
        // Значка WhatsApp в Flutter больше нет: пузырь с трубкой.
        icon = SizedBox(
          width: 24,
          height: 24,
          child: Stack(alignment: Alignment.center, children: [
            Icon(Icons.mode_comment_outlined, size: 24, color: callGreen(context)),
            Padding(padding: const EdgeInsets.only(bottom: 2), child: Icon(Icons.call, size: 11, color: callGreen(context))),
          ]),
        );
        break;
      case 'tg':
        icon = Icon(Icons.telegram, size: 24, color: accent(context));
        break;
      case 'imo':
        icon = const Text('imo', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600));
        break;
      default:
        icon = Icon(Icons.link, size: 22, color: muted(context));
    }
    return SizedBox(
      width: 56,
      height: 48,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), foregroundColor: Theme.of(context).colorScheme.onSurface),
        onPressed: () async {
          final ok = await openContact(p, c);
          if (!ok && context.mounted) toast(context, c.t == 'wa' || c.t == 'tg' ? 'Не открылось: проверьте номер или установите приложение' : 'Не удалось открыть');
        },
        child: icon,
      ),
    );
  }
}

/// «+»: новый контакт. WhatsApp и Telegram берут номер 1 или 2, Telegram — ещё ник @.
Future<void> addContact(BuildContext context, Person p) async {
  var t = p.phones.isEmpty ? 'tel' : 'wa', nr = '1';
  var pin = p.cn.where((c) => c.pin).length < kPinMax;
  final v = TextEditingController();
  String err = '';
  await sheet(
    context,
    (c) => StatefulBuilder(
      builder: (c, set) {
        final ph = p.phones;
        final needNum = t == 'wa' || (t == 'tg' && v.text.trim().isEmpty);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Tx(txf('Новый контакт · {0}', [p.n]), style: const TextStyle(fontSize: 22)),
          Chips(opts: kCnTypes, value: t, label: (k) => kCnNames[k]!, onSel: (x) => set(() {
                t = x;
                v.clear();
                err = '';
              })),
          if (t == 'tel') ...[
            const FieldLabel('Номер телефона'),
            TextField(controller: v, keyboardType: TextInputType.phone, decoration: const InputDecoration(hintText: '+993 …')),
            if (ph.length >= 2) const Padding(padding: EdgeInsets.only(top: 6), child: Muted('Номеров уже два: третий будет без цифры на кнопке', size: 13)),
          ],
          if (t == 'wa' || t == 'tg') ...[
            const FieldLabel('По какому номеру'),
            if (ph.isEmpty)
              const Muted('Сначала добавьте телефон', size: 13)
            else
              Chips(opts: [for (var i = 1; i <= ph.length && i <= 2; i++) '$i'], value: nr, label: (k) => txf('Номер {0}', [k]), onSel: (x) => set(() => nr = x)),
            if (t == 'tg') ...[
              const FieldLabel('или ник'),
              TextField(controller: v, decoration: const InputDecoration(hintText: '@…'), onChanged: (_) => set(() {})),
            ],
          ],
          if (t == 'imo') const Padding(padding: EdgeInsets.only(top: 10), child: Muted('imo откроется само приложение — прямо в чат оно не пускает', size: 13)),
          if (t == 'oth') ...[
            const FieldLabel('Ссылка или ник'),
            TextField(controller: v, decoration: InputDecoration(hintText: tx('например, ссылка'))),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: pin,
            onChanged: (x) => set(() => pin = x),
            title: const Tx('Закрепить на строке'),
          ),
          if (err.isNotEmpty) Tx(err, style: TextStyle(color: errC(c))),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: () async {
              String val = v.text.trim();
              if (t == 'tel' && digits(val).length < 5) { set(() => err = tx('Введите номер')); return; }
              if (needNum) {
                if (ph.isEmpty) { set(() => err = tx('Сначала добавьте телефон')); return; }
                val = nr;
              }
              if (t == 'tg' && val.isNotEmpty && !needNum && !val.startsWith('@')) val = '@$val';
              if (t == 'oth' && val.isEmpty) { set(() => err = tx('Введите ссылку или ник')); return; }
              final full = p.cn.where((x) => x.pin).length >= kPinMax;
              await store.saveContacts(p, [...p.cn, Contact(t, val, pin && !full)]);
              if (c.mounted) Navigator.pop(c);
              if (context.mounted) toast(context, pin && full ? txf('Добавлено · на строке уже {0}, остальное по нажатию на имя', [kPinMax]) : 'Контакт добавлен');
            },
            child: const Tx('Добавить'),
          ),
          const Padding(padding: EdgeInsets.only(top: 6), child: Center(child: Muted('один раз — дальше кнопка сразу открывает чат', size: 12))),
        ]);
      },
    ),
  );
}
