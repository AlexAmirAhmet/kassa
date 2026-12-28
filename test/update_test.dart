import 'package:flutter_test/flutter_test.dart';
import 'package:kassa/update.dart';

void main() {
  test('читает version.json', () {
    final i = UpdateInfo.fromJson({
      'build': 5,
      'name': '0.1.5',
      'apk': 'kassa-5.apk',
      'sha256': 'abc',
      'notes': 'что нового',
    });
    expect(i.build, 5);
    expect(i.isNewerThan(4), isTrue);
    expect(i.isNewerThan(5), isFalse);
    expect(i.apkUrl('http://x:8088/'), 'http://x:8088/kassa-5.apk');
  });

  test('пустой ответ сервера не считается обновлением', () {
    final i = UpdateInfo.fromJson({'build': 0});
    expect(i.isNewerThan(0), isFalse);
    expect(UpdateInfo.fromJson({'build': 9}).isNewerThan(1), isFalse);
  });

  test('частота обновлений: администратору сразу, остальным через срок от первой новой сборки', () {
    const day = 86400000;
    final i = UpdateInfo.fromJson({
      'build': 42, 'apk': 'vault-42.apk', 't': 10 * day,
      'rel': [[40, 1 * day], [41, 5 * day], [42, 10 * day]],
    });
    expect(i.firstNewT(40), 5 * day);
    expect(i.firstNewT(41), 10 * day);
    final upd = {'d': 3};
    expect(updateDueAt(i, admin: true, upd: upd, now: 5 * day, current: 40), isNull);
    expect(updateDueAt(i, admin: false, upd: null, now: 5 * day, current: 40), isNull);
    expect(updateDueAt(i, admin: false, upd: {'d': 0}, now: 5 * day, current: 40), isNull);
    expect(updateDueAt(i, admin: false, upd: upd, now: 6 * day, current: 40), 8 * day);
    // вышла ещё сборка до срока — срок не сдвигается, придёт сразу последняя
    expect(updateDueAt(i, admin: false, upd: upd, now: 8 * day, current: 40), isNull);
    // «Отправить всем сейчас»
    expect(updateDueAt(i, admin: false, upd: {'d': 7, 'now': 6 * day}, now: 6 * day, current: 40), isNull);
    // старый version.json без времени — не держим
    expect(updateDueAt(UpdateInfo.fromJson({'build': 42, 'apk': 'a'}), admin: false, upd: upd, now: 1, current: 40), isNull);
  });
}
