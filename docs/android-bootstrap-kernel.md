# Android bootstrap kernel and boot hand-off

iDker uses two distinct kernels in standalone dual-boot mode. The device profile keeps them separate because a Linux image that can host iDroid is not automatically loadable from the Android kernel currently running on the phone.

## 1. Android bootstrap kernel

This kernel is running while Android, the Manager app, Magisk/KernelSU and the privileged helper are active. It is responsible for handing execution to the iDker host kernel.

It must expose at least one verified boot backend:

- **Kexec:** the current Android kernel must have kexec support compiled in, permit the load operation, and safely shut down the active Android device drivers before jumping. On ARM64 it also needs the correct second-kernel image, DTB and initramfs placement. A readable `kexec_load_disabled=0` sysctl is not sufficient by itself.
- **Bootloader hand-off:** the Android side stages a device-compatible iDker boot image and asks the bootloader to select it. This depends on the actual boot header, ramdisk partition, DTB/DTBO arrangement, A/B metadata, AVB chain and OEM bootloader behavior. Root access is not a generic substitute for those capabilities.

A module installed through Magisk or KernelSU can start an early-boot helper, store configuration, expose a bounded `su` command and coordinate a request to a verified backend. It cannot add `CONFIG_KEXEC` to the kernel that is already running. If the Android bootstrap kernel lacks kexec, the supported route is to build a replacement Android kernel from the exact matching source/configuration, package it against the exact firmware boot layout, install it with a recoverable method, and reboot into that kernel once. The Manager may only offer the kexec switch after that bootstrap kernel has been inspected and boot-tested.

Magisk's boot-image patching is an initramfs/root integration step; it does not compile missing kernel features. KernelSU LKM similarly runs inside the existing kernel and does not turn it into a second-kernel loader.

## 2. iDker host kernel

This is the separate Linux kernel launched by the bootstrap backend. It owns the hardware while Android Framework is stopped and hosts the minimal Linux userspace plus iDroid's native `ikernel`.

The UMI host build is pinned to Xiaomi's public `umi-q-oss` Linux 4.19.81 source. It uses a dedicated config fragment for initramfs, devtmpfs, seccomp and the device interfaces needed by the current Linux host. The UMI standalone host config disables Android SELinux policy integration; this affects only the independently built host kernel and does not change the Android bootstrap kernel's SELinux configuration. The host kernel may also need KEXEC if the chosen, tested return-to-Android path uses kexec in the reverse direction. That decision is kept separate from the bootstrap kernel's KEXEC requirement.

## 3. Why Root and KEXEC are separate

The following are different observations:

| Observation | What it proves | What it does not prove |
| --- | --- | --- |
| Magisk/KernelSU `su` grant | The app can run an approved privileged helper | The running kernel can load another kernel |
| `CONFIG_KEXEC=y` in the exact Android kernel config | Kexec code was compiled into that image | Runtime permission, image compatibility or hardware teardown |
| `kexec_load_disabled=0` | The sysctl does not currently prohibit the classic kexec load path | That `CONFIG_KEXEC` is enabled or the operation succeeds |
| A valid kernel, DTB and initramfs file | Candidate second-kernel inputs exist | That addresses, reserved memory, CPU shutdown and device drivers are safe |
| Successful Android → iDker test | Forward hand-off works on that exact firmware/device | The reverse path to Android works |
| Successful reverse test | The known Android image can be restored from iDker | Other firmware versions or device variants are supported |

The Manager reports KEXEC as a *candidate* only when the inspected config says `CONFIG_KEXEC=y` and the runtime disable flag is zero. The app never equates that with a verified boot backend.

## 4. Read-only boot image header inspection

The Root helper resolves only known partition names for the active `ro.boot.slot_suffix`. On an A/B device it does not silently fall back to an unsuffixed partition or inspect the other slot. It opens a resolved block node read-only and reads only the small fields needed for format identification:

- `boot` and `init_boot`: the 8-byte `ANDROID!` magic, header version at byte offset 40, and page size at offset 36 for header versions 0–2. Versions 3–4 use the fixed 4096-byte page size.
- `vendor_boot`: the 8-byte `VNDRBOOT` magic, header version at offset 8 and page size at offset 12.
- `vbmeta`: only the 4-byte `AVB0` magic.

No full partition dump is created, and no block device is written. These checks classify image headers only. They do not validate kernel/ramdisk payloads, DTB/DTBO, AVB signatures, descriptors, chained vbmeta, rollback indexes, bootloader acceptance or flashability. In particular, recognizing `AVB0` is not an AVB verification result.

## 5. UMI reference status

The pinned Xiaomi UMI `vendor/umi_user_defconfig` contains `CONFIG_SECCOMP=y` but does not enable `CONFIG_KEXEC`. This is the Android-era vendor baseline, not proof about the kernel currently installed on the phone. The current phone's runtime kernel release is stored only as an observation.

The iDker host kernel build does not change this Android bootstrap limitation. Before exposing a reboot-to-iDker action on UMI, the project must:

1. Identify the exact currently installed firmware build and its boot image layout.
2. Obtain the matching Android kernel source, vendor modules, DTB/DTBO and config.
3. Build and inspect a bootstrap kernel variant with the required hand-off feature, preserving Android hardware operation.
4. Repack only the correct image for that firmware and retain verified stock image backups.
5. Boot-test the patched Android environment and confirm a known-good recovery path.
6. Load the iDker kernel with a temporary, non-destructive test, first verifying display/input and shutdown behavior.
7. Prove iDker → Android return, including a boot-loop timeout and rescue route.

A kernel that merely compiles, a Root module that installs, or a Manager APK that builds does not pass these boot gates.

## 6. Profile and release rules

Every device profile has:
- `kernel`: the iDker host kernel source, defconfig, patches and toolchain;
- `android_bootstrap`: the current Android kernel source/config/build identity and its KEXEC/bootloader hand-off observations;
- `boot`: the boot image layout, selected backend, AVB state and forward/reverse test results.

Do not reuse the host kernel's defconfig as the Android bootstrap config merely because both kernels come from the same SoC family. Firmware versions and Android release branches can alter the boot image, vendor module ABI, device tree and power/display behavior.

The Manager's boot controls remain disabled until the selected profile has a boot-tested forward path and a verified reverse path.
