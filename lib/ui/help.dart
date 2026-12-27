import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';
import 'common.dart';
import 'frame.dart';
import 'help_text.dart';

/// Инструкция внутри приложения: общая часть и часть своей роли, на языке приложения.
class HelpScreen extends StatelessWidget {
  /// Только один раздел, например «invite» (как подключить нового человека).
  final String? only;
  const HelpScreen({super.key, this.only});

  @override
  Widget build(BuildContext context) {
    final t = kHelp[appLang] ?? kHelp['ru']!;
    final role = store.uiRole;
    final text = only != null
        ? (t[only] ?? kHelp['ru']![only] ?? '')
        : '${t[role] ?? t['employee']!}${role == 'admin' ? '\n${t['invite'] ?? ''}' : ''}\n${t['all']!}';
    final out = <Widget>[];
    for (final raw in text.split('\n')) {
      final l = raw.trim();
      if (l.isEmpty) continue;
      if (l.startsWith('## ')) {
        out.add(Padding(padding: const EdgeInsets.only(top: 18, bottom: 6), child: Text(l.substring(3), style: TextStyle(fontSize: 20, fontWeight: kMid))));
      } else if (l.startsWith('- ')) {
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 8, right: 10), child: Container(width: 5, height: 5, decoration: BoxDecoration(color: muted(context), shape: BoxShape.circle))),
            Expanded(child: Text(l.substring(2), style: const TextStyle(fontSize: 15, height: 1.4))),
          ]),
        ));
      } else {
        out.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(l, style: TextStyle(fontSize: 15, height: 1.4, color: muted(context)))));
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(tx('Инструкция'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: out),
    );
  }
}
