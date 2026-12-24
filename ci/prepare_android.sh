#!/bin/bash
# Доводит сгенерированный flutter create Android-проект до нужного вида.
set -euo pipefail
M=android/app/src/main/AndroidManifest.xml
# Обновления идут с нашего сервера по http: разрешаем такой трафик.
grep -q 'usesCleartextTraffic' "$M" || sed -i '0,/<application/s//<application android:usesCleartextTraffic="true"/' "$M"
# В релизной сборке Flutter нет разрешения на интернет по умолчанию.
grep -q 'android.permission.INTERNET' "$M" || sed -i '0,/<application/s//<uses-permission android:name="android.permission.INTERNET"\/>\n    <application/' "$M"
# Вход по отпечатку пальца или лицу.
# Диктофон.
grep -q 'RECORD_AUDIO' "$M" || sed -i '0,/<application/s//<uses-permission android:name="android.permission.RECORD_AUDIO"\/>\n    <application/' "$M"
# Связь: звонок сразу по кнопке; imo, WhatsApp, Telegram — видимость приложений (Android 11+).
grep -q 'CALL_PHONE' "$M" || sed -i '0,/<application/s//<uses-permission android:name="android.permission.CALL_PHONE"\/>\n    <application/' "$M"
grep -q 'com.imo.android.imoim' "$M" || sed -i '0,/<application/s//<queries><package android:name="com.imo.android.imoim"\/><package android:name="com.whatsapp"\/><package android:name="org.telegram.messenger"\/><\/queries>\n    <application/' "$M"
grep -q 'USE_BIOMETRIC' "$M" || sed -i '0,/<application/s//<uses-permission android:name="android.permission.USE_BIOMETRIC"\/>\n    <application/' "$M"
# Имя приложения на телефоне.
sed -i 's/android:label="kassa"/android:label="Vault"/' "$M"
grep -n 'INTERNET\|Cleartext\|android:label\|BIOMETRIC' "$M"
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
# Файловый доступ для установки обновлений (ota_update): без него падение при «Обновить».
mkdir -p android/app/src/main/res/xml
cat > android/app/src/main/res/xml/kassa_ota_paths.xml <<'X'
<?xml version="1.0" encoding="utf-8"?>
<paths>
    <external-path name="ext" path="." />
    <external-files-path name="extfiles" path="." />
    <files-path name="files" path="." />
    <cache-path name="cache" path="." />
    <external-cache-path name="extcache" path="." />
</paths>
X
grep -q 'xmlns:tools' "$M" || sed -i '0,/<manifest /s//<manifest xmlns:tools="http:\/\/schemas.android.com\/tools" /' "$M"
grep -q 'ota_update_provider' "$M" || sed -i 's#</application>#    <provider android:name="sk.fourq.otaupdate.OtaUpdateFileProvider" android:authorities="${applicationId}.ota_update_provider" android:exported="false" android:grantUriPermissions="true" tools:node="replace">\n            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/kassa_ota_paths" />\n        </provider>\n    </application>#' "$M"
grep -n 'ota_update_provider\|kassa_ota_paths\|xmlns:tools' "$M"
