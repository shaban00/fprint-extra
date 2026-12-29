#!/usr/bin/env bash
# Build the patched libfprint shared library.
# Usage: scripts/build-lib.sh [builddir]

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${1:-$ROOT/libfprint/builddir}"

rm -rf "$BUILD"
meson setup "$BUILD" "$ROOT/libfprint" \
    --buildtype=release \
    -Dtests=false -Dexamples=false -Ddoc=false -Dgtk-examples=false \
    -Dintrospection=false -Dudev_rules=disabled -Dudev_hwdb=disabled >&2
meson compile -C "$BUILD" >&2

SO="$BUILD/libfprint/libfprint-2.so.2.0.0"
[[ -f "$SO" ]] || { echo "build produced no $SO" >&2; exit 1; }
echo "$SO"
