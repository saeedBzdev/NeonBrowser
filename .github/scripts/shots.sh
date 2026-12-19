#!/usr/bin/env bash
set -x
PKG=com.saeedbz.neonbrowser
mkdir -p shots
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell cmd uimode night yes
(adb logcat -v brief '*:E' > shots/logcat.txt 2>&1 &)
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1
sleep 30
adb wait-for-device
adb exec-out screencap -p > shots/1-home.png
adb shell am start -a android.intent.action.VIEW -d https://en.wikipedia.org/wiki/Web_browser $PKG
sleep 25
adb exec-out screencap -p > shots/2-page.png
adb shell uiautomator dump /sdcard/ui.xml
adb pull /sdcard/ui.xml shots/ui.xml
B=$(grep -o -i 'content-desc="More[^"]*"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' shots/ui.xml | head -1 | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]')
echo "menu bounds: $B"
if [ -n "$B" ]; then
  set -- $(echo "$B" | tr -d '[]' | tr ',' ' ' | sed 's/\]\[/ /')
  N=$(echo "$B" | grep -o '[0-9]*')
  X1=$(echo "$N" | sed -n 1p); Y1=$(echo "$N" | sed -n 2p); X2=$(echo "$N" | sed -n 3p); Y2=$(echo "$N" | sed -n 4p)
  adb shell input tap $(( (X1+X2)/2 )) $(( (Y1+Y2)/2 ))
  sleep 4
fi
adb exec-out screencap -p > shots/3-menu.png
exit 0
