#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../device/umi/sources.env
. "$ROOT/device/umi/sources.env"

KERNEL_SRC="${KERNEL_SRC:-$ROOT/work/kernel-umi}"
OUT="${KERNEL_OUT:-$ROOT/out/kernel-umi}"
JOBS="${JOBS:-$(nproc)}"
CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
FRAGMENT="$ROOT/device/umi/idker.fragment"

if [ ! -f "$KERNEL_SRC/Makefile" ]; then
  echo "Kernel source not found. Run scripts/fetch-sources.sh first." >&2
  exit 1
fi

actual_version="$(sed -n 's/^VERSION = //p' "$KERNEL_SRC/Makefile").$(sed -n 's/^PATCHLEVEL = //p' "$KERNEL_SRC/Makefile").$(sed -n 's/^SUBLEVEL = //p' "$KERNEL_SRC/Makefile")"
if [ "$actual_version" != "$KERNEL_VERSION" ]; then
  printf 'Kernel version mismatch: expected %s, source reports %s\n' "$KERNEL_VERSION" "$actual_version" >&2
  exit 1
fi

command -v "${CROSS_COMPILE}gcc" >/dev/null || {
  printf 'Missing cross compiler: %sgcc\n' "$CROSS_COMPILE" >&2
  exit 1
}

mkdir -p "$OUT"
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" "$KERNEL_DEFCONFIG"
"$KERNEL_SRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" "$FRAGMENT"
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" olddefconfig
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" Image.gz-dtb

IMAGE="$OUT/arch/arm64/boot/Image.gz-dtb"
if [ ! -s "$IMAGE" ]; then
  echo "Kernel target completed but Image.gz-dtb was not produced." >&2
  exit 1
fi

printf '\nKernel image: %s\n' "$IMAGE"
printf 'DTBs: %s\n' "$OUT/arch/arm64/boot/dts"
printf 'This is a kernel build artifact, not a flashable boot image.\n'
