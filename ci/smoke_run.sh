#!/bin/bash
# Ставит APK на эмулятор, запускает, снимает журнал. Итог — в логе шага: ЖИВО или УПАЛО.
set -x
mkdir -p smoke
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell monkey -p com.amirahmet.kassa -c android.intent.category.LAUNCHER 1
sleep 25
adb shell screencap -p /sdcard/s1.png && adb pull /sdcard/s1.png smoke/s1.png
PID=$(adb shell pidof com.amirahmet.kassa)
adb logcat -d > smoke/logcat.txt
set +x
echo "================ ИТОГ ================"
if [ -n "$PID" ]; then echo "ЖИВО: процесс $PID работает"; else echo "УПАЛО: процесса нет"; fi
grep -E "FATAL EXCEPTION|AndroidRuntime: (Process|java|Caused)|E flutter|F DEBUG|Abort message|com.amirahmet.kassa" smoke/logcat.txt | grep -v "AndroidRuntime: >>>>>>" | head -80
echo "======================================"
exit 0
