#!/bin/bash
# Check a local build or a mounted release, without launching it.
set -euo pipefail
app="${1:?Pass the built VoiceDrop.app path}"
plist="$app/Contents/Info.plist"
bin="$app/Contents/MacOS/VoiceDrop"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$plist")" = co.za.techlocal.voicedrop
test "$(/usr/libexec/PlistBuddy -c 'Print LSUIElement' "$plist")" = true
test -n "$(/usr/libexec/PlistBuddy -c 'Print NSMicrophoneUsageDescription' "$plist")"
test -s "$app/Contents/Resources/VoiceDrop.icns"
for arch in arm64 x86_64; do lipo "$bin" -archs | grep -qw "$arch"; done
codesign --verify --strict --all-architectures "$app"
codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -p - | grep -q '"com.apple.security.device.audio-input" => true'
codesign -dv --verbose=4 "$app" 2>&1 | grep 'flags=.*runtime' >/dev/null
if [[ "${2:-}" == --release ]]; then
  codesign --verify --strict --all-architectures -R 'anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "TNG44NJP8V"' "$app"
  codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -p - | grep -q '"com.apple.security.get-task-allow" => true' && { echo 'Debugging entitlement found.' >&2; exit 1; }
  codesign -dv --verbose=4 "$app" 2>&1 | grep -q '^Timestamp='
fi
echo "Verified VoiceDrop (${2:-local}, universal, hardened runtime)."
