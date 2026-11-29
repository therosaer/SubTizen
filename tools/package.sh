#!/usr/bin/env bash
#
# package.sh - build a Tizen .wgt for Tizen 2.4 TVs.
#
# Prefers the official Tizen Studio CLI if present; otherwise falls back to
# a plain zip, which is what a .wgt actually is (a zip with config.xml at
# the root plus an author-signature.xml). The fallback produces a package
# suitable for sideloading in developer mode.
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="$ROOT/app"
DIST_DIR="$ROOT/dist"
OUT="$DIST_DIR/SubTizen.wgt"

TIZEN_CLI="${TIZEN_CLI:-$HOME/tizen-studio/tools/ide/bin/tizen}"

mkdir -p "$DIST_DIR"
rm -f "$OUT"

if [ -x "$TIZEN_CLI" ]; then
    echo "==> Packaging with Tizen Studio CLI: $TIZEN_CLI"
    PROFILE="${TIZEN_PROFILE:-}"
    if [ -z "$PROFILE" ]; then
        echo "!! TIZEN_PROFILE is not set. Run: $TIZEN_CLI security-profiles list" >&2
        echo "!! Falling back to zip packaging." >&2
    else
        ( cd "$APP_DIR" && "$TIZEN_CLI" package -t wgt -s "$PROFILE" -o "$DIST_DIR" -- . )
        echo "==> Built $OUT"
        exit 0
    fi
fi

echo "==> Tizen Studio CLI not found; packaging as zip (sideload-ready)"
PYTHON="$(command -v python3 || command -v python || true)"
if command -v zip >/dev/null 2>&1; then
    ( cd "$APP_DIR" && zip -q -r -X "$OUT" . -x '.*' -x '*/.*' )
elif [ -n "$PYTHON" ]; then
    echo "==> zip not found; building the archive with $PYTHON"
    "$PYTHON" - "$APP_DIR" "$OUT" <<'PY'
"""A .wgt is a zip with config.xml at the root. Mirrors `zip -r -X`: files
only, forward slashes, no dotfiles, deterministic order."""
import os
import sys
import zipfile

app_dir, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as zf:
    for base, dirs, files in os.walk(app_dir):
        dirs[:] = sorted(d for d in dirs if not d.startswith('.'))
        for name in sorted(files):
            if name.startswith('.'):
                continue
            path = os.path.join(base, name)
            zf.write(path, os.path.relpath(path, app_dir).replace(os.sep, '/'))
PY
else
    echo "!! Neither zip nor python is available; cannot package." >&2
    exit 1
fi
echo "==> Built $OUT"

# List the contents; unzip is missing in the same places zip is, so fall back to Python.
if command -v unzip >/dev/null 2>&1; then
    unzip -l "$OUT" | tail -n +4 | head -n -2
elif [ -n "$PYTHON" ]; then
    "$PYTHON" - "$OUT" <<'PY'
import sys
import zipfile

for info in zipfile.ZipFile(sys.argv[1]).infolist():
    print('%9d  %s' % (info.file_size, info.filename))
PY
fi
