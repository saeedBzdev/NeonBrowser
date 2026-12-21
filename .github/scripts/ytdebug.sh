#!/usr/bin/env bash
# TEMP diagnostic for YouTube "Video unavailable".
set -x
PKG=com.saeedbz.neonbrowser
mkdir -p yt
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell settings put global window_animation_scale 0
adb logcat -c
(adb logcat -v time > yt/logcat_all.txt 2>&1 &)
adb shell dumpsys package com.google.android.webview | grep -m2 versionName > yt/webview.txt
adb shell pm disable-user --user 0 com.google.android.gms || true
adb shell pm disable-user --user 0 com.google.android.youtube || true
adb shell pm disable-user --user 0 com.google.android.apps.nexuslauncher || true
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1
sleep 25
adb shell am start -a android.intent.action.VIEW -d "https://m.youtube.com/watch?v=jNQXAC9IVRw" $PKG
sleep 30
adb exec-out screencap -p > yt/1-watch.png
adb shell pidof $PKG > yt/pid1.txt
pip install -q websocket-client || pip3 install -q --break-system-packages websocket-client
timeout 600 python3 .github/scripts/ytprobe.py yt/probe.json > yt/probe.txt 2>&1
adb exec-out screencap -p > yt/3-end.png
adb shell pidof $PKG > yt/pid2.txt
# Baseline: stock Chrome on the same emulator / network.
adb shell am force-stop $PKG
echo "chrome --disable-fre --no-default-browser-check --no-first-run" > /tmp/cl
adb push /tmp/cl /data/local/tmp/chrome-command-line
adb shell am set-debug-app --persistent com.android.chrome
adb shell am start -n com.android.chrome/com.google.android.apps.chrome.Main -a android.intent.action.VIEW -d "https://m.youtube.com/watch?v=jNQXAC9IVRw"
sleep 45
adb exec-out screencap -p > yt/4-chrome-baseline.png
sleep 2
grep -iE "chromium|console|cr_|youtube|neon" yt/logcat_all.txt | tail -800 > yt/logcat_chromium.txt
exit 0
