#!/bin/bash
# Puts the icon of Oracle One (drawn by native/scripts/icon.swift in oc-next) into the folders of all systems. macOS only: sips.
#   tool/icons.sh          Oracle One, in place
#   tool/icons.sh desk     Oracle Desk, into tool/icon/desk, from where tool/as-desk.sh takes them
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)" # (the system clears it away)
to=. kind=""
if [ "${1:-}" = desk ]; then
  to=tool/icon/desk kind=desk-
  mkdir -p "$to"/{ios/Runner/Assets.xcassets/AppIcon.appiconset,macos/Runner/Assets.xcassets/AppIcon.appiconset,windows/runner/resources} "$to"/android/app/src/main/res/mipmap-{m,h,xh,xxh,xxxh}dpi
fi
ios=ios/Runner/Assets.xcassets/AppIcon.appiconset
for f in "$ios"/*.png; do
  n="$(basename "$f" .png)"; n="${n#Icon-App-}"; side="${n%%x*}"; times="${n##*@}"; s="$(echo "$side * ${times%x} / 1" | bc)"
  sips -z "$s" "$s" "tool/icon/${kind}phone.png" --out "$to/$f" > /dev/null
done
for s in 16 32 64 128 256 512 1024; do sips -z "$s" "$s" "tool/icon/${kind}desktop.png" --out "$to/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$s.png" > /dev/null; done
for p in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do sips -z "${p#*:}" "${p#*:}" "tool/icon/${kind}phone.png" --out "$to/android/app/src/main/res/mipmap-${p%:*}/ic_launcher.png" > /dev/null; done
# one picture of 256 is a whole .ico since Windows Vista: a head of 22 bytes before the PNG
sips -z 256 256 "tool/icon/${kind}desktop.png" --out "$work/ico.png" > /dev/null
python3 - "$work/ico.png" "$to" <<'P'
import struct, sys
d = open(sys.argv[1], 'rb').read()
open(sys.argv[2] + '/windows/runner/resources/app_icon.ico', 'wb').write(struct.pack('<HHH', 0, 1, 1) + struct.pack('<BBBBHHII', 0, 0, 0, 0, 1, 32, len(d), 22) + d)
P
