#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
#
# Bounded, read-only Android boot image header inspection.
# The caller must validate that the input is a resolved /dev/block node.

idker_image_read_hex() {
  od -An -tx1 -N "$2" "$1" 2>/dev/null |
    tr -d '[:space:]' |
    tr '[:upper:]' '[:lower:]'
}

idker_image_read_u32() {
  od -An -tu4 -j "$2" -N 4 "$1" 2>/dev/null | tr -d '[:space:]'
}

idker_probe_boot_image() (
  image_path="$1"
  prefix="$2"
  magic="$(idker_image_read_hex "$image_path" 8)"

  if [ "$magic" != "414e44524f494421" ]; then
    printf '%s_image_status\tunknown_magic\n' "$prefix"
    return 0
  fi

  version="$(idker_image_read_u32 "$image_path" 40)"
  case "$version" in
    ''|*[!0-9]*) version=unknown ;;
  esac

  case "$version" in
    0|1|2)
      page_size="$(idker_image_read_u32 "$image_path" 36)"
      [ -n "$page_size" ] || page_size=unknown
      status=recognized
      ;;
    3|4)
      page_size=4096
      status=recognized
      ;;
    *)
      page_size=unknown
      status=unsupported_header_version
      ;;
  esac

  printf '%s_image_status\t%s\n' "$prefix" "$status"
  printf '%s_image_header_version\t%s\n' "$prefix" "$version"
  printf '%s_image_page_size\t%s\n' "$prefix" "$page_size"
)

idker_probe_vendor_boot_image() (
  image_path="$1"
  magic="$(idker_image_read_hex "$image_path" 8)"

  if [ "$magic" != "564e4452424f4f54" ]; then
    printf 'vendor_boot_image_status\tunknown_magic\n'
    return 0
  fi

  version="$(idker_image_read_u32 "$image_path" 8)"
  page_size="$(idker_image_read_u32 "$image_path" 12)"
  case "$version" in
    3|4) status=recognized ;;
    ''|*[!0-9]*) version=unknown; status=invalid_header_version ;;
    *) status=unsupported_header_version ;;
  esac
  [ -n "$page_size" ] || page_size=unknown

  printf 'vendor_boot_image_status\t%s\n' "$status"
  printf 'vendor_boot_image_header_version\t%s\n' "$version"
  printf 'vendor_boot_image_page_size\t%s\n' "$page_size"
)

idker_probe_vbmeta_image() (
  image_path="$1"
  magic="$(idker_image_read_hex "$image_path" 4)"

  if [ "$magic" = "41564230" ]; then
    printf 'vbmeta_image_status\trecognized_magic_only\n'
    printf 'vbmeta_image_magic\tAVB0\n'
  else
    printf 'vbmeta_image_status\tunknown_magic\n'
    printf 'vbmeta_image_magic\tunknown\n'
  fi
)
