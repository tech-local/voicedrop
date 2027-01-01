#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
temp="$(mktemp -d "${TMPDIR:-/tmp}/VoiceDrop-tests.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
sources=()
for source in Sources/*.swift; do
  [[ "$source" == Sources/main.swift ]] || sources+=("$source")
done
# Leave the app entry point out. No global hotkeys, permission prompts or recording.
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
  "${sources[@]}" Tests/ClipTitleChecks.swift Tests/CaptureChecks.swift Tests/SetupChecks.swift \
  Tests/FnChecks.swift Tests/BadgeChecks.swift Tests/TranscriptionChecks.swift Tests/ModeChecks.swift Tests/main.swift -o "$temp/check"
TMPDIR="$temp/" "$temp/check" "$@"
