#!/bin/bash
# Builds "Boomz แรงยิง.app" (macOS 14+, Apple silicon + Intel) and zips it to mac/dist/BoomzAim-mac.zip
set -euo pipefail
cd "$(dirname "$0")"
VER=$(cat VERSION)
swift build -c release --arch arm64 --arch x86_64
BIN=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/BoomzAim
APP="dist/Boomz แรงยิง.app"
rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/BoomzAim"
sed "s/__VER__/$VER/g" Info.plist > "$APP/Contents/Info.plist"
codesign --force --deep -s - --identifier com.onisan.boomzaim "$APP"
(cd dist && ditto -c -k --keepParent "Boomz แรงยิง.app" BoomzAim-mac.zip)
echo "built dist/BoomzAim-mac.zip ($VER)"
