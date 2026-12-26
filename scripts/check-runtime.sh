#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
set -u

pass() { printf '[ OK ] %s\n' "$1"; }
warn() { printf '[WARN] %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1"; }

ARCH="$(uname -m 2>/dev/null || echo unknown)"
KERNEL="$(uname -r 2>/dev/null || echo unknown)"
FEATURES="$(awk '/^Features[[:space:]]*:/ { sub(/^[^:]*:[[:space:]]*/, ""); print; exit }' /proc/cpuinfo 2>/dev/null)"
MEM_KB="$(awk '/^MemTotal:/ { print $2; exit }' /proc/meminfo 2>/dev/null)"
ERRORS=0

printf 'iDker runtime probe\n'
printf 'Architecture: %s\nKernel: %s\n' "$ARCH" "$KERNEL"

case "$ARCH" in
  aarch64|arm64) pass "64-bit ARM userspace" ;;
  *) fail "Expected AArch64; found $ARCH"; ERRORS=$((ERRORS + 1)) ;;
esac

case " $FEATURES " in
  *" atomics "*) pass "CPU advertises ARM LSE atomics" ;;
  *) fail "CPU feature 'atomics' (LSE) was not found"; ERRORS=$((ERRORS + 1)) ;;
esac

case " $FEATURES " in
  *" paca "*|*" pacg "*)
    warn "CPU advertises pointer authentication. Kernel 4.19 needs PAC key-control backports; otherwise iDroid requires Linux 5.13+."
    ;;
  *) pass "No PAC feature flag reported by /proc/cpuinfo" ;;
esac

KMAJOR="$(echo "$KERNEL" | cut -d. -f1)"
KMINOR="$(echo "$KERNEL" | cut -d. -f2)"
case "$KMAJOR:$KMINOR" in
  *[!0-9:]*|:*) warn "Could not parse kernel version: $KERNEL" ;;
  *)
    if [ "$KMAJOR" -gt 4 ] || { [ "$KMAJOR" -eq 4 ] && [ "$KMINOR" -ge 19 ]; }; then
      pass "Kernel version meets the 4.19 baseline"
    else
      fail "Kernel 4.19 or newer is required"
      ERRORS=$((ERRORS + 1))
    fi
    ;;
esac

if [ -n "$MEM_KB" ]; then
  MEM_GB=$((MEM_KB / 1048576))
  printf 'Memory: %s MiB\n' "$((MEM_KB / 1024))"
  if [ "$MEM_GB" -ge 6 ]; then
    pass "Memory meets iDroid's 6 GB minimum"
  else
    warn "Less than 6 GB RAM; iDroid may not be usable"
  fi
else
  warn "Could not read MemTotal"
fi

if command -v df >/dev/null 2>&1; then
  DATA_PATH=/data
  if command -v readlink >/dev/null 2>&1; then
    DATA_PATH="$(readlink -f /data 2>/dev/null || printf '/data')"
  fi
  printf 'Data path resolves to: %s\\n' "$DATA_PATH"
  df -h "$DATA_PATH" 2>/dev/null || warn "No /data mount visible"
  AVAILABLE_KB="$(df -Pk "$DATA_PATH" 2>/dev/null | awk 'NR == 2 {print $4}')"
  case "$AVAILABLE_KB" in
    ''|*[!0-9]*) warn "Could not determine free space for the iDroid root" ;;
    *)
      if [ "$AVAILABLE_KB" -ge 52428800 ]; then
        pass "At least 50 GiB is available for iOS firmware and guest data"
      else
        warn "Less than 50 GiB free; upstream iDroid iOS preparation needs about 50 GiB"
      fi
      ;;
  esac
fi

for node in /dev/kgsl-3d0 /dev/dri/card0 /dev/fb0 /dev/graphics/fb0 /dev/input/event0 /dev/snd; do
  if [ -e "$node" ]; then
    printf '[NODE] %s\n' "$node"
  fi
done

if [ -r /proc/config.gz ] && command -v zcat >/dev/null 2>&1; then
  CONFIG="$(zcat /proc/config.gz 2>/dev/null)"
  case "$CONFIG" in
    *"CONFIG_SECCOMP_FILTER=y"*) pass "Kernel config enables SECCOMP_FILTER" ;;
    *) warn "CONFIG_SECCOMP_FILTER not confirmed" ;;
  esac
  case "$CONFIG" in
    *"CONFIG_DEVTMPFS=y"*) pass "Kernel config enables DEVTMPFS" ;;
    *) warn "CONFIG_DEVTMPFS not confirmed" ;;
  esac
else
  if grep -qw devtmpfs /proc/filesystems 2>/dev/null; then
    pass "Running kernel registers devtmpfs (the build-time CONFIG_DEVTMPFS value remains unverified)"
    if command -v mount >/dev/null 2>&1 && mount 2>/dev/null | grep -qE ' on /dev type devtmpfs([[:space:]]|$)'; then
      pass "devtmpfs is mounted at /dev"
    else
      warn "devtmpfs is registered but was not confirmed as mounted at /dev"
    fi
  else
    warn "Kernel config is not exposed and devtmpfs is not listed in /proc/filesystems"
  fi
fi

if [ "$ERRORS" -gt 0 ]; then
  printf '\nProbe found %s blocking condition(s).\n' "$ERRORS"
  exit 1
fi

printf '\nProbe completed. This is not a bootability or GPU compatibility certification.\n'
