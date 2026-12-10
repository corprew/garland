#!/bin/bash
# Regenerates Support/AppIcon.icns from scripts/icon/main.swift.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK=.build/icon
rm -rf "$WORK" && mkdir -p "$WORK/AppIcon.iconset"
swiftc -O -o "$WORK/icongen" scripts/icon/main.swift Sources/Garland/BulbSprite.swift Sources/Garland/Settings.swift Sources/Garland/LightStrip.swift
"$WORK/icongen" "$WORK/AppIcon-1024.png"

for pt in 16 32 128 256 512; do
    sips -z $pt $pt "$WORK/AppIcon-1024.png" --out "$WORK/AppIcon.iconset/icon_${pt}x${pt}.png" >/dev/null
    px=$((pt * 2))
    sips -z $px $px "$WORK/AppIcon-1024.png" --out "$WORK/AppIcon.iconset/icon_${pt}x${pt}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/AppIcon.iconset" -o Support/AppIcon.icns
cp "$WORK/AppIcon-1024.png" Support/AppIcon-1024.png
echo "Wrote Support/AppIcon.icns"
