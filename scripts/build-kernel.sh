#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=device/umi/sources.env
. "$ROOT/device/umi/sources.env"

KERNEL_SRC="${KERNEL_SRC:-$ROOT/work/kernel-umi}"
OUT="${KERNEL_OUT:-$ROOT/out/kernel-umi}"
JOBS="${JOBS:-$(nproc)}"
CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
KERNEL_CC="${CC:-${CROSS_COMPILE}gcc}"
KERNEL_LD="${LD:-${CROSS_COMPILE}ld}"
KERNEL_HOST_EXTRACFLAGS="${HOST_EXTRACFLAGS:-} -fcommon -I$KERNEL_SRC/scripts/dtc/libfdt"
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

command -v "$KERNEL_CC" >/dev/null || {
  printf 'Missing kernel compiler: %s\n' "$KERNEL_CC" >&2
  exit 1
}
command -v "$KERNEL_LD" >/dev/null || {
  printf 'Missing kernel linker: %s\n' "$KERNEL_LD" >&2
  exit 1
}

mkdir -p "$OUT"
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" CC="$KERNEL_CC" LD="$KERNEL_LD" HOST_EXTRACFLAGS="$KERNEL_HOST_EXTRACFLAGS" "$KERNEL_DEFCONFIG"
"$KERNEL_SRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" "$FRAGMENT"
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" CC="$KERNEL_CC" LD="$KERNEL_LD" HOST_EXTRACFLAGS="$KERNEL_HOST_EXTRACFLAGS" olddefconfig
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" CC="$KERNEL_CC" LD="$KERNEL_LD" HOST_EXTRACFLAGS="$KERNEL_HOST_EXTRACFLAGS" -j"$JOBS" Image.gz-dtb

IMAGE="$OUT/arch/arm64/boot/Image.gz-dtb"
if [ ! -s "$IMAGE" ]; then
  echo "Kernel target completed but Image.gz-dtb was not produced." >&2
  exit 1
fi

printf '\nKernel image: %s\n' "$IMAGE"
printf 'DTBs: %s\n' "$OUT/arch/arm64/boot/dts"
printf 'This is a kernel build artifact, not a flashable boot image.\n'
