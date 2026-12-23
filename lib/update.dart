import 'dart:convert';
import 'dart:io';

/// Номер сборки и адрес сервера обновлений приходят из сборки (CI),
/// в коде их нет.
const int kBuild = int.fromEnvironment('BUILD', defaultValue: 0);
const String kVersionName =
    String.fromEnvironment('VERSION_NAME', defaultValue: 'dev');
const String kUpdateUrl = String.fromEnvironment('UPDATE_URL');

/// Страница «Скачать» (https, Let's Encrypt): тот же сервер, порт 8445.
String get kDownloadUrl => '${kUpdateUrl.replaceFirst('http://', 'https://').replaceFirst(':8088', ':8445')}/';

class UpdateInfo {
  final int build;
  final String name;
  final String apk;
  final String sha256;
  final String notes;

  const UpdateInfo({
    required this.build,
    required this.name,
    required this.apk,
    required this.sha256,
    required this.notes,
  });

  factory UpdateInfo.fromJson(Map<String, dynamic> j) => UpdateInfo(
        build: (j['build'] as num?)?.toInt() ?? 0,
        name: (j['name'] ?? '').toString(),
        apk: (j['apk'] ?? '').toString(),
        sha256: (j['sha256'] ?? '').toString(),
        notes: (j['notes'] ?? '').toString(),
      );

  bool isNewerThan(int current) => apk.isNotEmpty && build > current;

  String apkUrl(String base) =>
      '${base.endsWith('/') ? base.substring(0, base.length - 1) : base}/$apk';
}

Future<UpdateInfo> fetchUpdateInfo(String base) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final b = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    final uri = Uri.parse(
        '$b/version.json?t=${DateTime.now().millisecondsSinceEpoch}');
    final req = await client.getUrl(uri);
    final res = await req.close().timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw HttpException('Сервер ответил ${res.statusCode}');
    }
    final body = await res.transform(utf8.decoder).join();
    return UpdateInfo.fromJson(jsonDecode(body) as Map<String, dynamic>);
  } finally {
    client.close(force: true);
  }
}
