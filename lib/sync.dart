import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Адрес сервера учёта и отпечаток его сертификата приходят из сборки (CI).
const String kApiUrl = String.fromEnvironment('API_URL');
const String kCertSha = String.fromEnvironment('CERT_SHA256');
bool get serverConfigured => kApiUrl.isNotEmpty && kCertSha.isNotEmpty;

class ApiException implements Exception {
  final int code;
  final String message;
  ApiException(this.code, this.message);
  @override
  String toString() => message;
}

/// Соединение только с нашим сервером: сертификат сверяется по отпечатку.
HttpClient _client() {
  final c = HttpClient(context: SecurityContext(withTrustedRoots: false))
    ..connectionTimeout = const Duration(seconds: 12)
    ..idleTimeout = const Duration(seconds: 5);
  c.badCertificateCallback = (cert, host, port) => sha256.convert(cert.der).toString() == kCertSha.toLowerCase();
  return c;
}

/// Демо-режим — отдельная комната: запросы на запись сервер не видит, отвечает сам телефон.
bool apiDemo = false;
Future<Map<String, dynamic>> Function(String path, Map<String, dynamic> body)? apiDemoAnswer;
const _demoReads = {'/api/photo/get', '/api/xls/get', '/api/arch/get', '/api/users', '/api/online', '/api/backup/get', '/api/trainer'}; // итог тренажёра — единственное, что уходит из демо

Future<Map<String, dynamic>> apiPost(String path, Map<String, dynamic> body, {String? token, String? as}) async {
  if (apiDemo && !_demoReads.contains(path)) {
    final f = apiDemoAnswer;
    if (f == null) throw ApiException(403, 'В демо это действие не выполняется');
    return f(path, body);
  }
  final c = _client();
  try {
    final req = await c.postUrl(Uri.parse('$kApiUrl$path')).timeout(const Duration(seconds: 15));
    req.headers.contentType = ContentType.json;
    if (token != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    if (as != null) req.headers.set('X-As', as);
    if (apiDemo) req.headers.set('X-Demo', '1'); // сервер записи из демо не принимает
    final bytes = utf8.encode(jsonEncode(body));
    req.contentLength = bytes.length; // без этого тело уходит частями и сервер видит пустой запрос
    req.add(bytes);
    final res = await req.close().timeout(const Duration(seconds: 60));
    // ответ тоже ждём не вечно: связь может подвиснуть на середине, тогда синхронизация зависала навсегда
    final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 60));
    Map<String, dynamic> j;
    try {
      j = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(res.statusCode, 'Сервер ответил непонятно (${res.statusCode})');
    }
    if (res.statusCode != 200) throw ApiException(res.statusCode, (j['error'] ?? 'Ошибка ${res.statusCode}').toString());
    return j;
  } finally {
    c.close(force: true);
  }
}

/// Состояние связи с сервером. Хранится отдельно от данных кассы.
class SyncState {
  String? token;
  String? login;
  String? name;
  String? role;
  String? person;
  String? realRole; // роль по входу (для режима проверки)
  String? as; // режим проверки: чьими глазами смотрит администратор
  String? lastLogin;
  String? epoch;
  int seq = 0;
  int lastOk = 0;
  String space = 'work'; // work — рабочее пространство роли, self — «Сотрудник»
  Set<String> dirty = {};
  Set<String> photosUp = {}; // фото чеков, которые ещё не ушли на сервер

  Map<String, dynamic> toJson() => {
        'token': token,
        'login': login,
        'name': name,
        'role': role,
        'person': person,
        'realRole': realRole,
        'as': as,
        'lastLogin': lastLogin,
        'epoch': epoch,
        'photosUp': photosUp.toList(),
        'seq': seq,
        'lastOk': lastOk,
        'space': space,
        'dirty': dirty.toList(),
      };

  static SyncState fromJson(Map m) => SyncState()
    ..token = m['token'] as String?
    ..login = m['login'] as String?
    ..name = m['name'] as String?
    ..role = m['role'] as String?
    ..person = m['person'] as String?
    ..realRole = m['realRole'] as String?
    ..as = m['as'] as String?
    ..lastLogin = m['lastLogin'] as String?
    ..photosUp = ((m['photosUp'] as List?) ?? []).map((e) => e.toString()).toSet()
    ..epoch = m['epoch'] as String?
    ..seq = (m['seq'] as num?)?.toInt() ?? 0
    ..lastOk = (m['lastOk'] as num?)?.toInt() ?? 0
    ..space = (m['space'] as String?) ?? 'work'
    ..dirty = ((m['dirty'] as List?) ?? []).map((e) => e.toString()).toSet();
}
