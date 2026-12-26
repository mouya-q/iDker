#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ROOTFS_DIR="${ROOTFS_DIR:-$ROOT/out/linux-root}"
IKERNEL_OUT="${IKERNEL_OUT:-$ROOT/out/ikernel-linux}"

if [ ! -x "$IKERNEL_OUT/ikernel" ]; then
  echo "Native Linux ikernel missing. Run scripts/build-ikernel.sh first." >&2
  exit 1
fi

FB_PANEL_OUT="${FB_PANEL_OUT:-$ROOT/out/fb-panel}"
FWPREP_OUT="${FWPREP_OUT:-$ROOT/out/fwprep}"
if [ ! -x "$FB_PANEL_OUT/idker-fb-panel" ]; then
  echo "Framebuffer adapter missing. Run scripts/build-fb-panel.sh first." >&2
  exit 1
fi
if [ ! -x "$FWPREP_OUT/fwprep" ]; then
  echo "Native fwprep missing. Run scripts/build-fwprep.sh first." >&2
  exit 1
fi

install -D -m 0755 "$IKERNEL_OUT/ikernel" "$ROOTFS_DIR/usr/local/bin/ikernel"
install -D -m 0755 "$FWPREP_OUT/fwprep" "$ROOTFS_DIR/usr/local/bin/fwprep"
install -D -m 0755 "$FB_PANEL_OUT/idker-fb-panel" "$ROOTFS_DIR/usr/local/bin/idker-fb-panel"
install -D -m 0755 "$ROOT/rootfs/sbin/idker-init" "$ROOTFS_DIR/sbin/idker-init"
install -D -m 0755 "$ROOT/scripts/install-ios-root.sh" "$ROOTFS_DIR/usr/local/sbin/idker-install-ios-root"
if [ ! -f "$ROOTFS_DIR/etc/idker.conf" ]; then
  install -D -m 0644 "$ROOT/rootfs/etc/idker.conf" "$ROOTFS_DIR/etc/idker.conf"
fi
mkdir -p "$ROOTFS_DIR/var/log" "$ROOTFS_DIR/var/lib/idroid/root"
mkdir -p "$ROOTFS_DIR/var/lib/idroid/root"

printf 'Staged ikernel and PID 1 launcher into %s\n' "$ROOTFS_DIR"
printf 'Place an iDroid-prepared guest root at %s/var/lib/idroid/root before boot.\n' "$ROOTFS_DIR"
printf 'No Apple firmware or guest volume was copied by this script.\n'
