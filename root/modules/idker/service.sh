#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
MODDIR=${0%/*}

# This module does not mount or replace Android system files.
# Register only the provider identity for read-only diagnostics.
PROVIDER=unknown
if [ -n "${KSU:-}" ]; then
  PROVIDER=KernelSU
elif [ -n "${MAGISK_VER:-}" ]; then
  PROVIDER=Magisk
fi

mkdir -p /data/adb/idker
TMP=/data/adb/idker/provider.tmp
printf 'provider=%s\nmodule_dir=%s\n' "$PROVIDER" "$MODDIR" > "$TMP"
chmod 0644 "$TMP"
mv -f "$TMP" /data/adb/idker/provider
