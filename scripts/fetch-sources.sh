#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../device/umi/sources.env
. "$ROOT/device/umi/sources.env"

fetch_pinned() {
  local url="$1" commit="$2" dest="$3"
  mkdir -p "$(dirname "$dest")"

  if [ ! -d "$dest/.git" ]; then
    mkdir -p "$dest"
    git -C "$dest" init -q
    git -C "$dest" remote add origin "$url"
  else
    git -C "$dest" remote set-url origin "$url"
  fi

  git -C "$dest" fetch --depth=1 origin "$commit"
  git -C "$dest" checkout --detach -f FETCH_HEAD

  local actual
  actual="$(git -C "$dest" rev-parse HEAD)"
  if [ "$actual" != "$commit" ]; then
    printf 'Pinned checkout mismatch: expected %s, got %s\n' "$commit" "$actual" >&2
    return 1
  fi
  printf 'checked out %s at %s\n' "$dest" "$actual"
}

fetch_pinned "$KERNEL_REPO" "$KERNEL_COMMIT" "$ROOT/work/kernel-umi"
fetch_pinned "$IDROID_REPO" "$IDROID_COMMIT" "$ROOT/work/iDroid"
