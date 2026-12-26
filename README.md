# iDker

Native Linux boot environment for running [iDroid](https://github.com/tiann/iDroid) on the Xiaomi Mi 10 (UMI), using Xiaomi's published UMI kernel sources.

The target is a phone that boots a minimal Linux userspace and starts iDroid directly, without starting Android Framework, Zygote, SystemUI or an Android launcher. iDker does not implement XNU; it adapts the Linux host and device interfaces needed by iDroid's existing `ikernel`.

## Device baseline

| Item | Baseline |
| --- | --- |
| Device | Xiaomi Mi 10, codename `umi` |
| SoC | Qualcomm Snapdragon 865 / SM8250 |
| Kernel source | [MiCode/Xiaomi_Kernel_OpenSource](https://github.com/MiCode/Xiaomi_Kernel_OpenSource/tree/umi-q-oss) |
| Kernel ref | `umi-q-oss` |
| Kernel version | Linux 4.19.81 |
| Defconfig | `vendor/umi_user_defconfig` |
| iDroid source | [tiann/iDroid](https://github.com/tiann/iDroid) |

Source revisions are pinned in `device/umi/sources.env`. The kernel tree is fetched at build time; it is not copied into this repository.

## Status

This repository is at bring-up stage. The first milestone is reproducible source checkout, kernel configuration/build, and target capability inspection. A successful kernel build is **not** a bootable phone image.

The Android vendor stack currently supplies important services and hardware interfaces. Removing Android userspace requires separate work for storage decryption, display/presentation, input, audio, power management and firmware loading. These are tracked as explicit integration tasks rather than assumed to work.

## Quick start

On Ubuntu/Debian, install the build tools and an AArch64 cross toolchain:

```sh
sudo apt install git make bc bison flex libssl-dev libelf-dev \
  device-tree-compiler cpio gzip python3 rsync cmake ninja-build \
  gcc-aarch64-linux-gnu g++-aarch64-linux-gnu
```

Fetch the pinned sources:

```sh
./scripts/fetch-sources.sh
```

Inspect the connected phone (or run the script directly in an AArch64 Linux environment):

```sh
adb shell 'sh -s' < scripts/check-runtime.sh
```

Build the UMI kernel:

```sh
CROSS_COMPILE=aarch64-linux-gnu- ./scripts/build-kernel.sh
```

Build the native Linux `ikernel` host and the framebuffer/evdev adapter:

```sh
./scripts/build-ikernel.sh
./scripts/build-fb-panel.sh
ROOTFS_DIR="$PWD/out/linux-root" ./scripts/stage-ikernel.sh
BUSYBOX=/path/to/busybox ./scripts/build-initramfs.sh
```

The first display backend consumes iDroid's existing localhost panel stream and writes RGBA frames into a Linux fbdev node. Set `IDKER_FBDEV=/dev/graphics/fb0` and `IDKER_TOUCHDEV=/dev/input/eventX` in the native Linux environment when automatic paths are not suitable. The current renderer supports common 16-bit and 32-bit fbdev modes and up to 16 multitouch slots. The default iOS display geometry is `1080x2340@386`, configurable with `IDKER_PANEL_GEOMETRY`.

This is an initial fbdev backend, not a DRM/KMS or Vulkan GPU integration. It requires a framebuffer that is accessible in the standalone Linux environment. The GPU path still needs to be separated from Android's `AHardwareBuffer`/SurfaceFlinger layer. Build outputs are written under `out/`; downloaded source trees are kept under `work/`. No script flashes a device.

## Safety

- No script writes to boot, vendor_boot, init_boot, recovery, super or userdata.
- Do not use `fastboot flash` with an artifact from this repository.
- Keep a verified stock/working boot image and recovery path before any device boot test.
- Device-specific partition layout, boot header version, DTB/DTBO handling and AVB state must be established from the actual phone before packaging an image.
- iOS firmware is not included. Use firmware obtained through iDroid's supported preparation flow and comply with Apple's license.

## Architecture and tasks

See [docs/architecture.md](docs/architecture.md), [docs/bringup.md](docs/bringup.md) and [device/umi/README.md](device/umi/README.md).

## Licensing

iDker's original integration code is GPL-3.0-or-later. The Linux kernel source remains under its own GPL-2.0 license. iDroid and its components retain their upstream licenses; source code is fetched at pinned revisions rather than copied into this repository.
