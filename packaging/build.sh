#!/usr/bin/env bash
# Build the library and a native package for one distribution family.
#
#   packaging/build.sh <arch|debian|fedora|opensuse> [--deps]
#
#   --deps   install build dependencies first (used by CI containers)
#
# Packages are written to dist/.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:?usage: packaging/build.sh <arch|debian|fedora|opensuse> [--deps]}"
DEPS="${2:-}"
VERSION="${KF_VERSION:-$(cat "$ROOT/VERSION")}"
VERSION="${VERSION#v}"
HOMEPAGE="${KF_HOMEPAGE:-https://github.com/shaban00/fprint-extra}"
MAINTAINER="${KF_MAINTAINER:-fprint-extra maintainers <noreply@users.noreply.github.com>}"
DIST="$ROOT/dist"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Build dependencies by pkg-config name (dnf/zypper resolve these directly).
PKGCONFIG_DEPS="pkgconfig(glib-2.0) pkgconfig(gio-unix-2.0) pkgconfig(gusb) pkgconfig(gudev-1.0) pkgconfig(openssl) pkgconfig(pixman-1)"

install_deps() {
    case "$TARGET" in
        arch)
            pacman -Syu --noconfirm --needed base-devel meson git glib2 glib2-devel libgusb libgudev openssl pixman ;;
        debian)
            export DEBIAN_FRONTEND=noninteractive
            apt-get update
            apt-get install -y --no-install-recommends meson ninja-build pkg-config gcc g++ libc6-dev \
                libglib2.0-dev libgusb-dev libgudev-1.0-dev libssl-dev libpixman-1-dev dpkg-dev git ;;
        fedora)
            dnf install -y meson ninja-build gcc gcc-c++ rpm-build git $PKGCONFIG_DEPS ;;
        opensuse)
            zypper --non-interactive install --force-resolution meson ninja gcc gcc-c++ rpm-build git libopenssl-devel ${PKGCONFIG_DEPS/pkgconfig(openssl) /} ;;
        *) echo "unknown target $TARGET" >&2; exit 1 ;;
    esac
}

[[ "$DEPS" == "--deps" ]] && install_deps

echo "==> Building libfprint ($TARGET, $VERSION)"
SO="$("$ROOT/scripts/build-lib.sh" "$WORK/build" | tail -n 1)"

STAGE="$WORK/stage"
"$ROOT/scripts/stage.sh" "$SO" "$STAGE" "$VERSION"
mkdir -p "$DIST"

case "$TARGET" in
    debian)
        mkdir -p "$STAGE/DEBIAN"
        sed -e "s|@VERSION@|$VERSION|" -e "s|@HOMEPAGE@|$HOMEPAGE|" -e "s|@MAINTAINER@|$MAINTAINER|" \
            "$ROOT/packaging/debian/control.in" > "$STAGE/DEBIAN/control"
        install -m755 "$ROOT/packaging/debian/postinst" "$ROOT/packaging/debian/prerm" \
            "$ROOT/packaging/debian/postrm" "$STAGE/DEBIAN/"
        OUT="$DIST/fprint-extra_${VERSION}-1_amd64.deb"
        dpkg-deb --root-owner-group -Zxz --build "$STAGE" "$OUT"
        ;;
    fedora|opensuse)
        TOP="$WORK/rpmbuild"; mkdir -p "$TOP"
        rpmbuild -bb \
            --define "_topdir $TOP" \
            --define "stage $STAGE" \
            --define "kf_version $VERSION" \
            --define "kf_release 1.$TARGET" \
            --define "kf_homepage $HOMEPAGE" \
            "$ROOT/packaging/rpm/fprint-extra.spec"
        cp "$TOP"/RPMS/x86_64/*.rpm "$DIST/"
        OUT="$(ls "$DIST"/fprint-extra-*."$TARGET".x86_64.rpm)"
        ;;
    arch)
        PKGDIR="$WORK/arch"; mkdir -p "$PKGDIR"
        cp "$ROOT/packaging/arch/PKGBUILD" "$ROOT/packaging/arch/fprint-extra.install" "$PKGDIR/"
        if [[ $EUID -eq 0 ]]; then   # makepkg refuses to run as root
            id builder >/dev/null 2>&1 || useradd -m builder
            chown -R builder "$WORK" "$DIST"
            chmod 755 "$WORK"
            su builder -c "cd '$PKGDIR' && STAGE='$STAGE' VERSION='$VERSION' HOMEPAGE='$HOMEPAGE' PKGDEST='$DIST' makepkg -f --nodeps"
        else
            (cd "$PKGDIR" && STAGE="$STAGE" VERSION="$VERSION" HOMEPAGE="$HOMEPAGE" PKGDEST="$DIST" makepkg -f --nodeps)
        fi
        OUT="$(ls "$DIST"/fprint-extra-"$VERSION"-1-x86_64.pkg.tar.zst)"
        ;;
esac

echo "==> Built $OUT"
