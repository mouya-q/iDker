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

This repository is at bring-up stage. The native Linux `ikernel` and fbdev/evdev panel client have passed AArch64 cross-build CI. The host-side `fwprep` and a local IPSW preparation flow are being integrated. The UMI kernel has not yet been built or boot-tested on the phone; a successful kernel build alone would not be a bootable phone image.

The remaining device gates are standalone storage, panel scanout, touch mapping, audio, GPU acceleration, power management and firmware loading. Android FBE is not automatically unlocked by the Linux filesystem driver, so the first test must use a separate disposable Linux root/data volume rather than modifying the existing Android userdata partition.

## Quick start

On Ubuntu/Debian, install the build tools and an AArch64 cross toolchain:

```sh
sudo apt install git make bc bison flex libssl-dev libelf-dev \
  device-tree-compiler cpio gzip python3 rsync cmake ninja-build \
  gcc-aarch64-linux-gnu g++-aarch64-linux-gnu build-essential zlib1g-dev
# Install Go 1.26.0 or newer for the upstream fwprep host tool.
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

Build the native Linux host components:

```sh
./scripts/build-ikernel.sh
./scripts/build-fb-panel.sh
./scripts/build-fwprep.sh
```

Prepare the guest root from a matching, user-supplied iPhone14,7 IPSW (the upstream iDroid profile currently defaults to this model):

```sh
./scripts/install-ios-root.sh "$HOME/Downloads/iPhone14,7.ipsw"
```

This runs upstream `fwprep install`, which extracts the System/OS cryptex, patches the shared cache, creates the IOKit registry and initial Data volume under `out/linux-root/var/lib/idroid/root`. The IPSW is not included. At least 40 GiB free is required by the helper; 50 GiB is the safer target.

Stage the host binaries into the Linux rootfs staging directory and build the current rescue initramfs:

```sh
ROOTFS_DIR="$PWD/out/linux-root" ./scripts/stage-ikernel.sh
BUSYBOX=/path/to/busybox ./scripts/build-initramfs.sh
```

The native PID 1 launcher runs upstream `fwprep data` before every iDroid boot, then starts `ikernel` and the Linux panel client. The current initramfs is a rescue console and root-switch prototype; `out/linux-root` is still a staging tree, not yet a complete bootable Linux distribution.

The first display backend consumes iDroid's existing localhost panel stream and writes RGBA frames into a Linux fbdev node. Set `IDKER_FBDEV=/dev/graphics/fb0` and `IDKER_TOUCHDEV=/dev/input/eventX` in the native Linux environment when automatic paths are not suitable. It supports common 16-bit and 32-bit fbdev modes and up to 16 multitouch slots. The default iOS display geometry is `1080x2340@386`, configurable with `IDKER_PANEL_GEOMETRY`.

This is an initial fbdev backend, not a DRM/KMS or Vulkan GPU integration. It requires a framebuffer accessible in the standalone Linux environment. The GPU renderer still needs to be separated from Android's `AHardwareBuffer`/SurfaceFlinger layer. Build outputs are written under `out/`; downloaded source trees are kept under `work/`. No script flashes a device.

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
