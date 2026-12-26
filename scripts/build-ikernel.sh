#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/device/umi/sources.env"

IDROID_SRC="${IDROID_SRC:-$ROOT/work/iDroid}"
OUT="${IKERNEL_OUT:-$ROOT/out/ikernel-linux}"
CMAKE_GENERATOR="${CMAKE_GENERATOR:-Ninja}"

if [ ! -f "$IDROID_SRC/CMakeLists.txt" ]; then
  echo "iDroid source not found. Run scripts/fetch-sources.sh first." >&2
  exit 1
fi

HOST_ARCH="$(uname -m)"
CMAKE_ARGS=()
if [ "$HOST_ARCH" != "aarch64" ] && [ "$HOST_ARCH" != "arm64" ]; then
  command -v aarch64-linux-gnu-g++ >/dev/null || {
    echo "Install g++-aarch64-linux-gnu or build on an AArch64 Linux host." >&2
    exit 1
  }
  CMAKE_ARGS+=(
    -DCMAKE_SYSTEM_NAME=Linux
    -DCMAKE_SYSTEM_PROCESSOR=aarch64
    -DCMAKE_CXX_COMPILER=aarch64-linux-gnu-g++
    -DCMAKE_ASM_COMPILER=aarch64-linux-gnu-gcc
  )
fi

cmake -S "$IDROID_SRC" -B "$OUT" -G "$CMAKE_GENERATOR" \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  "${CMAKE_ARGS[@]}"
cmake --build "$OUT" --parallel "${JOBS:-$(nproc)}"

if [ ! -x "$OUT/ikernel" ]; then
  echo "Build finished without an executable ikernel." >&2
  exit 1
fi

file "$OUT/ikernel"
printf 'Native Linux ikernel: %s\n' "$OUT/ikernel"
