#!/bin/zsh
# 丸秀.app をビルドする。使い方: ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

APP="build/丸秀.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/icon

# アイコン（PNG → iconset → icns）
swift Icon/make_icon.swift build/icon/icon_1024.png >/dev/null
ICONSET=build/icon/AppIcon.iconset
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon/icon_1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) build/icon/icon_1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# 本体
swiftc -O -swift-version 5 -module-name Maruhide -target arm64-apple-macos13.0 \
  Sources/*.swift -o "$APP/Contents/MacOS/Maruhide"

cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null 2>&1
echo "built: $PWD/$APP"
