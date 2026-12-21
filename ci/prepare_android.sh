#!/bin/bash
# Доводит сгенерированный flutter create Android-проект до нужного вида.
set -euo pipefail
M=android/app/src/main/AndroidManifest.xml
# Обновления идут с нашего сервера по http: разрешаем такой трафик.
grep -q 'usesCleartextTraffic' "$M" || sed -i '0,/<application/s//<application android:usesCleartextTraffic="true"/' "$M"
# В релизной сборке Flutter нет разрешения на интернет по умолчанию.
grep -q 'android.permission.INTERNET' "$M" || sed -i '0,/<application/s//<uses-permission android:name="android.permission.INTERNET"\/>\n    <application/' "$M"
# Имя приложения на телефоне.
sed -i 's/android:label="kassa"/android:label="Касса"/' "$M"
grep -n 'INTERNET\|Cleartext\|android:label' "$M"
# flutter create добавляет шаблонный тест, он нам не нужен.
rm -f test/widget_test.dart
# Модулю обновлений нужен core library desugaring.
G=android/app/build.gradle.kts
if [ -f "$G" ]; then
  grep -q desugar_jdk_libs "$G" || printf '\nandroid { compileOptions { isCoreLibraryDesugaringEnabled = true } }\ndependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5") }\n' >> "$G"
else
  G=android/app/build.gradle
  grep -q desugar_jdk_libs "$G" || printf "\nandroid { compileOptions { coreLibraryDesugaringEnabled true } }\ndependencies { coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.5' }\n" >> "$G"
fi
tail -3 "$G"
# Ловушка падений в MainActivity.
cp ci/MainActivity.kt android/app/src/main/kotlin/com/amirahmet/kassa/MainActivity.kt
