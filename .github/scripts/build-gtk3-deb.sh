#!/bin/bash
# Build Double Commander with the GTK3 widgetset and package it as a .deb
#
# Usage: build-gtk3-deb.sh <doublecmd-source-dir> <output-dir> <version> [patch-dir]
#   version:   upstream version without the leading "v", e.g. 1.2.11
#   patch-dir: optional directory of *.patch files applied (patch -p1) before building
#   PKG_REV:   environment variable, Debian revision (default 1); bump it when the
#              patches change so apt treats the new package as an upgrade
#
# Requires: fpc, lazbuild (Lazarus >= 4.99 / fixes_5), libgtk-3-dev,
#           libdbus-1-dev, dpkg-dev, file
#
# The resulting package (doublecmd-gtk3) is self-contained and replaces the
# split distribution packages doublecmd-common / -gtk / -plugins / -qt / -qt6.

set -euo pipefail

SRC_DIR=$(realpath "$1")
OUT_DIR=$(realpath -m "$2")
DC_VER="$3"
PATCH_DIR=""
[ -n "${4:-}" ] && PATCH_DIR=$(realpath "$4")
PKG_NAME=doublecmd-gtk3
PKG_VER="${DC_VER}-${PKG_REV:-1}~gtk3"
ARCH=$(dpkg --print-architecture)
LAZ_VER=$(lazbuild --version | tail -n1)

mkdir -p "$OUT_DIR"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ROOT="$STAGE/$PKG_NAME"

# 1. Patch and build
pushd "$SRC_DIR" >/dev/null
if [ -n "$PATCH_DIR" ]; then
  for P in $(ls "$PATCH_DIR"/*.patch 2>/dev/null | sort); do
    echo "Applying $(basename "$P")"
    patch -p1 --forward --no-backup-if-mismatch < "$P"
  done
fi
install/linux/update-revision.sh ./ ./ >/dev/null 2>&1 || true
./build.sh release gtk3

# 2. Install into the staging tree (same layout as the Debian packages)
./install/linux/install.sh --install-prefix="$ROOT"
popd >/dev/null

# 3. Strip ELF files (plugins have non-standard extensions)
mapfile -t ELFS < <(find "$ROOT/usr/lib/doublecmd" -type f -exec sh -c 'file -b "$1" | grep -q "^ELF" && echo "$1"' _ {} \;)
strip --strip-unneeded "${ELFS[@]}"

# 4. Shared library dependencies
pushd "$ROOT" >/dev/null
mkdir -p debian && printf 'Source: doublecmd\n' > debian/control
DEPS=$(dpkg-shlibdeps -O --ignore-missing-info "${ELFS[@]#$ROOT/}" 2>/dev/null | sed 's/^shlibs:Depends=//')
rm -rf debian
popd >/dev/null

# 5. Control file
mkdir -p "$ROOT/DEBIAN"
cat > "$ROOT/DEBIAN/control" <<EOF
Package: $PKG_NAME
Version: $PKG_VER
Architecture: $ARCH
Maintainer: Unofficial build <noreply@localhost>
Installed-Size: $(du -sk "$ROOT/usr" | cut -f1)
Depends: $DEPS
Suggests: libunrar5 | libunrar, mplayer
Provides: doublecmd
Conflicts: doublecmd, doublecmd-common, doublecmd-gtk, doublecmd-plugins, doublecmd-qt, doublecmd-qt6
Replaces: doublecmd, doublecmd-common, doublecmd-gtk, doublecmd-plugins, doublecmd-qt, doublecmd-qt6
Section: utils
Priority: optional
Homepage: https://doublecmd.sourceforge.io
Description: twin-panel (commander-style) file manager (GTK3, unofficial build)
 Double Commander $DC_VER built with the Lazarus $LAZ_VER GTK3 widgetset.
 Self-contained: replaces doublecmd-common, doublecmd-gtk and
 doublecmd-plugins (includes the bundled plugins). Unofficial build.
EOF

# 6. Build the package
DEB="$OUT_DIR/${PKG_NAME}_${PKG_VER}_${ARCH}.deb"
dpkg-deb --root-owner-group --build -Zxz "$ROOT" "$DEB"
echo "Package: $DEB"
