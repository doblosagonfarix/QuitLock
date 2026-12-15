#!/bin/bash
# Builds QuitLock.app into ./build. Pass --install to copy it to /Applications and launch it.
set -e
cd "$(dirname "$0")"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "Xcode Command Line Tools are required. Opening the installer; run this script again when it finishes."
  xcode-select --install
  exit 1
fi

APP="build/QuitLock.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset
cp Resources/Info.plist "$APP/Contents/Info.plist"

echo "Generating icon..."
for sz in 16 32 128 256 512; do
  sips -z $sz $sz Resources/icon.png --out "build/AppIcon.iconset/icon_${sz}x${sz}.png" >/dev/null
  d=$((sz*2)); sips -z $d $d Resources/icon.png --out "build/AppIcon.iconset/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

echo "Compiling..."
# Universal binary (Apple Silicon + Intel)
for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos13.0" Sources/main.swift -o "build/QuitLock-$arch" -framework Cocoa -framework ServiceManagement
done
lipo -create build/QuitLock-arm64 build/QuitLock-x86_64 -output "$APP/Contents/MacOS/QuitLock"
codesign --force --deep -s - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"

if [ "$1" = "--install" ]; then
  pkill -x QuitLock 2>/dev/null || true
  rm -rf /Applications/QuitLock.app
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/QuitLock.app"
  open /Applications/QuitLock.app
fi
