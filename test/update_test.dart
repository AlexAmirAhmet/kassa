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
}
