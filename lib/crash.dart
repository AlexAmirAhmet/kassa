import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Ловушка падений: любая ошибка записывается в файл и показывается на экране,
/// чтобы прислать скриншот без журналов Android.
class Crash {
  static File? _file;

  static Future<void> install() async {
    try {
      _file = File('${(await getApplicationSupportDirectory()).path}/crash.txt');
    } catch (_) {}
    FlutterError.onError = (d) {
      record('${d.exceptionAsString()}\n${d.stack ?? ''}');
      FlutterError.presentError(d);
    };
    PlatformDispatcher.instance.onError = (e, s) {
      record('$e\n$s');
      return true;
    };
    ErrorWidget.builder = (d) => Material(
          color: const Color(0xFF2A0F10),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Text('Ошибка — пришлите скриншот:\n\n${d.exceptionAsString()}',
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ),
        );
  }

  static void record(String text) {
    final f = _file;
    if (f == null) return;
    try {
      f.writeAsStringSync('Flutter:\n${text.length > 6000 ? text.substring(0, 6000) : text}');
    } catch (_) {}
  }

  /// Текст прошлого падения (и файл удаляется), либо null.
  static Future<String?> takeLast() async {
    final f = _file;
    if (f == null || !await f.exists()) return null;
    final t = await f.readAsString();
    try {
      await f.delete();
    } catch (_) {}
    return t.trim().isEmpty ? null : t;
  }
}

/// Экран «Касса закрылась с ошибкой»: текст, скопировать, продолжить.
class CrashScreen extends StatelessWidget {
  const CrashScreen({super.key, required this.text, required this.onContinue});
  final String text;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Прошлый раз «Касса» закрылась с ошибкой',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                const SizedBox(height: 6),
                const Text('Сделайте скриншот этого экрана и пришлите разработчику.'),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    child: SelectableText(text, style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => Clipboard.setData(ClipboardData(text: text)),
                  child: const Text('Скопировать текст ошибки'),
                ),
                const SizedBox(height: 8),
                FilledButton(onPressed: onContinue, child: const Text('Продолжить')),
              ],
            ),
          ),
        ),
      );
}
