#!/bin/bash
# Makes this checkout Oracle Desk instead of Oracle One: its name, its id, its icon. Both can then be on one device, each paired by itself.
#   tool/as-desk.sh && flutter build linux -t lib/main_desk.dart        back: git checkout . (with nothing of your own uncommitted)
set -euo pipefail
cd "$(dirname "$0")/.."
name() { perl -pi -e 's/Oracle One Flutter/Oracle Desk Flutter/g' "$@"; }
id() { perl -pi -e 's/com\.buildwithoracle\.ocnext\.flutter/com.buildwithoracle.ocdesk.flutter/g' "$@"; }
name android/app/src/main/AndroidManifest.xml linux/runner/my_application.cc windows/runner/Runner.rc windows/runner/main.cpp \
  macos/Runner/Configs/AppInfo.xcconfig macos/Runner.xcodeproj/project.pbxproj macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme ios/Runner/Info.plist
id linux/CMakeLists.txt macos/Runner/Configs/AppInfo.xcconfig macos/Runner.xcodeproj/project.pbxproj ios/Runner.xcodeproj/project.pbxproj lib/state/pairing.dart
# (the code of the Android app keeps its package: only the app is another one)
perl -pi -e 's/(applicationId = ")[^"]+/${1}com.buildwithoracle.ocdesk.flutter/' android/app/build.gradle.kts
perl -pi -e 's/oc_next/oc_desk/g' linux/CMakeLists.txt windows/CMakeLists.txt windows/runner/Runner.rc
# its icons, as tool/icons.sh desk made them
cp -R tool/icon/desk/. .
if grep -rlE 'Oracle One Flutter' android/app/src/main/AndroidManifest.xml linux/runner windows/runner macos/Runner ios/Runner/Info.plist 2> /dev/null; then echo "an old name is left" >&2; exit 1; fi
