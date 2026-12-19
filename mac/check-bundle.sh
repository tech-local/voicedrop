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
codesign --verify --strict --all-architectures "$app"
if [[ "${2:-}" == --release ]]; then
  # An inline requirement starts with '='. Without it, codesign expects a file path.
  codesign --verify --strict --all-architectures -R '=anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "TNG44NJP8V"' "$app"
fi
architectures=$(lipo "$bin" -archs)
for arch in arm64 x86_64; do
  grep -qw "$arch" <<<"$architectures"
  # Read the full output so early grep termination cannot cause a SIGPIPE under pipefail.
  entitlements=$(codesign -d --architecture "$arch" --entitlements - --xml "$app" 2>/dev/null | plutil -p -)
  detail=$(codesign -d --architecture "$arch" --verbose=4 "$app" 2>&1)
  grep -q '"com.apple.security.device.audio-input" => true' <<<"$entitlements"
  grep -q 'flags=.*runtime' <<<"$detail"
  if [[ "${2:-}" == --release ]]; then
    if grep -q '"com.apple.security.get-task-allow" => true' <<<"$entitlements"; then
      echo 'Debugging entitlement found.' >&2
      exit 1
    fi
    grep -q '^Timestamp=' <<<"$detail"
  fi
done
echo "Verified VoiceDrop (${2:-local}, universal, hardened runtime)."
