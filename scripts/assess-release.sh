#!/bin/bash
# Inspect what a Mac actually receives. Never remove quarantine or open the app.
set -euo pipefail
cd "$(dirname "$0")/.."
image="${1:?Supply a notarised disk image}"
xcrun stapler validate "$image"
dir=$(mktemp -d "${TMPDIR:-/tmp}/VoiceDrop-release.XXXXXXXX")
mkdir -p "$dir/mount"
attached=false
cleanup() {
  if $attached; then
    hdiutil detach "$dir/mount" -quiet || { echo "Detach $dir/mount manually." >&2; return 1; }
  fi
  rm -rf "$dir"
}
trap cleanup EXIT
hdiutil attach -quiet -readonly -noautoopen -nobrowse -mountpoint "$dir/mount" "$image"
attached=true
ditto --norsrc "$dir/mount/VoiceDrop.app" "$dir/VoiceDrop.app"
mac/check-bundle.sh "$dir/VoiceDrop.app" --release
xcrun stapler validate "$dir/VoiceDrop.app"
syspolicy_check distribution "$dir/VoiceDrop.app"
spctl --assess -t execute -vv "$dir/VoiceDrop.app"
