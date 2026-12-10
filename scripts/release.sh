#!/bin/bash
# Builds a universal Garland.app and zips it for a GitHub release.
# Usage: scripts/release.sh   (version comes from Support/Info.plist)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Support/Info.plist)
UNIVERSAL=1 ./scripts/build-app.sh
codesign --verify --strict build/Garland.app

ZIP="build/Garland-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent build/Garland.app "$ZIP"
(cd build && shasum -a 256 "$(basename "$ZIP")") | tee "$ZIP.sha256"
echo "Release archive: $ZIP"
