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
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1
sleep 25
adb shell am start -a android.intent.action.VIEW -d "https://m.youtube.com/watch?v=jNQXAC9IVRw" $PKG
sleep 45
adb exec-out screencap -p > yt/1-watch.png
adb shell input tap 540 500
sleep 12
adb exec-out screencap -p > yt/2-after-tap.png
pip install -q websocket-client >/dev/null 2>&1 || pip3 install -q websocket-client
timeout 600 python3 .github/scripts/ytprobe.py yt/probe.json > yt/probe.txt 2>&1
adb exec-out screencap -p > yt/3-end.png
sleep 2
grep -iE "chromium|console|cr_|youtube|neon" yt/logcat_all.txt | tail -800 > yt/logcat_chromium.txt
exit 0
