# iDker

Multi-device Android-to-iOS boot and device-integration framework. iDker combines an Android management app, a privileged boot integration layer, per-device kernel/boot profiles and a Linux host that starts [iDroid](https://github.com/tiann/iDroid).

The intended experience is to configure iDker in Android, select iOS, reboot into a standalone Linux host, and let iDroid's existing `ikernel` start iOS user space. Returning to Android is a reverse boot hand-off. iDker does not implement XNU or boot Apple's kernel directly.

The architecture defines two runtime paths: an Android-hosted compatibility mode based on upstream iDroid, and a standalone dual-boot mode using a separate Linux host. The standalone host bring-up is the current development focus. The Android Manager does not yet launch the Android-hosted iDroid runtime. The Xiaomi Mi 10 is the first reference device, not the product's only target.

## Device baseline

| Item | Baseline |
| --- | --- |
| Device | Xiaomi Mi 10, codename `umi` |
| SoC | Qualcomm Snapdragon 865 / SM8250 |
| Kernel source | [MiCode/Xiaomi_Kernel_OpenSource](https://github.com/MiCode/Xiaomi_Kernel_OpenSource/tree/umi-q-oss) |
| Kernel ref | `umi-q-oss` |
| Kernel version | Linux 4.19.81 |
| Defconfig | `vendor/umi_user_defconfig` |
| iDroid source | [tiann/iDroid](https://github.com/tiann/iDroid), pinned to `1a7bdada` |

Source revisions are pinned in `device/umi/sources.env`. The kernel tree is fetched at build time; it is not copied into this repository.

## Status

This repository is at bring-up stage. The multi-device architecture is documented, and the UMI reference profile is being used to validate the standalone path. The native Linux `ikernel`, `fwprep` and fbdev/evdev panel client have passed AArch64 cross-build CI in earlier runs. Current CI also builds the Android Manager, validates and packages the Root module, and attempts the UMI kernel build. The latest branch head has not yet completed its full CI matrix. The Android Manager now has an initial Kotlin/Compose dashboard, runtime device probe, local profile matching and an explicit user-triggered read-only Root probe. A typed privileged bridge and Magisk/KernelSU read-only module adapter are present. Full provider lifecycle management, image preparation and the actual boot controller are not implemented yet. The full UMI kernel build is still being validated against the vendor tree, including a vendor-specific fbdev helper linkage patch; no physical device has booted iDker yet.

The remaining device gates are standalone storage, panel scanout, touch mapping, audio, GPU acceleration, power management and firmware loading. Android FBE is not automatically unlocked by the Linux filesystem driver, so the first test must use a separate disposable Linux root/data volume rather than modifying the existing Android userdata partition.

## Android Manager

The current read-only Android Manager is built with JDK 17, Gradle 8.10.2 and Android SDK Platform 35:

```sh
gradle --no-daemon -p manager assembleDebug
```

The debug APK is produced under `manager/app/build/outputs/apk/debug/`. It reads app-visible device information and matches bundled profiles. Root access is requested only when the user taps **读取 Root 启动信息** after installing the optional Root Integration module. That action is read-only; the app does not patch images, write partitions or reboot.

## Android Root Integration module

The shared Magisk/KernelSU module contains a read-only Android boot-environment probe. It does not patch the running kernel, rewrite boot images or change partitions.

Build the module archive on Ubuntu/Debian:

```sh
bash scripts/build-root-module.sh
```

Install `out/root-module/idker-root-module.zip` through the installed Magisk or KernelSU manager. Install the Android Manager APK separately. In the Manager's Maintenance tab, choose **读取 Root 启动信息** and explicitly grant the requested `su` permission. The helper only reads device properties, boot/AVB state, kexec flags, kernel config where exposed, and well-known by-name partition symlinks.

The module writes a small provider marker under `/data/adb/idker`; its probe command is read-only. It does not write to `boot`, `init_boot`, `vendor_boot`, `vbmeta`, `dtbo`, `super` or `userdata`. Boot image modification and reboot-to-iDker controls are not implemented.

## Quick start

On Ubuntu/Debian, install the build tools and an AArch64 cross toolchain. The firmware-preparation tool uses CGO and must link against the AArch64 zlib library:

```sh
sudo dpkg --add-architecture arm64
sudo apt update
sudo apt install git make bc bison flex libssl-dev libelf-dev \
  libncurses-dev device-tree-compiler cpio gzip python3 rsync \
  cmake ninja-build gcc-aarch64-linux-gnu g++-aarch64-linux-gnu \
  build-essential patch zlib1g-dev:arm64
# Install Go 1.26.0 or newer for the upstream fwprep tool.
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

Build the native Linux host components. `fwprep` is cross-compiled for the phone's AArch64 Linux userspace:

```sh
./scripts/build-ikernel.sh
./scripts/build-fb-panel.sh
CC=aarch64-linux-gnu-gcc ./scripts/build-fwprep.sh
```

Stage the host binaries and target-side IPSW installer into the Linux rootfs staging tree:

```sh
ROOTFS_DIR="$PWD/out/linux-root" ./scripts/stage-ikernel.sh
BUSYBOX=/path/to/busybox-arm64-static ./scripts/build-initramfs.sh
```

The Android Manager and Root module builds are included in CI; successful runs publish the APK and module ZIP as downloadable workflow artifacts. The UMI kernel job publishes an `Image.gz-dtb` build artifact when successful. None of these artifacts is a flashable boot image.

The initramfs packager requires a **statically linked AArch64 BusyBox**. Its configuration must include `sh`, `cat`, `mkdir`, `sleep`, `mount`, `umount`, `uname` and `switch_root`; verify these with `busybox --list` on an AArch64 target, not on the x86 build host.

The output is not yet a complete bootable Linux distribution. After a minimal AArch64 Linux rootfs is assembled and the phone has booted into it, place a matching iPhone14,7 IPSW on the phone and run:

```sh
sudo /usr/local/sbin/idker-install-ios-root /path/to/iPhone14,7.ipsw
```

This target-side helper runs upstream `fwprep install` using the AArch64 `ikernel` and `fwprep` binaries already staged in `/usr/local/bin`. It extracts the System/OS cryptex, patches the shared cache, creates the IOKit registry and initial Data volume under `/var/lib/idroid/root`. The IPSW is not included. At least 40 GiB free is required; 50 GiB is the safer target. The helper refuses to overwrite an existing guest root.

The native PID 1 launcher runs upstream `fwprep data` before every iDroid boot, then starts `ikernel` and the Linux panel client. The current initramfs is a rescue console and root-switch prototype; `out/linux-root` is still a staging tree, not yet a complete bootable Linux distribution.

The first display backend consumes iDroid's existing localhost panel stream and writes RGBA frames into a Linux fbdev node. Edit `/etc/idker.conf` in the staged Linux rootfs to set `IDKER_FBDEV=/dev/fb0` and the verified `IDKER_TOUCHDEV=/dev/input/eventX` when automatic/default paths are not suitable. It supports common 16-bit and 32-bit fbdev modes and up to 16 multitouch slots. The default iOS display geometry is `1080x2340@386`, configurable with `IDKER_PANEL_GEOMETRY`.

This is an initial fbdev backend, not a DRM/KMS or Vulkan GPU integration. It requires a framebuffer accessible in the standalone Linux environment. The GPU renderer still needs to be separated from Android's `AHardwareBuffer`/SurfaceFlinger layer. Build outputs are written under `out/`; downloaded source trees are kept under `work/`. No script flashes a device.

## Safety

- No script writes to boot, vendor_boot, init_boot, recovery, super or userdata.
- Do not use `fastboot flash` with an artifact from this repository.
- Keep a verified stock/working boot image and recovery path before any device boot test.
- Device-specific partition layout, boot header version, DTB/DTBO handling and AVB state must be established from the actual phone before packaging an image.
- iOS firmware is not included. Use firmware obtained through iDroid's supported preparation flow and comply with Apple's license.

## Architecture and tasks

Read [docs/multi-device-architecture.md](docs/multi-device-architecture.md) for the product architecture and device expansion strategy, [docs/android-manager.md](docs/android-manager.md) for the Android app, [docs/privileged-bridge.md](docs/privileged-bridge.md) for root-provider/boot-backend separation, [docs/android-bootstrap-kernel.md](docs/android-bootstrap-kernel.md) for the two-kernel boot chain, and [docs/hostlink.md](docs/hostlink.md) for the display/touch protocol. UMI standalone bring-up details are in [docs/architecture.md](docs/architecture.md), [docs/bringup.md](docs/bringup.md) and [device/umi/README.md](device/umi/README.md).

## Licensing

iDker's original integration code is GPL-3.0-only. The Linux kernel source remains under its own GPL-2.0 license. iDroid and its components retain their upstream licenses; source code is fetched at pinned revisions rather than copied into this repository.
