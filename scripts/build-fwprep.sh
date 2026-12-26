#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=device/umi/sources.env
. "$ROOT/device/umi/sources.env"

IDROID_SRC="${IDROID_SRC:-$ROOT/work/iDroid}"
if [ ! -x "$IDROID_SRC/scripts/build-fwprep.sh" ]; then
  echo "iDroid source missing. Run scripts/fetch-sources.sh first." >&2
  exit 1
fi
command -v go >/dev/null || {
  echo "Go is required; upstream fwprep currently declares Go 1.26.0." >&2
  exit 1
}

HOST_ARCH="$(uname -m)"
case "$HOST_ARCH" in
  aarch64|arm64)
    TARGET_CC="${CC:-gcc}"
    ;;
  *)
    TARGET_CC="${CC:-aarch64-linux-gnu-gcc}"
    ;;
esac
command -v "$TARGET_CC" >/dev/null || {
  printf 'AArch64 Linux C compiler not found: %s\n' "$TARGET_CC" >&2
  exit 1
}

(
  cd "$IDROID_SRC"
  GOOS=linux GOARCH=arm64 CC="$TARGET_CC" ./scripts/build-fwprep.sh host
)

BIN="$IDROID_SRC/build/host/fwprep"
if [ ! -x "$BIN" ]; then
  echo "Upstream fwprep build completed without build/host/fwprep." >&2
  exit 1
fi

OUT="${FWPREP_OUT:-$ROOT/out/fwprep}"
install -D -m 0755 "$BIN" "$OUT/fwprep"
file "$OUT/fwprep"
printf 'Native Linux/AArch64 firmware preparation tool: %s\n' "$OUT/fwprep"
