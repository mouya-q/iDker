#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LIB="$ROOT/root/modules/idker/bin/image-header.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

assert_line() {
  local expected="$1"
  local output="$2"
  if ! printf '%s\n' "$output" | grep -Fxq "$expected"; then
    printf 'Missing expected line: %s\nOutput:\n%s\n' "$expected" "$output" >&2
    exit 1
  fi
}

BOOT="$TMP/boot.img"
{
  printf 'ANDROID!'
  dd if=/dev/zero bs=1 count=28 2>/dev/null
  printf '\000\020\000\000'
  printf '\004\000\000\000'
} > "$BOOT"
BOOT_RESULT="$(sh -c '. "$1"; idker_probe_boot_image "$2" boot' sh "$LIB" "$BOOT")"
assert_line "boot_image_status	recognized" "$BOOT_RESULT"
assert_line "boot_image_header_version	4" "$BOOT_RESULT"
assert_line "boot_image_page_size	4096" "$BOOT_RESULT"

VENDOR_BOOT="$TMP/vendor_boot.img"
printf 'VNDRBOOT\004\000\000\000\000\020\000\000' > "$VENDOR_BOOT"
VENDOR_RESULT="$(sh -c '. "$1"; idker_probe_vendor_boot_image "$2"' sh "$LIB" "$VENDOR_BOOT")"
assert_line "vendor_boot_image_status	recognized" "$VENDOR_RESULT"
assert_line "vendor_boot_image_header_version	4" "$VENDOR_RESULT"
assert_line "vendor_boot_image_page_size	4096" "$VENDOR_RESULT"

VBMETA="$TMP/vbmeta.img"
printf 'AVB0' > "$VBMETA"
VBMETA_RESULT="$(sh -c '. "$1"; idker_probe_vbmeta_image "$2"' sh "$LIB" "$VBMETA")"
assert_line "vbmeta_image_status	recognized_magic_only" "$VBMETA_RESULT"
assert_line "vbmeta_image_magic	AVB0" "$VBMETA_RESULT"

UNKNOWN="$TMP/unknown.img"
printf 'not-boot' > "$UNKNOWN"
UNKNOWN_RESULT="$(sh -c '. "$1"; idker_probe_boot_image "$2" boot' sh "$LIB" "$UNKNOWN")"
assert_line "boot_image_status	unknown_magic" "$UNKNOWN_RESULT"

printf 'Android boot header tests passed.\n'
