#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IPSW="${1:-}"
ROOTFS_DIR="${ROOTFS_DIR:-$ROOT/out/linux-root}"
IKERNEL="${IKERNEL:-$ROOT/out/ikernel-linux/ikernel}"
FWPREP="${FWPREP:-$ROOT/out/fwprep/fwprep}"
FIRMWARE_WORK="${FIRMWARE_WORK:-$ROOT/out/firmware-work}"
DEVICE="${IDROID_DEVICE:-iPhone14,7}"

if [ -z "$IPSW" ] || [ ! -f "$IPSW" ]; then
  echo "usage: $0 /path/to/iPhone14,7.ipsw" >&2
  exit 2
fi
case "$IPSW" in
  /*) ;;
  *) IPSW="$PWD/$IPSW" ;;
esac

for binary in "$IKERNEL" "$FWPREP"; do
  if [ ! -x "$binary" ]; then
    printf 'Required executable missing: %s\n' "$binary" >&2
    exit 1
  fi
done

DEST="$ROOTFS_DIR/var/lib/idroid/root"
if [ -e "$DEST" ]; then
  echo "Refusing to overwrite an existing iDroid root: $DEST" >&2
  echo "Move it aside deliberately before starting a fresh install." >&2
  exit 1
fi

mkdir -p "$ROOTFS_DIR" "$FIRMWARE_WORK"
AVAILABLE_KB="$(df -Pk "$ROOTFS_DIR" | awk 'NR == 2 { print $4 }')"
if [ -n "$AVAILABLE_KB" ] && [ "$AVAILABLE_KB" -lt 41943040 ]; then
  echo "At least 40 GiB of free space is recommended for the prepared iOS root." >&2
  echo "Available: $((AVAILABLE_KB / 1048576)) GiB" >&2
  exit 1
fi

printf 'Preparing iOS root from %s\n' "$IPSW"
printf 'Device profile: %s\n' "$DEVICE"
printf 'Destination: %s\n' "$DEST"
printf 'This can consume tens of GiB and several minutes of CPU and storage I/O.\n'

"$FWPREP" install \
  -local-ipsw \
  -firmware "$FIRMWARE_WORK" \
  -root "$DEST" \
  -ikernel "$IKERNEL" \
  -device "$DEVICE" < "$IPSW"

for required in \
  "$DEST/sbin/launchd" \
  "$DEST/.system-volume" \
  "$DEST/private/var/.data-volume" \
  "$DEST/System/Library/Caches/idroid/registry.bin"; do
  if [ ! -e "$required" ]; then
    printf 'fwprep did not produce required path: %s\n' "$required" >&2
    exit 1
  fi
done

printf 'iDroid root prepared successfully: %s\n' "$DEST"
printf 'Next: scripts/stage-ikernel.sh, then build the full Linux root filesystem.\n'
