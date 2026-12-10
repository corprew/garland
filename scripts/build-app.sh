#!/bin/bash
# Builds Garland.app into ./build, ad-hoc signed for this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
APP=build/Garland.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Garland" "$APP/Contents/MacOS/Garland"
cp Support/Info.plist "$APP/Contents/Info.plist"
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
echo "Built $APP"
