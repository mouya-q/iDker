#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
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
KERNEL_HOST_CFLAGS="${HOSTCFLAGS:-} -fcommon"
FRAGMENT="$ROOT/device/umi/idker.fragment"
PATCH_FILE="$ROOT/patches/umi/0001-arm64-hwconf-strict-prototype.patch"
VS_BLOCK_PATCH="$ROOT/patches/umi/0002-block-vs-block-client-ida-return.patch"
VIDC_PATCH="$ROOT/patches/umi/0003-vidc-debug-inline-linkage.patch"
FBDEV_PATCH="$ROOT/patches/umi/0004-drm-msm-add-techpack-fbdev-helper.patch"
GSI_PATCH="$ROOT/patches/umi/0005-gsi-genksyms-packed-return.patch"
PFK_PATCH="$ROOT/patches/umi/0006-pfk-inline-stubs-match-ice-prototypes.patch"
HWCONF_FILE="$KERNEL_SRC/arch/arm64/kernel/hwconf_manager.c"
VS_BLOCK_FILE="$KERNEL_SRC/drivers/block/vs_block_client.c"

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

if [ ! -f "$HWCONF_FILE" ]; then
  echo "UMI hwconf source is missing: $HWCONF_FILE" >&2
  exit 1
fi
if ! grep -Fq 'static char *hw_item_dump(void)' "$HWCONF_FILE"; then
  command -v patch >/dev/null || { echo "patch utility is required." >&2; exit 1; }
  patch -d "$KERNEL_SRC" -p1 --forward < "$PATCH_FILE"
fi
if [ ! -f "$VS_BLOCK_FILE" ]; then
  echo "UMI virtual block client source is missing: $VS_BLOCK_FILE" >&2
  exit 1
fi
if ! grep -Fq 'ret = ida_alloc_range(&vs_block_ida, 0, ~0U, GFP_KERNEL);' "$VS_BLOCK_FILE"; then
  patch -d "$KERNEL_SRC" -p1 --forward < "$VS_BLOCK_PATCH"
fi

VIDC_HEADER="$KERNEL_SRC/techpack/video/msm/vidc/msm_vidc_debug.h"
if [ ! -f "$VIDC_HEADER" ]; then
  echo "UMI VIDC debug header is missing: $VIDC_HEADER" >&2
  exit 1
fi
if grep -Fq 'inline bool is_print_allowed' "$VIDC_HEADER"; then
  patch -d "$KERNEL_SRC" -p1 --forward < "$VIDC_PATCH"
fi

FBDEV_MAKEFILE="$KERNEL_SRC/techpack/display/msm/Makefile"
FBDEV_SOURCE="$KERNEL_SRC/techpack/display/msm/msm_fbdev.c"
if [ ! -f "$FBDEV_MAKEFILE" ]; then
  echo "UMI techpack display Makefile is missing: $FBDEV_MAKEFILE" >&2
  exit 1
fi
# shellcheck disable=SC2016
if ! grep -Fq 'msm_drm-$(CONFIG_DRM_FBDEV_EMULATION) += msm_fbdev.o' "$FBDEV_MAKEFILE"; then
  patch -d "$KERNEL_SRC" -p1 --forward < "$FBDEV_PATCH"
fi
if [ ! -s "$FBDEV_SOURCE" ] || ! grep -Fq 'struct drm_fb_helper *msm_fbdev_init' "$FBDEV_SOURCE"; then
  echo "UMI fbdev helper implementation was not staged correctly." >&2
  exit 1
fi

GSI_SOURCE="$KERNEL_SRC/drivers/platform/msm/gsi/gsi.c"
if [ ! -f "$GSI_SOURCE" ]; then
  echo "UMI GSI driver source is missing: $GSI_SOURCE" >&2
  exit 1
fi
if grep -Fq 'static union __packed gsi_channel_scratch __gsi_update_mhi_channel_scratch' "$GSI_SOURCE"; then
  patch -d "$KERNEL_SRC" -p1 --forward < "$GSI_PATCH"
elif ! grep -Fq 'static union gsi_channel_scratch __gsi_update_mhi_channel_scratch' "$GSI_SOURCE"; then
  echo "UMI GSI genksyms workaround did not match the pinned source." >&2
  exit 1
fi

PFK_FILE="$KERNEL_SRC/include/linux/pfk.h"
if [ ! -f "$PFK_FILE" ]; then
  echo "UMI PFK header is missing: $PFK_FILE" >&2
  exit 1
fi
if grep -Fq 'static inline void pfk_clear_on_reset(void)' "$PFK_FILE"; then
  patch -d "$KERNEL_SRC" -p1 --forward < "$PFK_PATCH"
elif ! grep -Fq 'static inline void pfk_clear_on_reset(struct ice_device *ice_dev)' "$PFK_FILE"; then
  echo "UMI PFK stub prototype workaround did not match the pinned source." >&2
  exit 1
fi

mkdir -p "$OUT"
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" CC="$KERNEL_CC" LD="$KERNEL_LD" HOSTCFLAGS="$KERNEL_HOST_CFLAGS" "$KERNEL_DEFCONFIG"
"$KERNEL_SRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" "$FRAGMENT"
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" CC="$KERNEL_CC" LD="$KERNEL_LD" HOSTCFLAGS="$KERNEL_HOST_CFLAGS" olddefconfig
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" CC="$KERNEL_CC" LD="$KERNEL_LD" HOSTCFLAGS="$KERNEL_HOST_CFLAGS" -j"$JOBS" Image.gz-dtb

IMAGE="$OUT/arch/arm64/boot/Image.gz-dtb"
if [ ! -s "$IMAGE" ]; then
  echo "Kernel target completed but Image.gz-dtb was not produced." >&2
  exit 1
fi

printf '\nKernel image: %s\n' "$IMAGE"
printf 'DTBs: %s\n' "$OUT/arch/arm64/boot/dts"
printf 'This is a kernel build artifact, not a flashable boot image.\n'
