#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
folder="mac/build/VoiceDrop.iconset"
mkdir -p "$folder" docs/assets
xcrun swift mac/Icon.swift "$folder"
# Keep the artwork and crop only the external macOS icon margins.
src="$folder/icon_512x512@2x.png"
for s in 96 180 192 512; do
  magick "$src" -crop 844x844+90+90 +repage -resize "${s}x${s}" -strip -depth 8 "docs/assets/mark-$s.png"
done
magick docs/assets/mark-96.png -define icon:auto-resize=64,48,32,16 docs/favicon.ico
magick docs/assets/mark-96.png -background none -channel RGB -modulate 109,103,100 +channel -strip docs/assets/mark-dark.png
