import 'package:flutter/material.dart';

import '../store.dart';
import '../sync.dart';
import 'common.dart';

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
  bool busy = false;
  String err = '';

  Future<void> _go() async {
    if (login.text.trim().isEmpty || code.text.trim().isEmpty) {
      setState(() => err = 'Введите логин и код');
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      await store.login(login.text, code.text);
      if (!mounted) return;
      final m = ScaffoldMessenger.of(context);
      if (widget.onDone != null) {
        widget.onDone!();
      } else {
        Navigator.pop(context);
      }
      m.showSnackBar(const SnackBar(content: Text('Вход выполнен'), behavior: SnackBarBehavior.floating));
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
            const SizedBox(height: 24),
            const Text('Вход на сервер', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w300)),
            const SizedBox(height: 6),
            const Muted('Логин и код выдаёт администратор. После входа операции сохраняются на сервере и не потеряются вместе с телефоном.', size: 15),
            const FieldLabel('Логин'),
            TextField(controller: login, autocorrect: false, enableSuggestions: false, decoration: const InputDecoration(hintText: 'например, merdan')),
            const FieldLabel('Код'),
            TextField(controller: code, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: '6 цифр')),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err, style: TextStyle(color: errC(context)))),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: busy ? null : _go,
              child: Text(busy ? 'Вхожу…' : 'Войти'),
            ),
            if (widget.onLater != null)
              TextButton(onPressed: busy ? null : widget.onLater, child: const Text('Позже, работать без сервера')),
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
      text = s.sync.lastOk == 0 ? 'нет связи' : 'нет связи · ${hm(s.sync.lastOk)}';
      col = errC(context);
    } else if (s.syncError.isNotEmpty) {
      text = 'ошибка';
      col = errC(context);
    } else {
      text = s.sync.dirty.isEmpty ? 'онлайн' : 'онлайн · ждёт ${s.sync.dirty.length}';
      col = accent(context);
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
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ServerScreen())),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Text(text, style: const TextStyle(fontSize: 13)),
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
        appBar: AppBar(title: const Text('Сервер')),
        body: AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final s = store;
            if (!serverConfigured) {
              return const Padding(padding: EdgeInsets.all(16), child: Muted('Сервер учёта в этой сборке не настроен.', size: 15));
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              KV('Вход', s.loggedIn ? '${s.sync.name ?? ''} (${s.sync.login ?? ''})' : 'не выполнен'),
              KV('Связь', s.syncing ? 'синхронизация…' : (s.online == false ? 'нет связи' : (s.online == true ? 'есть' : 'не проверяли'))),
              KV('Последняя', s.sync.lastOk == 0 ? 'ещё не было' : when(s.sync.lastOk)),
              KV('Не отправлено', '${s.sync.dirty.length}'),
              if (s.syncError.isNotEmpty) KV('Ошибка', s.syncError),
              const SizedBox(height: 20),
              if (s.loggedIn) ...[
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: s.syncing ? null : () => store.syncNow(),
                  child: const Text('Синхронизировать сейчас'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: c,
                      builder: (dc) => AlertDialog(
                        title: const Text('Выйти с сервера?'),
                        content: Text(s.sync.dirty.isEmpty
                            ? 'Данные останутся в телефоне. Чтобы снова синхронизировать, понадобятся логин и код.'
                            : 'Не отправлено операций: ${s.sync.dirty.length}. Они останутся в телефоне и уйдут после следующего входа.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('Отмена')),
                          FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Text('Выйти')),
                        ],
                      ),
                    );
                    if (ok == true) await store.logout();
                  },
                  child: const Text('Выйти с сервера'),
                ),
              ] else
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const LoginScreen())),
                  child: const Text('Войти на сервер'),
                ),
              const SizedBox(height: 16),
              const Muted('Без интернета операции копятся в телефоне и уходят на сервер, как только появится связь. Фото чеков пока хранятся только в телефоне.', size: 13),
            ]);
          },
        ),
      );
}
