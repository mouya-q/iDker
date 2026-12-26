# Bring-up plan

The product is multi-device. UMI is the first reference profile used to validate common interfaces; this plan must not turn UMI-specific assumptions into shared core behavior. See [multi-device-architecture.md](multi-device-architecture.md).

## Stage 0 — Source and toolchain validation

- Fetch the pinned Xiaomi UMI kernel and iDroid revisions.
- Build the vendor `umi_user_defconfig` plus `device/umi/idker.fragment`.
- Build upstream `ikernel` for AArch64 Linux (not Android/Bionic).
- Run the target probe and save its output.

Exit criteria: the kernel build completes; the generated `ikernel` is an AArch64 Linux executable; the target reports LSE and an acceptable kernel/PAC combination.

## Stage 1 — Linux initramfs console

- Build a minimal initramfs containing a known BusyBox and the iDker `/init`.
- Boot only through a temporary, non-flashing boot path after the full boot image contract has been verified.
- Confirm serial/USB diagnostics, procfs, sysfs, devtmpfs and input enumeration.
- Keep the Android boot and recovery images unchanged.

The current `initramfs/init` deliberately stops at a rescue shell unless an explicit `idker.root=` device is passed and that root contains `/sbin/idker-init`. It does not start Android or launch iDroid yet.

## Stage 2 — Native Linux root and iDroid services

- Establish a complete AArch64 Linux root filesystem and a durable iDroid data location.
- Cross-build upstream `fwprep` for Linux/AArch64 with `scripts/build-fwprep.sh`.
- Stage native Linux `ikernel`, `fwprep`, the fbdev/evdev client, `/sbin/idker-init` and the target installer with `scripts/stage-ikernel.sh`.
- Boot the standalone Linux rootfs on the UMI first. Then run `/usr/local/sbin/idker-install-ios-root /path/to/iPhone14,7.ipsw` on the phone itself; the AArch64 `ikernel` is needed by upstream APFS preparation.
- Before each guest boot, PID 1 runs upstream `fwprep data`, then starts `ikernel --panel-port 27042 --panel 1080x2340@386 /sbin/launchd`; the panel helper writes RGBA frames to fbdev and forwards evdev touch.
- Validate launchd, frame output and touch input before adding audio and GPU integration.

The current initramfs is still a rescue-console prototype and the output rootfs is only a staging tree; a complete minimal Linux distribution/init process must be assembled before this path can boot. Storage decryption is a separate gate: an ordinary Android FBE userdata partition is not made readable by enabling `CONFIG_FS_ENCRYPTION` alone.

## Stage 3 — Phone I/O

Bring up in this order:

1. display scanout and touch input;
2. basic audio output;
3. power, thermal and battery reporting;
4. sensors, camera and radios where their firmware/services can run without Android.

The initial display adapter uses fbdev only. The UMI `CONFIG_ARCH_KONA` build overlay supplies the Qualcomm SDE/DSI driver options, and the iDker fragment enables DRM fbdev emulation. Verify that the standalone kernel actually exposes an initialized fbdev node. For hardware composition, decouple iDroid's Metal/Vulkan renderer from its Android `AHardwareBuffer` presentation layer.

## Stage 4 — Boot integration

Only after Stage 1–3 work:

- inspect the current phone's boot image header, ramdisk layout, DTB/DTBO chain, vendor modules, firmware dependencies and AVB state;
- generate a test image that preserves the original partition layout;
- verify a documented recovery route and a known-good boot image;
- use a temporary boot method where the device/bootloader supports it.

No current iDker script flashes or modifies device partitions. Do not add automatic flashing to CI.
