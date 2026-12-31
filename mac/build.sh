#!/bin/bash
# Builds mac/build/BrightnessControl.app. Needs Xcode or its Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64
app=build/BrightnessControl.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --arch arm64 --show-bin-path)/BrightnessControl" "$app/Contents/MacOS/"
cp Info.plist "$app/Contents/"
cp schedule.txt color-schedule.txt "$app/Contents/Resources/"
# sips can fail to write a 1024-pixel icon, so scale it to 512.
sips -z 512 512 -s format icns AppIcon.png --out "$app/Contents/Resources/AppIcon.icns" >/dev/null
codesign --force --sign - "$app"
echo "Built mac/$app"
