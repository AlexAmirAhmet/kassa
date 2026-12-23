import 'i18n_data.dart';

/// Язык интерфейса: ru, en, tk, uz. Ключ перевода — русский текст.
String appLang = 'ru';

String tx(String s) {
  if (appLang == 'ru') return s;
  return kTr[appLang]?[s] ?? s;
}

/// Перевод с подстановками: «Всего {0} из {1}».
String txf(String tpl, List<Object?> a) {
  var s = tx(tpl);
  for (var i = 0; i < a.length; i++) {
    s = s.replaceAll('{$i}', '${a[i]}');
  }
  return s;
}
