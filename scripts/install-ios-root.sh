#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

IPSW="${1:-}"
IKERNEL="${IKERNEL:-/usr/local/bin/ikernel}"
FWPREP="${FWPREP:-/usr/local/bin/fwprep}"
IDROID_ROOT="${IDROID_ROOT:-/var/lib/idroid/root}"
FIRMWARE_WORK="${FIRMWARE_WORK:-/var/cache/idker/firmware-work}"
DEVICE="${IDROID_DEVICE:-iPhone14,7}"

case "$(uname -m)" in
  aarch64|arm64) ;;
  *)
    echo "This installer executes the ARM64 ikernel and must run on the UMI under native AArch64 Linux." >&2
    echo "Boot the standalone Linux rootfs first; then run this script on the phone." >&2
    exit 1
    ;;
esac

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
    printf 'Required AArch64 executable missing: %s\n' "$binary" >&2
    exit 1
  fi
done

if [ -e "$IDROID_ROOT" ]; then
  echo "Refusing to overwrite an existing iDroid root: $IDROID_ROOT" >&2
  echo "Move it aside deliberately before starting a fresh install." >&2
  exit 1
fi

mkdir -p "$(dirname "$IDROID_ROOT")" "$FIRMWARE_WORK"
AVAILABLE_KB="$(df -Pk "$(dirname "$IDROID_ROOT")" | awk 'NR == 2 { print $4 }')"
if [ -n "$AVAILABLE_KB" ] && [ "$AVAILABLE_KB" -lt 41943040 ]; then
  echo "At least 40 GiB of free space is recommended for the prepared iOS root." >&2
  echo "Available: $((AVAILABLE_KB / 1048576)) GiB" >&2
  exit 1
fi

printf 'Preparing iOS root from %s\n' "$IPSW"
printf 'Device profile: %s\n' "$DEVICE"
printf 'Destination: %s\n' "$IDROID_ROOT"
printf 'This can consume tens of GiB and several minutes of CPU and storage I/O.\n'

"$FWPREP" install \
  -local-ipsw \
  -firmware "$FIRMWARE_WORK" \
  -root "$IDROID_ROOT" \
  -ikernel "$IKERNEL" \
  -device "$DEVICE" < "$IPSW"

for required in \
  "$IDROID_ROOT/sbin/launchd" \
  "$IDROID_ROOT/.system-volume" \
  "$IDROID_ROOT/private/var/.data-volume" \
  "$IDROID_ROOT/System/Library/Caches/idroid/registry.bin"; do
  if [ ! -e "$required" ]; then
    printf 'fwprep did not produce required path: %s\n' "$required" >&2
    exit 1
  fi
done

printf 'iDroid root prepared successfully: %s\n' "$IDROID_ROOT"
printf 'Next: reboot the iDker environment; PID 1 will run fwprep data before launchd.\n'
