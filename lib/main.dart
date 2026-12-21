import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';

import 'update.dart';

void main() => runApp(const KassaApp());

const _accent = Color(0xFF7EA9FF);

class KassaApp extends StatelessWidget {
  const KassaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0D0E10),
      colorScheme: const ColorScheme.dark(primary: _accent),
      useMaterial3: true,
    );
    final light = ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF5F5F3),
      colorScheme: const ColorScheme.light(primary: Color(0xFF2459D6)),
      useMaterial3: true,
    );
    return MaterialApp(
      title: 'Касса',
      debugShowCheckedModeBanner: false,
      theme: light,
      darkTheme: dark,
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  UpdateInfo? _info;
  String _status = '';
  bool _checking = false;
  bool _updating = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (kUpdateUrl.isEmpty) {
      setState(() => _status = 'Сервер обновлений не настроен в этой сборке.');
      return;
    }
    setState(() {
      _checking = true;
      _status = 'Проверяю обновления…';
    });
    try {
      final info = await fetchUpdateInfo(kUpdateUrl);
      setState(() {
        _info = info.isNewerThan(kBuild) ? info : null;
        _status = _info == null ? 'У вас последняя версия.' : '';
      });
    } catch (e) {
      setState(() => _status = 'Не удалось проверить обновления. Проверьте интернет.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _update() {
    final info = _info;
    if (info == null) return;
    setState(() {
      _updating = true;
      _progress = 0;
      _status = 'Скачиваю…';
    });
    OtaUpdate()
        .execute(
          info.apkUrl(kUpdateUrl),
          destinationFilename: 'kassa-update.apk',
          sha256checksum: info.sha256.isEmpty ? null : info.sha256,
        )
        .listen((e) {
      final s = e.status.name;
      setState(() {
        if (s == 'DOWNLOADING') {
          final p = double.tryParse(e.value ?? '');
          _progress = p == null ? null : p / 100;
          _status = 'Скачиваю… ${e.value ?? ''}%';
        } else if (s == 'INSTALLING' || s.startsWith('INSTALL')) {
          _progress = 1;
          _status = 'Файл проверен. Подтвердите установку.';
          _updating = false;
        } else if (s == 'CHECKSUM_ERROR') {
          _status = 'Файл повреждён при скачивании. Попробуйте ещё раз.';
          _updating = false;
        } else if (s == 'PERMISSION_NOT_GRANTED_ERROR') {
          _status = 'Разрешите приложению устанавливать обновления и нажмите ещё раз.';
          _updating = false;
        } else if (s.endsWith('ERROR') || s == 'CANCELED') {
          _status = 'Не получилось обновить ($s). Попробуйте ещё раз.';
          _updating = false;
        }
      });
    }, onError: (_) {
      setState(() {
        _status = 'Не получилось обновить. Попробуйте ещё раз.';
        _updating = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final muted = t.colorScheme.onSurface.withValues(alpha: 0.6);
    final info = _info;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              Text('Касса',
                  style: t.textTheme.displaySmall
                      ?.copyWith(fontWeight: FontWeight.w300)),
              const SizedBox(height: 6),
              Text('Версия $kVersionName · сборка $kBuild',
                  style: TextStyle(color: muted)),
              const SizedBox(height: 4),
              Text('Пробная сборка: проверяем обновления.',
                  style: TextStyle(color: muted)),
              const Spacer(),
              if (info != null) ...[
                Text('Доступна версия ${info.name}',
                    style: t.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w400)),
                if (info.notes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(info.notes, style: TextStyle(color: muted)),
                ],
                const SizedBox(height: 16),
              ],
              if (_updating) ...[
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 12),
              ],
              if (_status.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(_status, style: TextStyle(color: muted)),
                ),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: info != null
                    ? FilledButton(
                        onPressed: _updating ? null : _update,
                        child: const Text('Обновить'),
                      )
                    : OutlinedButton(
                        onPressed: _checking ? null : _check,
                        child: const Text('Проверить обновления'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
