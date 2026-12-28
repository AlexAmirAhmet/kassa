import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'i18n.dart';
import 'store.dart';
import 'ui/frame.dart';

// Уведомления менеджеру через Firebase (сборка 34): новая заявка, ответ на вопрос, просьба исправить.
// Ключи проекта приходят из сборки (CI берёт их с нашего сервера). Без них уведомлений просто нет.

const _apiKey = String.fromEnvironment('FCM_API_KEY');
const _appId = String.fromEnvironment('FCM_APP_ID');
const _sender = String.fromEnvironment('FCM_SENDER');
const _project = String.fromEnvironment('FCM_PROJECT');

bool get pushConfigured => _apiKey.isNotEmpty && _appId.isNotEmpty && _sender.isNotEmpty && _project.isNotEmpty;

String? _token;
String _sentFor = '';
bool _asked = false;

Future<void> initPush() async {
  if (!pushConfigured) return;
  try {
    await Firebase.initializeApp(options: const FirebaseOptions(apiKey: _apiKey, appId: _appId, messagingSenderId: _sender, projectId: _project));
    final m = FirebaseMessaging.instance;
    _token = await m.getToken();
    m.onTokenRefresh.listen((t) {
      _token = t;
      _sentFor = '';
      _register();
    });
    // Открыли приложение нажатием на уведомление.
    final first = await m.getInitialMessage();
    if (first != null) _open(first);
    FirebaseMessaging.onMessageOpenedApp.listen(_open);
    // Приложение открыто: короткая подсказка сверху и сразу свежие данные.
    FirebaseMessaging.onMessage.listen((msg) {
      store.syncNow();
      final n = msg.notification;
      final id = msg.data['op'] as String?;
      msgKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text([n?.title, n?.body].whereType<String>().join(' · ')),
          action: id == null || id.isEmpty ? null : SnackBarAction(label: tx('Открыть'), onPressed: () => pendingOpen.value = id),
        ));
    });
    store.addListener(_register);
    _register();
  } catch (_) {
    // Нет Google-сервисов или связи с ними — приложение работает без уведомлений.
  }
}

void _open(RemoteMessage msg) {
  final id = msg.data['op'] as String?;
  if (id != null && id.isNotEmpty) pendingOpen.value = id;
}

/// Сообщить серверу адрес телефона — один раз на вход и язык.
void _register() {
  final t = _token;
  if (t == null || !store.loggedIn || store.checking || store.demo) return;
  // Разрешение на уведомления спрашиваем у менеджера (и замещающего) и у администратора (остаток ушёл в минус): остальным их не шлём.
  if (!_asked && (store.isTreasurer || store.isAdmin)) {
    _asked = true;
    FirebaseMessaging.instance.requestPermission().then<void>((_) {}, onError: (Object _) {});
  }
  final key = '${store.sync.login}|$appLang|$t';
  if (key == _sentFor) return;
  _sentFor = key;
  store.pushReg(t, appLang);
}
