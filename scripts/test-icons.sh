#!/usr/bin/env bash
# Draws the « TEST » banner on the icons of the web app and of the Android app, for qa: to run again
# when an icon changes. Needs ImageMagick.
#   scripts/test-icons.sh
set -euo pipefail
cd "$(dirname "$0")/../app"
res=android/app/src

# banner <icon> <result> <visible>: the share of the image's width that is shown, in thousandths.
banner() {
  local size shown top
  size=$(identify -format %w "$1")
  shown=$((size * $3 / 1000))
  top=$(((size - shown) / 2 + shown * 57 / 100))
  mkdir -p "$(dirname "$2")"
  convert "$1" \( -background '#FFB300' -fill '#011831' -font assets/fonts/Barlow-SemiBold.ttf \
    -pointsize $((shown * 25 / 100)) label:TEST -trim +repage -gravity center -extent "${size}x$((shown * 25 / 100))" \) \
    -gravity north -geometry "+0+$top" -composite -strip "$2"
}

for icon in favicon.png icons/Icon-192.png icons/Icon-512.png icons/Icon-maskable-192.png icons/Icon-maskable-512.png; do
  banner "web/$icon" "web/test/$icon" 1000
done
for icon in "$res"/main/res/mipmap-*/ic_launcher.png; do
  banner "$icon" "${icon/main/qa}" 1000
done
# Android shows the middle 72 dp of an adaptive icon's 108, cut to the launcher's shape.
for icon in "$res"/main/res/mipmap-*/ic_launcher_foreground.png; do
  banner "$icon" "${icon/main/qa}" 667
done
