#!/bin/bash
# No credentials are needed to produce a complete local build.
set -euo pipefail
cd "$(dirname "$0")"
output="${BUILD_DIR:-$PWD/build}"
mkdir -p "$output"
build="$(mktemp -d "${TMPDIR:-/tmp}/VoiceDrop.XXXXXXXX")"
trap 'rm -rf "$build"' EXIT
app="$build/VoiceDrop.app"
mkdir -p "$app/Contents/"{MacOS,Resources} "$build/VoiceDrop.iconset"
cp -X Info.plist "$app/Contents/"
xcrun swift Icon.swift "$build/VoiceDrop.iconset"
iconutil -c icns "$build/VoiceDrop.iconset" -o "$app/Contents/Resources/VoiceDrop.icns"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
for arch in arm64 x86_64; do
  xcrun swiftc -sdk "$sdk" -swift-version 5 -target "$arch-apple-macosx14.0" \
    -O -whole-module-optimization -module-name VoiceDrop -file-prefix-map "$PWD=mac" \
    Sources/*.swift -o "$build/VoiceDrop-$arch"
done
lipo -create "$build/VoiceDrop-arm64" "$build/VoiceDrop-x86_64" -output "$app/Contents/MacOS/VoiceDrop"
identity="${SIGN_IDENTITY:--}"
timestamp=--timestamp=none
if [[ "$identity" != "-" ]]; then timestamp=--timestamp; fi
codesign --force --sign "$identity" "$timestamp" --options runtime --entitlements VoiceDrop.entitlements "$app"
./check-bundle.sh "$app"
# Avoid merging stale files into an otherwise valid signed bundle.
if [[ -e "$output/VoiceDrop.app" ]]; then
  if [[ -L "$output/VoiceDrop.app" ]] || [[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$output/VoiceDrop.app/Contents/Info.plist")" != co.za.techlocal.voicedrop ]]; then
    echo 'An unrelated bundle already exists in the output folder.' >&2
    exit 1
  fi
  mv "$output/VoiceDrop.app" "$build/previous.app"
fi
ditto --norsrc "$app" "$output/VoiceDrop.app"
codesign --verify --strict "$output/VoiceDrop.app"
echo "$output/VoiceDrop.app"
