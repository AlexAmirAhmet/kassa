import '../i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../store.dart';
import '../sync.dart';
import '../link.dart';
import 'common.dart';
import 'frame.dart';

/// Вход на сервер учёта: логин и код от администратора.
class LoginScreen extends StatefulWidget {
  final VoidCallback? onLater;
  final VoidCallback? onDone;
  const LoginScreen({super.key, this.onLater, this.onDone});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final login = TextEditingController(), code = TextEditingController();
  final inviteC = TextEditingController(), code2 = TextEditingController();
  bool inv = false; // вход по приглашению
  bool busy = false;
  bool show = false;
  String err = '';

  String note = '';

  @override
  void initState() {
    super.initState();
    code.addListener(() => setState(() {}));
    // Открыли ссылку из приглашения — код уже вписан.
    inviteLink().then((c) {
      if (c != null && mounted) _toInvite(c, 'Код приглашения из ссылки уже вписан. Придумайте свой код входа.');
    });
  }

  /// Код приглашения попал не в то поле — переносим в «Код приглашения».
  void _toInvite(String raw, [String msg = 'Это код приглашения — перенесли его в поле «Код приглашения».']) {
    final c = fmtInvite(raw);
    setState(() {
      inv = true;
      err = '';
      note = msg;
      if (c.isNotEmpty) inviteC.text = c;
    });
  }

  Future<void> _openInvite() async {
    setState(() {
      inv = true;
      err = '';
    });
    if (inviteC.text.isNotEmpty) return;
    try {
      final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
      final m = RegExp(r'\b[A-Za-z0-9]{4}-[A-Za-z0-9]{4}\b').firstMatch(t);
      if (m != null && RegExp(r'[A-Za-z]').hasMatch(m.group(0)!) && mounted) {
        setState(() {
          inviteC.text = m.group(0)!.toUpperCase();
          note = 'Код приглашения вставлен из скопированного сообщения. Проверьте его.';
        });
      }
    } catch (_) {}
  }

  List<TextInputFormatter> _codeFmt() => [InviteCatcher(_toInvite), FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)];

  Future<void> _goInvite() async {
    final i = inviteC.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final k = code.text.replaceAll(RegExp(r'[^0-9]'), ''), k2 = code2.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (i.length != 8) return setState(() => err = txf('Код приглашения — 8 знаков, сейчас {0}', [i.length]));
    if (k.length != 6) return setState(() => err = txf('Свой код — ровно 6 цифр, сейчас {0}', [k.length]));
    if (k != k2) return setState(() => err = 'Коды не совпадают');
    setState(() {
      busy = true;
      err = '';
    });
    final e = await store.loginInvite(i, k);
    if (!mounted) return;
    setState(() => busy = false);
    if (e != null) return setState(() => err = e);
    final m = ScaffoldMessenger.of(context);
    if (widget.onDone != null) {
      widget.onDone!();
    } else {
      Navigator.pop(context);
    }
    m.showSnackBar(const SnackBar(content: Tx('Вход выполнен. Дальше входите своим логином и кодом'), behavior: SnackBarBehavior.floating));
  }

  Future<void> _go() async {
    final l = login.text.replaceAll(RegExp(r'\s'), '').toLowerCase();
    final k = code.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (l.isEmpty) {
      setState(() => err = 'Введите логин');
      return;
    }
    if (k.length != 6) {
      setState(() => err = txf('Код — ровно 6 цифр, сейчас {0}', [k.length]));
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      await store.login(l, k);
      if (!mounted) return;
      final m = ScaffoldMessenger.of(context);
      if (widget.onDone != null) {
        widget.onDone!();
      } else {
        Navigator.pop(context);
      }
      m.showSnackBar(const SnackBar(content: Tx('Вход выполнен'), behavior: SnackBarBehavior.floating));
    } catch (e) {
      if (mounted) setState(() => err = e is ApiException ? e.message : 'Нет связи с сервером. Проверьте интернет.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: widget.onDone == null ? AppBar() : null,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const LangChips(),
            const SizedBox(height: 24),
            Tx('Вход на сервер', style: TextStyle(fontSize: 30, fontWeight: kThin)),
            const SizedBox(height: 6),
            if (inv) ...[
              const Muted('Код приглашения пришёл вам в сообщении вместе со ссылкой на приложение. Свой код входа придумайте сами — его не знает никто.', size: 15),
              if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Tx(note, style: TextStyle(color: accent(context), fontSize: 14))),
              const FieldLabel('Код приглашения'),
              TextField(controller: inviteC, autofocus: inviteC.text.isEmpty, keyboardType: TextInputType.visiblePassword, autocorrect: false, enableSuggestions: false, textCapitalization: TextCapitalization.characters, inputFormatters: [InviteFormatter()], decoration: InputDecoration(hintText: tx('Например: ABCD-EFGH'))),
              const FieldLabel('Придумайте код входа'),
              TextField(controller: code, obscureText: !show, keyboardType: TextInputType.number, inputFormatters: _codeFmt(), decoration: InputDecoration(hintText: tx('6 цифр'), suffixIcon: IconButton(icon: Icon(show ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => show = !show)))),
              const FieldLabel('Повторите код'),
              TextField(controller: code2, obscureText: !show, keyboardType: TextInputType.number, inputFormatters: _codeFmt(), decoration: InputDecoration(hintText: tx('6 цифр'))),
              if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Tx(err, style: TextStyle(color: errC(context)))),
              const SizedBox(height: 20),
              FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: busy ? null : _goInvite, child: Tx(busy ? 'Вхожу…' : 'Войти по приглашению')),
              TextButton(onPressed: () => setState(() { inv = false; err = ''; note = ''; }), child: const Tx('У меня логин и код')),
            ] else ...[
            const Muted('Логин и код выдаёт администратор. После входа операции сохраняются на сервере и не потеряются вместе с телефоном.', size: 15),
            const FieldLabel('Логин'),
            TextField(controller: login, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(hintText: tx('логин от администратора, латиницей'))),
            const FieldLabel('Код'),
            TextField(
              controller: code,
              obscureText: !show,
              keyboardType: TextInputType.number,
              inputFormatters: _codeFmt(),
              decoration: InputDecoration(
                hintText: tx('6 цифр'),
                suffixIcon: IconButton(
                  icon: Icon(show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => show = !show),
                ),
              ),
            ),
            Padding(padding: const EdgeInsets.only(top: 6), child: Muted(txf('Введено цифр: {0} из 6', [code.text.length]), size: 13)),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Tx(err, style: TextStyle(color: errC(context)))),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: busy ? null : _go,
              child: Tx(busy ? 'Вхожу…' : 'Войти'),
            ),
              TextButton(onPressed: _openInvite, child: const Tx('У меня приглашение')),
            ],
            if (widget.onLater != null)
              TextButton(onPressed: busy ? null : widget.onLater, child: const Tx('Позже, работать без сервера')),
          ]),
        ),
      );
}

/// Значок связи в шапке.
class SyncChip extends StatelessWidget {
  const SyncChip({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: store, builder: (c, _) => _chip(c));

  Widget _chip(BuildContext context) {
    if (!serverConfigured) return const SizedBox.shrink();
    final s = store;
    String text;
    Color col;
    if (!s.loggedIn) {
      text = 'не на сервере';
      col = warnC(context);
    } else if (s.syncing) {
      text = 'синхронизация…';
      col = muted(context);
    } else if (s.online == false) {
      text = s.sync.lastOk == 0 ? 'нет связи' : txf('нет связи · {0}', [hm(s.sync.lastOk)]);
      col = errC(context);
    } else if (s.syncError.isNotEmpty) {
      text = 'ошибка';
      col = errC(context);
    } else {
      text = s.sync.dirty.isEmpty ? 'онлайн' : txf('онлайн · ждёт {0}', [s.sync.dirty.length]);
      col = factGreen(context); // «● онлайн» — зелёный (исключение из правила цвета, 25.12)
    }
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: col,
          side: BorderSide(color: col.withValues(alpha: 0.6)),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 36),
        ),
        onPressed: () => Navigator.push(context, VRoute(builder: (_) => const ServerScreen())),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Tx(text, style: const TextStyle(fontSize: 13)),
        ]),
      ),
    );
  }
}

/// Ещё → Сервер: состояние, вход и выход, синхронизация вручную.
class ServerScreen extends StatelessWidget {
  const ServerScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Tx('Сервер')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final s = store;
            if (!serverConfigured) {
              return const Padding(padding: EdgeInsets.all(16), child: Muted('Сервер учёта в этой сборке не настроен.', size: 15));
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              KV('Вход', s.loggedIn ? '${s.sync.name ?? ''} (${s.sync.login ?? ''})' : 'не выполнен'),
              KV('Связь с сервером', s.syncing ? 'синхронизация…' : (s.online == false ? 'нет связи' : (s.online == true ? 'есть' : 'не проверяли'))),
              KV('Последняя', s.sync.lastOk == 0 ? 'ещё не было' : when(s.sync.lastOk)),
              KV('Не отправлено', '${s.sync.dirty.length}'),
              if (s.syncError.isNotEmpty) KV('Ошибка', s.syncError),
              const SizedBox(height: 20),
              if (s.loggedIn) ...[
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: s.syncing ? null : () => store.syncNow(),
                  child: const Tx('Синхронизировать сейчас'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: c,
                      builder: (dc) => AlertDialog(
                        title: const Tx('Выйти с сервера?'),
                        content: Tx(s.sync.dirty.isEmpty
                            ? 'Данные останутся в телефоне. Чтобы снова синхронизировать, понадобятся логин и код.'
                            : txf('Не отправлено операций: {0}. Они останутся в телефоне и уйдут после следующего входа.', [s.sync.dirty.length])),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dc, false), child: const Tx('Отмена')),
                          FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Tx('Выйти')),
                        ],
                      ),
                    );
                    if (ok == true) await store.logout();
                  },
                  child: const Tx('Выйти с сервера'),
                ),
              ] else
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: () => Navigator.push(c, VRoute(builder: (_) => const LoginScreen())),
                  child: const Tx('Войти на сервер'),
                ),
              const SizedBox(height: 16),
              const Muted('Без интернета операции и фото чеков копятся в телефоне и уходят на сервер, как только появится связь.', size: 13),
            ]);
          },
        ),
      );
}


/// «ABCDEFGH» → «ABCD-EFGH».
String fmtInvite(String raw) {
  final t = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (t.length < 8) return t;
  return '${t.substring(0, 4)}-${t.substring(4, 8)}';
}

/// В поле из 6 цифр попали буквы или 8 знаков — это код приглашения.
class InviteCatcher extends TextInputFormatter {
  final void Function(String) onInvite;
  InviteCatcher(this.onInvite);
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final t = newValue.text;
    final letters = RegExp(r'[A-Za-z]').hasMatch(t);
    final digits = t.replaceAll(RegExp(r'[^0-9]'), '').length;
    if (letters || (digits >= 8 && t.length - oldValue.text.length > 1)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onInvite(t));
      return oldValue;
    }
    return newValue;
  }
}

/// Код приглашения: заглавные буквы и цифры, дефис после 4 знаков.
class InviteFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var t = newValue.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (t.length > 8) t = t.substring(0, 8);
    final f = t.length > 4 ? '${t.substring(0, 4)}-${t.substring(4)}' : t;
    return TextEditingValue(text: f, selection: TextSelection.collapsed(offset: f.length));
  }
}
