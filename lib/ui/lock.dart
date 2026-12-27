import '../i18n.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../models.dart';

import '../store.dart';
import 'common.dart';
import 'frame.dart';

enum PinMode { set, enter, change }

/// PIN приложения: запасной способ входа (установка, ввод, смена).
class PinScreen extends StatefulWidget {
  final PinMode mode;
  final VoidCallback? onDone;
  const PinScreen({super.key, required this.mode, this.onDone});
  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String pin = '';
  String? first;
  late bool oldOk = store.data.pin == null; // PIN ещё нет — сразу задаём новый
  String msg = '';

  String get title {
    switch (widget.mode) {
      case PinMode.enter:
        return 'Введите PIN';
      case PinMode.set:
        return first == null ? 'Придумайте PIN из 4 цифр' : 'Повторите PIN';
      case PinMode.change:
        if (!oldOk) return 'Введите текущий PIN';
        return first == null ? 'Новый PIN' : 'Повторите новый PIN';
    }
  }

  Future<void> _complete() async {
    final p = pin;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    setState(() => pin = '');
    if (widget.mode == PinMode.enter) {
      if (store.checkPin(p)) {
        widget.onDone?.call();
      } else {
        setState(() => msg = 'Неверный PIN');
      }
      return;
    }
    if (widget.mode == PinMode.change && !oldOk) {
      if (store.checkPin(p)) {
        setState(() {
          oldOk = true;
          msg = '';
        });
      } else {
        setState(() => msg = 'Неверный PIN');
      }
      return;
    }
    if (first == null) {
      setState(() {
        first = p;
        msg = '';
      });
      return;
    }
    if (first != p) {
      setState(() {
        first = null;
        msg = 'PIN не совпал, попробуйте ещё раз';
      });
      return;
    }
    await store.setPin(p);
    if (!mounted) return;
    if (widget.mode == PinMode.change) {
      Navigator.pop(context);
      toast(context, 'PIN сохранён');
    } else {
      widget.onDone?.call();
    }
  }

  void _key(String k) {
    if (k == 'del') {
      if (pin.isNotEmpty) setState(() => pin = pin.substring(0, pin.length - 1));
      return;
    }
    if (pin.length >= 4) return;
    setState(() {
      pin += k;
      msg = '';
    });
    if (pin.length == 4) _complete();
  }

  @override
  Widget build(BuildContext context) {
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'del'];
    return Scaffold(
      appBar: widget.mode == PinMode.change ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Tx('Vault', style: TextStyle(fontSize: 34, fontWeight: kThin)),
              Muted(whoLine(), size: 15),
              const SizedBox(height: 28),
              Tx(title, style: const TextStyle(fontSize: 17)),
              const SizedBox(height: 16),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: 12,
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < pin.length ? accent(context) : null,
                      border: Border.all(color: i < pin.length ? accent(context) : muted(context)),
                    ),
                  ),
              ]),
              SizedBox(height: 28, child: Center(child: Tx(msg, style: TextStyle(color: errC(context))))),
              SizedBox(
                width: 260,
                child: GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 1.35,
                  children: [
                    for (final k in keys)
                      k.isEmpty
                          ? const SizedBox()
                          : TextButton(
                              onPressed: () => _key(k),
                              child: k == 'del'
                                  ? const Icon(Icons.backspace_outlined)
                                  : Tx(k, style: TextStyle(fontSize: 26, fontWeight: kThin)),
                            ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}


/// Кто вошёл: имя и роль (если вход на сервер выполнен).
String whoLine() {
  if (!store.loggedIn) return '';
  final r = rightsNames[store.role] ?? '';
  return [store.myName, r].where((x) => x.isNotEmpty).join(' · ');
}

/// Вход в приложение: отпечаток пальца или лицо (или код разблокировки телефона).
/// PIN приложения — только запасной, если включён в настройках.
class LockScreen extends StatefulWidget {
  final VoidCallback onDone;
  const LockScreen({super.key, required this.onDone});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final auth = LocalAuthentication();
  bool busy = false, supported = true, pin = false;
  String msg = '';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      supported = await auth.isDeviceSupported();
    } catch (_) {
      supported = false;
    }
    if (!mounted) return;
    if (!supported) {
      // На телефоне нет ни отпечатка, ни блокировки экрана — остаётся PIN приложения.
      setState(() => pin = true);
      return;
    }
    setState(() {});
    _bio();
  }

  Future<void> _bio() async {
    if (busy) return;
    setState(() {
      busy = true;
      msg = '';
    });
    try {
      final ok = await auth.authenticate(localizedReason: 'Вход в Vault');
      if (!mounted) return;
      if (ok) {
        widget.onDone();
        return;
      }
      setState(() => msg = 'Не получилось. Попробуйте ещё раз.');
    } catch (e) {
      if (mounted) setState(() => msg = txf('Отпечаток сейчас недоступен. {0}', [store.data.pin != null ? tx('Можно войти по PIN.') : tx('Попробуйте ещё раз.')]));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (pin) {
      return PinScreen(mode: store.data.pin == null ? PinMode.set : PinMode.enter, onDone: widget.onDone);
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Tx('Vault', style: TextStyle(fontSize: 34, fontWeight: kThin)),
              Muted(whoLine(), size: 15),
              const SizedBox(height: 40),
              IconButton.filledTonal(
                iconSize: 56,
                padding: const EdgeInsets.all(22),
                onPressed: busy ? null : _bio,
                icon: const Icon(Icons.fingerprint),
              ),
              const SizedBox(height: 14),
              const Tx('Отпечаток пальца или лицо', style: TextStyle(fontSize: 16)),
              SizedBox(height: 40, child: Center(child: Tx(msg, textAlign: TextAlign.center, style: TextStyle(color: errC(context))))),
              if (store.data.pin != null) TextButton(onPressed: () => setState(() => pin = true), child: const Tx('Войти по PIN приложения')),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Ещё → Вход: PIN приложения как запасной способ.
class LockSettingsScreen extends StatelessWidget {
  const LockSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Вход в приложение')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) => ListView(padding: const EdgeInsets.all(16), children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Tx('Вход по отпечатку пальца'),
              subtitle: const Tx('Или по лицу. Если не срабатывает — код разблокировки телефона'),
              value: store.data.bio == null || store.data.bio == 'on',
              onChanged: (v) async {
                if (!v) return store.setBio('off');
                if (await bioCheck()) {
                  await store.setBio('on');
                } else if (c.mounted) {
                  toast(c, 'Отпечаток не подтверждён — вход не включён');
                }
              },
            ),
            const Muted('Спрашивается только после полного закрытия приложения. Свернуть, опустить шторку или выключить экран — можно.', size: 13),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Tx('Запасной PIN приложения'),
              subtitle: const Tx('Свой код из 4 цифр на случай, если отпечаток недоступен'),
              value: store.data.pin != null,
              onChanged: (v) async {
                if (v) {
                  Navigator.push(c, VRoute(builder: (_) => const PinScreen(mode: PinMode.change)));
                } else {
                  await store.clearPin();
                }
              },
            ),
            if (store.data.pin != null)
              LineRow(onTap: () => Navigator.push(c, VRoute(builder: (_) => const PinScreen(mode: PinMode.change))), left: const Tx('Сменить PIN'), right: Icon(Icons.chevron_right, color: muted(c))),
          ]),
        ),
      );
}


/// Проверить отпечаток (или лицо) один раз.
Future<bool> bioCheck() async {
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) return false;
    return await auth.authenticate(localizedReason: tx('Вход в Vault'));
  } catch (_) {
    return false;
  }
}

/// После входа: один раз предложить вход по отпечатку (по желанию).
bool _bioAsked = false;
Future<void> askBio(BuildContext context) async {
  if (_bioAsked || !store.loggedIn || store.checking || store.data.bio != 'ask') return;
  _bioAsked = true;
  bool ok = false;
  try {
    ok = await LocalAuthentication().isDeviceSupported();
  } catch (_) {}
  if (!ok) {
    await store.setBio('off');
    return;
  }
  if (!context.mounted) return;
  final yes = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      icon: Icon(Icons.fingerprint, size: 36, color: accent(c)),
      title: const Tx('Входить по отпечатку пальца?'),
      content: const Tx('Приложение будет открываться по отпечатку пальца или лицу — никто другой не откроет его на вашем телефоне. Включить или выключить можно в любой момент: Ещё → Вход в приложение.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Tx('Не сейчас')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Tx('Включить')),
      ],
    ),
  );
  if (yes == true && await bioCheck()) {
    await store.setBio('on');
    if (context.mounted) toast(context, 'Вход по отпечатку включён');
  } else {
    await store.setBio('off');
  }
}
