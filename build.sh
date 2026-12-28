#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$PWD/build/SimQuiet.app"
mkdir -p "$dest/Contents/"{MacOS,Resources} build/SimQuiet.iconset build/cache
cp Info.plist "$dest/Contents/"
plutil -lint "$dest/Contents/Info.plist"
xcrun swiftc -module-cache-path build/cache Icon.swift -o build/icon
build/icon build/SimQuiet.iconset
iconutil -c icns build/SimQuiet.iconset -o "$dest/Contents/Resources/SimQuiet.icns"
xcrun swiftc -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -module-cache-path build/cache -O Sources/*.swift -o "$dest/Contents/MacOS/SimQuiet"
codesign --force --options runtime --sign - "$dest"
codesign --verify --strict --verbose=2 "$dest"
echo "$dest"
