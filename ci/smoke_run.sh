#!/bin/bash
# Ставит APK на эмулятор, запускает, снимает журнал падений и снимок экрана.
set -x
mkdir -p smoke
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb logcat -b crash -c
adb shell am start -W -n com.amirahmet.kassa/.MainActivity
sleep 20
adb shell screencap -p /sdcard/s1.png && adb pull /sdcard/s1.png smoke/s1.png
echo "PID: $(adb shell pidof com.amirahmet.kassa)"
echo "===== CRASH BUFFER ====="
adb logcat -d -b crash | tee smoke/crash.txt | head -80
echo "===== APP LOG ====="
adb logcat -d -s flutter:* AndroidRuntime:* DEBUG:* libc:* | tee smoke/app.txt | tail -80
adb logcat -d > smoke/logcat.txt
exit 0
