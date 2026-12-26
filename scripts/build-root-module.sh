#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_SRC="$ROOT/root/modules/idker"
OUT_DIR="${ROOT_MODULE_OUT:-$ROOT/out/root-module}"
ARCHIVE="$OUT_DIR/idker-root-module.zip"

for file in module.prop skip_mount service.sh action.sh uninstall.sh bin/idker-rootctl; do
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
rm -f "$ARCHIVE"
(
  cd "$MODULE_SRC"
  zip -X -q -r "$ARCHIVE" module.prop skip_mount service.sh action.sh uninstall.sh bin
)

printf 'Root module: %s\n' "$ARCHIVE"
printf 'Compatible module format for Magisk/KernelSU; no boot image is modified.\n'
