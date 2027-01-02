#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
set -eu

: "${MODPATH:?Module installer did not provide MODPATH}"

chmod 0755 \
  "$MODPATH/service.sh" \
  "$MODPATH/action.sh" \
  "$MODPATH/uninstall.sh" \
  "$MODPATH/bin/idker-rootctl"

chmod 0644 \
  "$MODPATH/module.prop" \
  "$MODPATH/skip_mount" \
  "$MODPATH/customize.sh" \
  "$MODPATH/bin/image-header.sh"
