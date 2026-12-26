#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUSYBOX="${BUSYBOX:-$(command -v busybox || true)}"
OUT="${INITRAMFS_OUT:-$ROOT/out/initramfs}"
STAGE="$OUT/root"

if [ -z "$BUSYBOX" ] || [ ! -x "$BUSYBOX" ]; then
  echo "BusyBox is required. Set BUSYBOX=/path/to/busybox." >&2
  exit 1
fi
command -v cpio >/dev/null || { echo "cpio is required." >&2; exit 1; }
command -v gzip >/dev/null || { echo "gzip is required." >&2; exit 1; }
command -v file >/dev/null || { echo "file is required." >&2; exit 1; }

BUSYBOX_TYPE="$(file -Lb "$BUSYBOX")"
case "$BUSYBOX_TYPE" in
  *"ARM aarch64"*"statically linked"*) ;;
  *)
    printf 'BusyBox must be a statically linked AArch64 ELF; got: %s\n' "$BUSYBOX_TYPE" >&2
    exit 1
    ;;
esac

rm -rf "$STAGE"
mkdir -p "$STAGE"/{bin,sbin,dev,proc,sys,run,newroot}
install -m 0755 "$BUSYBOX" "$STAGE/bin/busybox"
install -m 0755 "$ROOT/initramfs/init" "$STAGE/init"

# Do not execute the target AArch64 BusyBox on the build host.
# Ensure this BusyBox configuration includes every applet listed below;
# verify them on the target with /bin/busybox --list before boot.
for applet in sh cat mkdir sleep mount umount uname; do
  ln -sf busybox "$STAGE/bin/$applet"
done
ln -sf ../bin/busybox "$STAGE/sbin/switch_root"

(
  cd "$STAGE"
  find . -print0 | sort -z | cpio --null --create --format=newc --quiet
) | gzip -9 > "$OUT/initramfs.cpio.gz"

printf 'Initramfs: %s\n' "$OUT/initramfs.cpio.gz"
printf 'Contains a rescue init only; it does not contain Android or an iOS firmware image.\n'
