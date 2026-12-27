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

The pinned vendor defconfig enables `CONFIG_ARCH_KONA=y`, `CONFIG_DRM=y`, `CONFIG_SECCOMP=y`, `CONFIG_INPUT_EVDEV=y`, `CONFIG_UNIX=y`, `CONFIG_TMPFS=y`, `CONFIG_FS_ENCRYPTION=y`, `CONFIG_SND=y` and `CONFIG_QCOM_KGSL=y`.

The plain defconfig text contains `# CONFIG_DRM_MSM is not set`, but this is not the entire Xiaomi build configuration. `techpack/display/Makefile` detects `CONFIG_ARCH_KONA` and imports `techpack/display/config/konadisp.conf` plus `konadispconf.h`, which enable the Kona DRM/SDE/DSI build options. The iDker fragment additionally enables `CONFIG_DRM_FBDEV_EMULATION=y`, `CONFIG_SECCOMP_FILTER` and initramfs/devtmpfs support. The Xiaomi Kona Makefile selects the vendor implementation in `techpack/display/msm`; it does not link the separate generic Qualcomm driver's fbdev object. Patch `0004` adds the matching fbdev helper beside the vendor driver's own `msm_drv.h` and links it into `msm_drm.o`. This is intended to expose the panel through the DRM fbdev compatibility layer without Android SurfaceFlinger/HWC.

The fbdev helper is a build-time integration only. It does not prove that standalone scanout will work. The framebuffer path remains a runtime dependency, not a proven result. Confirm that the standalone boot exposes `/dev/fb0` or `/dev/graphics/fb0`, inspect pixel format and dimensions, and test scanout before relying on `idker-fb-panel`. KGSL being enabled does not by itself provide a usable Metal/Vulkan host renderer.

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
