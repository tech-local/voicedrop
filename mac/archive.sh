#!/bin/bash
# Stage an Xcode archive for automatic Developer ID distribution.
set -euo pipefail
cd "$(dirname "$0")"
: "${SIGN_IDENTITY:?Set an Apple Development signing identity for the archive}"
export BUILD_DIR="${BUILD_DIR:-$PWD/build}"
./build.sh
app="$BUILD_DIR/VoiceDrop.app"
plist="$app/Contents/Info.plist"
version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
build="$(plutil -extract CFBundleVersion raw "$plist")"
team="$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
[[ "$team" == TNG44NJP8V ]] || { echo 'Wrong release team.' >&2; exit 1; }
archive="$BUILD_DIR/VoiceDrop.xcarchive"
[[ ! -e "$archive" ]] || { echo 'Use a fresh BUILD_DIR.' >&2; exit 1; }
mkdir -p "$archive/Products/Applications"
ditto --norsrc "$app" "$archive/Products/Applications/VoiceDrop.app"
cat > "$archive/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>ApplicationProperties</key><dict>
<key>ApplicationPath</key><string>Applications/VoiceDrop.app</string>
<key>Architectures</key><array><string>arm64</string><string>x86_64</string></array>
<key>CFBundleIdentifier</key><string>co.za.techlocal.voicedrop</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$build</string>
<key>SigningIdentity</key><string>$SIGN_IDENTITY</string>
<key>Team</key><string>$team</string>
</dict>
<key>ArchiveVersion</key><integer>2</integer>
<key>CreationDate</key><date>$(date -u '+%Y-%m-%dT%H:%M:%SZ')</date>
<key>Name</key><string>VoiceDrop</string>
<key>SchemeName</key><string>VoiceDrop</string>
</dict></plist>
PLIST
plutil -lint "$archive/Info.plist"
