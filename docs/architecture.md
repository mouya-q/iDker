# Standalone Linux host architecture

This document describes the native Linux dual-boot path only. iDker's overall Android manager, boot-controller and multi-device design is in [multi-device-architecture.md](multi-device-architecture.md).

Upstream iDroid also has an Android-hosted mode: `ikernel` runs as an Android app process and the Android app owns the display/audio/sensor links. That mode does not reboot into another OS. The standalone path described below boots a Linux host first, then starts `ikernel` and iOS.

## Target boot path

```text
Xiaomi bootloader
    |
UMI Linux 4.19 kernel
    |
iDker initramfs (PID 1)
    |
minimal Linux root
    |
iDroid native Linux host
    |
ikernel
    |
iOS launchd and system services
    |
SpringBoard
```

Android Framework, Zygote, SystemUI and the Android launcher are not part of the target boot path. The Linux kernel remains the hardware and process substrate; `ikernel` implements the XNU-facing interfaces expected by the iOS userspace.

## Existing upstream pieces

iDroid already separates several components:

- `ikernel`: a static AArch64 Linux executable. Its CMake target can be built with a Linux toolchain; it is not inherently an Android APK component.
- `fwprep`: prepares the user-provided Apple firmware into the guest root. iDker cross-builds the upstream tool for Linux/AArch64. The IPSW install runs on the UMI itself, where the ARM64 `ikernel` can launch Apple's APFS formatter; it prepares the System/cryptex/cache/registry/Data root. PID 1 runs `fwprep data` before every guest boot.
- `gpu-host`: currently uses Android graphics buffer/window APIs on the phone path.
- Guest daemons and the firmware root: supplied/prepared by upstream iDroid; they are not copied into iDker.

iDker pins upstream iDroid and builds `ikernel`, `fwprep` and the framebuffer adapter for AArch64 Linux. The user's `mouya-q/iDroid` repository is a fork with no fork-only commits at the selected baseline and was 192 commits behind upstream on 2026-12-26; using upstream avoids pinning obsolete HostLink and firmware-preparation interfaces. This isolates kernel-interface/runtime work from the Android application and APK packaging.

## UMI-specific adaptation

| Area | Existing UMI baseline | Work |
| --- | --- | --- |
| CPU / syscall trapping | ARM64, seccomp enabled in vendor defconfig | Confirm LSE and enable seccomp filter |
| Process primitives | Linux 4.19.81 | Test fork, signals, shared memory, futexes and file-descriptor behavior |
| Storage | UFS, ext4/f2fs and file-based encryption | Implement a pre-Android data-unlock path or use a separate unencrypted test volume |
| GPU | Qualcomm KGSL enabled; Kona-specific techpack enables SDE/DSI build options | Probe KGSL userspace ABI; separate render backend from Android buffer presentation |
| Display | `CONFIG_ARCH_KONA=y` activates `konadisp.conf`; iDker enables DRM fbdev emulation | Validate the standalone `/dev/fb0` node and panel scanout before relying on fbdev |
| Touch | input evdev enabled | `host/fb-panel.c` maps up to 16 evdev MT slots (or single-touch ABS axes) to iDroid `IDTC` records |
| Audio | ALSA SoC stack enabled | Add an ALSA host backend and validate the active codec/route |
| Sensors / power | Android vendor services normally mediate these | Expose only interfaces proven to work without Android services |

## Graphics boundary

The current iDroid GPU path renders Metal through Vulkan, but its phone display hand-off is Android-specific (`AHardwareBuffer` and the app's layer). A native Linux port needs two independent interfaces:

1. a Vulkan/KGSL renderer that can run without Android framework libraries;
2. a Linux presentation backend (DRM/KMS, fbdev, or a remote panel) that accepts the rendered frames.

The UMI defconfig's literal `# CONFIG_DRM_MSM is not set` line is overridden by the Xiaomi Kona-specific build overlay: `techpack/display/Makefile` includes `konadisp.conf` and `konadispconf.h` when `CONFIG_ARCH_KONA=y`. iDker enables `CONFIG_DRM_FBDEV_EMULATION` so the display driver's fbdev compatibility path can be built. This does not prove that a standalone boot will initialize the panel; validate the DRM connector, `/dev/fb0`, mode, format and scanout at runtime.

## First display/input adapter

`host/fb-panel.c` connects to iDroid's existing localhost panel link (TCP port 27042 by default). It consumes `IDFB` RGBA frames and scales them into a mapped fbdev node, then forwards Linux evdev touch contacts as `IDTC` records. This avoids changing iDroid's guest-side display protocol.

The first implementation supports 16/32-bit framebuffer pixel formats and up to 16 Linux multitouch slots. It has not yet been run on the UMI display controller; fbdev access, orientation, pixel bitfields, timing and permissions must be verified on hardware. It does not provide hardware composition or Vulkan acceleration.

## Firmware preparation and storage

The guest root is prepared from a user-supplied IPSW by upstream `fwprep install`, invoked on the phone by `/usr/local/sbin/idker-install-ios-root`. The tool prepares the System volume, OS cryptex, shared cache and IOKit registry, then creates the initial Data volume and the markers that iDroid expects. iDker does not bundle Apple firmware. This runs on AArch64 Linux because the preparation step invokes the AArch64 `ikernel` to run Apple's APFS formatter; it is not a host-side x86 install command.

Before every guest boot, `rootfs/sbin/idker-init` runs `fwprep data -root ... -ikernel ...` so launchd's Data-volume directories and jobs are refreshed using the same upstream preparation logic as iDroid.

## Storage boundary

The iDroid guest root is tens of gigabytes. The UMI kernel has filesystem-encryption support, but Android file-based encryption depends on key provisioning and trusted execution components beyond the filesystem driver. A standalone initramfs must not assume it can mount the user's existing encrypted `/data` volume.

For initial bring-up, use a disposable external test volume or a controlled test root. Do not repartition or format the user's device.
