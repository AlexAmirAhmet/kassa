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
  final int t; // когда вышла сборка
  final List<(int, int)> rel; // последние сборки: номер, время выхода

  const UpdateInfo({
    this.t = 0,
    this.rel = const [],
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
        t: (j['t'] as num?)?.toInt() ?? 0,
        rel: [
          for (final r in (j['rel'] as List? ?? const []))
            if (r is List && r.length == 2 && r[0] is num && r[1] is num) ((r[0] as num).toInt(), (r[1] as num).toInt()),
        ],
      );

  /// Когда вышла первая сборка новее текущей: от неё считается срок «Частоты обновлений».
  int firstNewT(int current) {
    final ts = [for (final (b, t) in rel) if (b > current && t > 0) t];
    if (ts.isEmpty) return t;
    ts.sort();
    return ts.first;
  }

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

/// Частота обновлений (сборка 41): администратор получает сразу; остальные — через d дней после выхода
/// первой новой сборки, или сразу после «Отправить всем сейчас». null — можно обновляться, иначе — с какого времени.
int? updateDueAt(UpdateInfo i, {required bool admin, required Map? upd, int? now, int current = kBuild}) {
  if (admin || upd == null) return null;
  final d = (upd['d'] as num?)?.toInt() ?? 0;
  if (d <= 0) return null;
  final first = i.firstNewT(current);
  if (first <= 0) return null;
  final force = (upd['now'] as num?)?.toInt() ?? 0;
  if (force >= first) return null;
  final due = first + d * 86400000;
  return (now ?? DateTime.now().millisecondsSinceEpoch) >= due ? null : due;
}
