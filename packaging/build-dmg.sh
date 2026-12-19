#!/bin/sh
# Build and verify a disk image without opening Finder or changing its preferences.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
python=${PYTHON:-python3}
if [ "$#" -eq 0 ] || [ "$1" = "--help" ]; then
    echo "Usage: $0 [--verify] path/to/Name.app path/to/Name.dmg SHORT_VERSION"
    echo "       $0 --test"
    exit 0
fi
"$python" -I -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else "Set PYTHON to Python 3.11 or later.")'
envdir=$(mktemp -d "${TMPDIR:-/tmp}/dmg-env.XXXXXXXX")
trap 'rm -rf "$envdir"' EXIT
trap 'exit 1' HUP INT TERM

"$python" -I -m venv "$envdir"
"$envdir/bin/python" -I -m pip --disable-pip-version-check install -q \
    --only-binary=:all: --require-hashes -r "$here/requirements.txt"

if [ "$1" = "--test" ]; then
    "$envdir/bin/python" -EsB "$here/test_dmg.py"
else
    "$envdir/bin/python" -I -B "$here/dmg.py" "$@"
fi
