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
# Уведомления (Android 13+) и канал «Заявки» по умолчанию.
grep -q 'POST_NOTIFICATIONS' "$M" || sed -i '0,/<application/s//<uses-permission android:name="android.permission.POST_NOTIFICATIONS"\/>\n    <application/' "$M"
grep -q 'default_notification_channel_id' "$M" || sed -i 's#</application>#    <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="requests" />\n    </application>#' "$M"
# Ссылка из приглашения vault://invite/КОД открывает приложение.
grep -q 'android:scheme="vault"' "$M" || sed -i '0,/<\/activity>/s##    <intent-filter><action android:name="android.intent.action.VIEW"/><category android:name="android.intent.category.DEFAULT"/><category android:name="android.intent.category.BROWSABLE"/><data android:scheme="vault" android:host="invite"/></intent-filter>\n        </activity>#' "$M"
grep -n 'POST_NOTIFICATIONS\|default_notification\|scheme="vault"' "$M"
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
# Firebase: Android не ниже 6.0 (minSdk 23).
sed -i 's/minSdk = flutter.minSdkVersion/minSdk = maxOf(23, flutter.minSdkVersion)/; s/minSdkVersion flutter.minSdkVersion/minSdkVersion Math.max(23, flutter.minSdkVersion)/' "$G"
grep -n 'minSdk' "$G" || true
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
