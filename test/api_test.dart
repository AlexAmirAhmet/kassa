import 'package:flutter_test/flutter_test.dart';
import 'package:kassa/sync.dart';

// Проверка в CI: приложение (тот же код, что в телефоне) против настоящего сервера.
const _pin = String.fromEnvironment('TEST_PIN');

void main() {
  test('вход и синхронизация с настоящим сервером', () async {
    if (!serverConfigured || _pin.isEmpty) {
      markTestSkipped('нет тестового сервера');
      return;
    }
    final j = await apiPost('/api/login', {'login': 'test', 'pin': _pin});
    final tok = j['token'] as String;
    expect(tok.length, greaterThan(20));
    final s = await apiPost('/api/sync', {
      'since': 0,
      'docs': [
        {'kind': 'op', 'id': 't1', 'body': {'id': 't1', 'note': 'проверка'}}
      ]
    }, token: tok);
    expect(s['accepted'], 1);
    // кроме операции сервер может прислать автоотчёты (xls) — смотрим только операции
    expect((s['docs'] as List).where((d) => d['kind'] == 'op').single['body']['note'], 'проверка');
    await expectLater(apiPost('/api/login', {'login': 'test', 'pin': '000000'}), throwsA(isA<ApiException>()));
  });
}
