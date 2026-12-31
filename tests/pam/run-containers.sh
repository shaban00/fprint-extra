#!/usr/bin/env bash
# Run the PAM tests in throwaway containers (podman or docker). Nothing on the
# host is changed.
#
#   tests/pam/run-containers.sh [arch] [debian] [fedora]     (default: all)
#
# Image overrides: KF_IMG_ARCH, KF_IMG_DEBIAN, KF_IMG_FEDORA.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENGINE="$(command -v podman || command -v docker || true)"
[[ -n "$ENGINE" ]] || { echo "need podman or docker" >&2; exit 1; }

declare -A IMG=(
    [arch]="${KF_IMG_ARCH:-docker.io/library/archlinux:latest}"
    [debian]="${KF_IMG_DEBIAN:-docker.io/library/debian:12}"
    [fedora]="${KF_IMG_FEDORA:-registry.fedoraproject.org/fedora:latest}"
)
OLD="$(mktemp -d)"
trap 'rm -rf "$OLD"' EXIT
# The 1.0.0 tool, to test upgrades of existing installs.
git -C "$ROOT" show 38e6867:src/fprint-extra > "$OLD/fprint-extra"
chmod 755 "$OLD/fprint-extra"

rc=0
for d in "${@:-arch debian fedora}"; do
    for t in $d; do
        echo "######## $t (${IMG[$t]})"
        "$ENGINE" run --rm -v "$ROOT:/src:ro,Z" -v "$OLD:/old:ro,Z" "${IMG[$t]}" \
            bash /src/tests/pam/run.sh "$t" || rc=1
    done
done
exit $rc
