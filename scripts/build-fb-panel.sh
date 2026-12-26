#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${FB_PANEL_OUT:-$ROOT/out/fb-panel}"
CC="${CC:-}"
CFLAGS="${CFLAGS:--O2 -pipe}"
STATIC="${STATIC:-0}"
read -r -a EXTRA_CFLAGS <<< "$CFLAGS"
mkdir -p "$OUT"

if [ -z "$CC" ]; then
  case "$(uname -m)" in
    aarch64|arm64) CC=cc ;;
    *) CC=aarch64-linux-gnu-gcc ;;
  esac
fi
command -v "$CC" >/dev/null || {
  printf 'Compiler not found: %s\n' "$CC" >&2
  exit 1
}

LINK_FLAGS=()
if [ "$STATIC" = "1" ]; then LINK_FLAGS+=(-static); fi
"$CC" -std=c11 -Wall -Wextra -Werror "${EXTRA_CFLAGS[@]}" \
  "${LINK_FLAGS[@]}" "$ROOT/host/fb-panel.c" -o "$OUT/idker-fb-panel"
file "$OUT/idker-fb-panel"
printf 'Linux framebuffer adapter: %s\n' "$OUT/idker-fb-panel"
