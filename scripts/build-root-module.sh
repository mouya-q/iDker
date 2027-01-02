#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_SRC="$ROOT/root/modules/idker"
OUT_DIR="${ROOT_MODULE_OUT:-$ROOT/out/root-module}"
ARCHIVE="$OUT_DIR/idker-root-module.zip"

for file in module.prop skip_mount customize.sh service.sh action.sh uninstall.sh bin/idker-rootctl bin/image-header.sh; do
  if [ ! -f "$MODULE_SRC/$file" ]; then
    printf 'Missing root module file: %s\n' "$MODULE_SRC/$file" >&2
    exit 1
  fi
done

command -v zip >/dev/null || {
  echo "zip is required to package the Magisk/KernelSU module." >&2
  exit 1
}

mkdir -p "$OUT_DIR"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$MODULE_SRC/." "$STAGE/"
chmod 0644 "$STAGE/module.prop" "$STAGE/skip_mount" "$STAGE/customize.sh" "$STAGE/bin/image-header.sh"
chmod 0755 "$STAGE/service.sh" "$STAGE/action.sh" "$STAGE/uninstall.sh" "$STAGE/bin/idker-rootctl"
rm -f "$ARCHIVE"
(
  cd "$STAGE"
  zip -X -q -r "$ARCHIVE" module.prop skip_mount customize.sh service.sh action.sh uninstall.sh bin
)

printf 'Root module: %s\n' "$ARCHIVE"
printf 'Compatible module format for Magisk/KernelSU; no boot image is modified.\n'
