#!/usr/bin/env bash
# Install the built library and support files into a staging root.
# Usage: scripts/stage.sh <path/to/libfprint-2.so.2.0.0> <destdir> <version>

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SO="$1"; DEST="$2"; VERSION="$3"

install -Dm755 "$SO" "$DEST/opt/fprint-extra/lib/libfprint-2.so.2.0.0"
ln -sfn libfprint-2.so.2.0.0 "$DEST/opt/fprint-extra/lib/libfprint-2.so.2"
ln -sfn libfprint-2.so.2.0.0 "$DEST/opt/fprint-extra/lib/libfprint-2.so"
install -Dm644 "$ROOT/src/fprintd-override.conf" \
    "$DEST/usr/lib/systemd/system/fprintd.service.d/fprint-extra.conf"
install -Dm755 "$ROOT/src/sleep-hook" "$DEST/usr/lib/systemd/system-sleep/fprint-extra"
install -Dm755 "$ROOT/src/fprint-extra" "$DEST/usr/bin/fprint-extra"
sed -i "s/@VERSION@/$VERSION/" "$DEST/usr/bin/fprint-extra"
install -Dm644 "$ROOT/README.md" "$DEST/usr/share/doc/fprint-extra/README.md"
install -Dm644 "$ROOT/libfprint/COPYING" "$DEST/usr/share/licenses/fprint-extra/COPYING"
install -Dm644 "$ROOT/packaging/hooks.sh" "$DEST/usr/share/fprint-extra/hooks.sh"
