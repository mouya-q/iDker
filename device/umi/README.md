# Xiaomi Mi 10 (UMI)

## Kernel source

The initial baseline is Xiaomi's public `umi-q-oss` branch:

- Repository: https://github.com/MiCode/Xiaomi_Kernel_OpenSource
- Ref: `umi-q-oss`
- Pinned commit: `db67ca6001320efc1f945c270635434fc403a9d4`
- Kernel version in the source Makefile: `4.19.81`
- Build defconfig: `arch/arm64/configs/vendor/umi_user_defconfig`

The top-level `arch/arm64/configs/umi_user_defconfig` is only a small wrapper. Use the vendor defconfig above; do not substitute the generic `defconfig`.

## Initial observations

The pinned vendor defconfig already enables `CONFIG_SECCOMP`, `CONFIG_INPUT_EVDEV`, `CONFIG_UNIX`, `CONFIG_TMPFS`, `CONFIG_FS_ENCRYPTION`, `CONFIG_SND` and `CONFIG_QCOM_KGSL`. The iDker fragment explicitly enables `CONFIG_SECCOMP_FILTER` and initramfs/devtmpfs support needed by a standalone Linux userspace.

The same defconfig has `CONFIG_DRM=y`, but `CONFIG_DRM_MSM` is disabled. It enables Qualcomm KGSL, but this alone does not provide a DRM/KMS display pipeline. Do not assume that an Android SurfaceFlinger/Hardware Composer display path is available after Android userspace is removed. Probe the actual device nodes and sysfs interfaces before implementing the display backend.

## Device checks still required

Run `adb shell 'sh -s' < scripts/check-runtime.sh` and retain the report. In particular, verify:

- `atomics` (ARM64 LSE) is present in the CPU feature list.
- Whether the CPU exposes pointer-authentication features (`paca`/`pacg`).
- The running kernel release and whether PAC key-control backports exist.
- Available memory and free storage.
- KGSL, framebuffer/DRM, input, and sound device nodes.

iDroid's current requirements are arm64 with LSE, at least 6 GB RAM, and Linux 4.19 or later without pointer authentication. With pointer authentication, it requires Linux 5.13+ or the relevant PAC key-control backport. The CPU feature flags alone cannot prove that a kernel backport is present.

## Boot-chain constraints

This source branch is a published Android 10-era kernel tree. A successful compile does not prove that its Image/DTB can boot with the boot image header, vendor ramdisk, DTBO, modules, firmware, AVB and partition layout on the currently installed ROM. Those must be inspected from the actual device before any boot-image packaging.

The UMI vendor defconfig enables file-based encryption. A standalone initramfs cannot read an encrypted Android `/data` volume merely because the filesystem driver is enabled: the key hierarchy and KeyMint/Keymaster/TEE integration must also work. This is a first-class blocker for storing iDroid's prepared system volume on userdata.
