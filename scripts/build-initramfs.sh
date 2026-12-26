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

rm -rf "$STAGE"
mkdir -p "$STAGE"/{bin,sbin,dev,proc,sys,run,newroot}
install -m 0755 "$BUSYBOX" "$STAGE/bin/busybox"
install -m 0755 "$ROOT/initramfs/init" "$STAGE/init"

for applet in sh cat mkdir sleep mount umount switch_root uname; do
  if ! "$BUSYBOX" --list | grep -qx "$applet"; then
    printf 'BusyBox is missing required applet: %s\n' "$applet" >&2
    exit 1
  fi
done
for applet in sh cat mkdir sleep mount umount; do
  ln -sf busybox "$STAGE/bin/$applet"
done
ln -sf ../bin/busybox "$STAGE/sbin/switch_root"

(
  cd "$STAGE"
  find . -print0 | sort -z | cpio --null --create --format=newc --quiet
) | gzip -9 > "$OUT/initramfs.cpio.gz"

printf 'Initramfs: %s\n' "$OUT/initramfs.cpio.gz"
printf 'Contains a rescue init only; it does not contain Android or an iOS firmware image.\n'
