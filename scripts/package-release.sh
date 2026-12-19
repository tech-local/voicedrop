#!/bin/bash
# Build from a Developer ID signed app. Nothing is published to GitHub by this script.
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?Supply the path to a Developer ID signed VoiceDrop.app}"
out="${2:-$PWD/dist}"
: "${NOTARY_PROFILE:?Supply an existing notarytool profile name, or use the manual workflow}"
mkdir -p "$out"
dmg="$out/VoiceDrop.dmg"
if [[ -e "$dmg" ]]; then echo "Provide an empty destination." >&2; exit 1; fi
mac/check-bundle.sh "$app" --release
# A ticket on the image alone leaves an extracted app without offline proof.
# Work on a staging copy and make the app independently verifiable before building the DMG.
temp="$(mktemp -d "${TMPDIR:-/tmp}/VoiceDrop-notary.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
ditto --norsrc "$app" "$temp/VoiceDrop.app"
app="$temp/VoiceDrop.app"
if ! xcrun stapler validate "$app" >/dev/null 2>&1; then
  ditto -c -k --keepParent "$app" "$temp/VoiceDrop.zip"
  xcrun notarytool submit "$temp/VoiceDrop.zip" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$app"
fi
xcrun stapler validate "$app"
mac/check-bundle.sh "$app" --release
syspolicy_check distribution "$app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
packaging/build-dmg.sh "$app" "$dmg" "$version"
# A local Developer ID can additionally sign the disk image. With cloud signing,
# the app is already distribution signed, and the outer DMG is submitted as-is.
if [[ -n "${DMG_SIGN_IDENTITY:-}" ]]; then
  codesign --sign "$DMG_SIGN_IDENTITY" --timestamp "$dmg"
  codesign --verify --strict "$dmg"
fi
xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
packaging/verify-dmg.sh "$app" "$dmg" "$version"
scripts/assess-release.sh "$dmg"
(cd "$out" && shasum -a 256 VoiceDrop.dmg > VoiceDrop.dmg.sha256)
