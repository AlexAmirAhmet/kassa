import 'package:flutter/services.dart';

import 'models.dart';

// Связь с телефоном: звонок сразу, чат в мессенджере, приложение imo.
const _ch = MethodChannel('vault/link');

Future<bool> _go(String m, Map<String, String> a) async {
  try {
    return await _ch.invokeMethod<bool>(m, a) ?? false;
  } catch (_) {
    return false;
  }
}

String digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

/// Звонок сразу (первый раз телефон спросит разрешение).
Future<bool> callNow(String number) => _go('call', {'n': number.trim()});

Future<bool> openUrl(String url) => _go('open', {'u': url});

Future<bool> openApp(String pkg) => _go('app', {'p': pkg});

/// Номер телефона для «1» / «2».
String? phoneOf(Person p, String ref) {
  final ph = p.phones;
  final i = int.tryParse(ref);
  if (i == null || i < 1 || i > ph.length) return null;
  return ph[i - 1];
}

/// Открыть контакт: звонок, чат WhatsApp или Telegram, приложение imo, ссылку.
Future<bool> openContact(Person p, Contact c) async {
  switch (c.t) {
    case 'tel':
      return callNow(c.v);
    case 'wa':
      final n = phoneOf(p, c.v);
      return n == null ? false : openUrl('https://wa.me/${digits(n)}');
    case 'tg':
      final v = c.v.trim();
      if (v.startsWith('@') || (v.isNotEmpty && int.tryParse(v) == null)) return openUrl('https://t.me/${v.replaceFirst('@', '')}');
      final n = phoneOf(p, v);
      return n == null ? false : openUrl('https://t.me/+${digits(n)}');
    case 'imo':
      return openApp('com.imo.android.imoim');
    default:
      final v = c.v.trim();
      if (v.isEmpty) return false;
      return openUrl(v.contains('://') ? v : 'https://$v');
  }
}


/// Ссылка из приглашения (vault://invite/КОД), с которой открыли приложение.
Future<String?> inviteLink() async {
  try {
    final u = await _ch.invokeMethod<String>('initial');
    if (u == null) return null;
    final m = RegExp(r'invite/([A-Za-z0-9-]{8,9})').firstMatch(u);
    return m?.group(1);
  } catch (_) {
    return null;
  }
}
