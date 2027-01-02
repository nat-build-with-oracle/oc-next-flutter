#!/bin/bash
# Starts an emulator of its own, and takes the pictures as on a phone (1080x1920) and as on a tablet (2560x1440): the two shapes a store takes.
set -euo pipefail
cd "$(dirname "$0")/.."
B="$ANDROID_HOME/cmdline-tools/latest/bin" I="system-images;android-35;google_apis;x86_64"
{ yes || true; } | "$B/sdkmanager" --install "$I" emulator platform-tools > /dev/null
# One place for both: avdmanager follows XDG_CONFIG_HOME, the emulator does not.
export ANDROID_AVD_HOME="$HOME/.android/avd"; mkdir -p "$ANDROID_AVD_HOME"
trap 'r=$?; [ $r = 0 ] || { echo "--- emulator.log"; tail -40 emulator.log; }' EXIT
echo no | "$B/avdmanager" create avd -n pictures -k "$I" -d pixel_6 --force
"$ANDROID_HOME/emulator/emulator" -avd pictures -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader_indirect -memory 4096 > emulator.log 2>&1 &
E=$! A="$ANDROID_HOME/platform-tools/adb"
sleep 15; kill -0 $E || { echo "the emulator did not start"; exit 1; }
timeout 400 "$A" wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'
"$A" shell settings put global window_animation_scale 0
for k in "phone 1080x1920 420" "tablet 2560x1440 320"; do
  set -- $k
  [ "$1" = tablet ] && "$A" shell settings put system accelerometer_rotation 0
  "$A" shell wm size "$2"; "$A" shell wm density "$3"; sleep 5
  timeout 900 flutter drive --no-pub -d emulator-5554 --driver=test_driver/pictures.dart --target=integration_test/pictures_test.dart --dart-define=KIND="$1"
done
ls -l pictures
