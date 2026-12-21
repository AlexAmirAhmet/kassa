#!/bin/bash
# Ставит APK на эмулятор, запускает, снимает журнал и снимок экрана.
set -x
mkdir -p smoke
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell monkey -p com.amirahmet.kassa -c android.intent.category.LAUNCHER 1
sleep 25
adb shell screencap -p /sdcard/s1.png && adb pull /sdcard/s1.png smoke/s1.png
adb shell pidof com.amirahmet.kassa > smoke/pid.txt || echo "НЕТ ПРОЦЕССА" > smoke/pid.txt
adb logcat -d > smoke/logcat.txt
cat smoke/pid.txt
exit 0
