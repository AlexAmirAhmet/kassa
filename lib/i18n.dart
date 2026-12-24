import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'i18n_core.dart';

export 'i18n_core.dart';

const kLangs = {'ru': 'Русский', 'en': 'English', 'tk': 'Türkmençe', 'uz': 'Oʻzbekcha'};

/// Меняется язык — приложение перерисовывается.
final langN = ValueNotifier<String>('ru');

Future<File> _langFile() async => File('${(await getApplicationDocumentsDirectory()).path}/lang.txt');

Future<void> loadLang() async {
  try {
    final f = await _langFile();
    if (await f.exists()) {
      final v = (await f.readAsString()).trim();
      if (kLangs.containsKey(v)) {
        appLang = v;
        langN.value = v;
      }
    }
  } catch (_) {}
}

Future<void> setLang(String l) async {
  appLang = l;
  langN.value = l;
  try {
    await (await _langFile()).writeAsString(l);
  } catch (_) {}
}

/// Тема: тёмная по умолчанию у всех, в настройках можно выбрать светлую.
final themeN = ValueNotifier<String>('dark');

Future<File> _themeFile() async => File('${(await getApplicationDocumentsDirectory()).path}/theme.txt');

Future<void> loadTheme() async {
  try {
    final f = await _themeFile();
    if (await f.exists() && (await f.readAsString()).trim() == 'light') themeN.value = 'light';
  } catch (_) {}
}

Future<void> setTheme(String t) async {
  themeN.value = t;
  try {
    await (await _themeFile()).writeAsString(t);
  } catch (_) {}
}

/// Выбор темы: Тёмная · Светлая.
class ThemeChips extends StatelessWidget {
  const ThemeChips({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: themeN,
        builder: (c, t, _) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in const {'dark': 'Тёмная', 'light': 'Светлая'}.entries)
            ChoiceChip(label: Text(tx(e.value)), selected: e.key == t, showCheckmark: false, onSelected: (_) => setTheme(e.key)),
        ]),
      );
}

/// Как Text, только с переводом.
class Tx extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  const Tx(this.data, {super.key, this.style, this.maxLines, this.overflow, this.textAlign, this.softWrap});
  @override
  Widget build(BuildContext context) => Text(tx(data), style: style, maxLines: maxLines, overflow: overflow, textAlign: textAlign, softWrap: softWrap);
}

/// Выбор языка: Русский · English · Türkmençe · Oʻzbekcha.
class LangChips extends StatelessWidget {
  const LangChips({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: langN,
        builder: (c, l, _) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in kLangs.entries)
            ChoiceChip(label: Text(e.value), selected: e.key == l, showCheckmark: false, onSelected: (_) => setLang(e.key)),
        ]),
      );
}
