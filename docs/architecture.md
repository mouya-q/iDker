# Architecture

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
- `fwprep`: prepares the user-provided Apple firmware into the guest root.
- `gpu-host`: currently uses Android graphics buffer/window APIs on the phone path.
- Guest daemons and the firmware root: supplied/prepared by upstream iDroid; they are not copied into iDker.

iDker pins upstream iDroid and first builds `ikernel` for AArch64 Linux. This isolates kernel-interface/runtime work from the Android application and APK packaging.

## UMI-specific adaptation

| Area | Existing UMI baseline | Work |
| --- | --- | --- |
| CPU / syscall trapping | ARM64, seccomp enabled in vendor defconfig | Confirm LSE and enable seccomp filter |
| Process primitives | Linux 4.19.81 | Test fork, signals, shared memory, futexes and file-descriptor behavior |
| Storage | UFS, ext4/f2fs and file-based encryption | Implement a pre-Android data-unlock path or use a separate unencrypted test volume |
| GPU | Qualcomm KGSL enabled; DRM MSM disabled in vendor defconfig | Probe KGSL userspace ABI; separate render backend from Android buffer presentation |
| Display | No confirmed DRM/KMS path in the published config | Determine whether a usable fbdev/MDSS node exists; implement fbdev first only if validated |
| Touch | input evdev enabled | Map touchscreen events to the iDroid panel/input protocol |
| Audio | ALSA SoC stack enabled | Add an ALSA host backend and validate the active codec/route |
| Sensors / power | Android vendor services normally mediate these | Expose only interfaces proven to work without Android services |

## Graphics boundary

The current iDroid GPU path renders Metal through Vulkan, but its phone display hand-off is Android-specific (`AHardwareBuffer` and the app's layer). A native Linux port needs two independent interfaces:

1. a Vulkan/KGSL renderer that can run without Android framework libraries;
2. a Linux presentation backend (DRM/KMS, fbdev, or a remote panel) that accepts the rendered frames.

KGSL availability does not imply that a scanout-capable KMS device exists. Do not enable `CONFIG_DRM_MSM` blindly: the published UMI vendor defconfig explicitly disables it, and display bring-up must follow the actual panel/MDSS driver stack.

## Storage boundary

The iDroid guest root is tens of gigabytes. The UMI kernel has filesystem-encryption support, but Android file-based encryption depends on key provisioning and trusted execution components beyond the filesystem driver. A standalone initramfs must not assume it can mount the user's existing encrypted `/data` volume.

For initial bring-up, use a disposable external test volume or a controlled test root. Do not repartition or format the user's device.
