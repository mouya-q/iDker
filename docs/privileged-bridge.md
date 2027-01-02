# Privileged bridge and root-provider model

## Keep three concepts separate

1. **Root provider** — grants a process privileged access inside the currently running Android kernel. Examples include Magisk's su environment and KernelSU's LKM mode.
2. **Boot integration** — places a small helper in a supported boot ramdisk or early-boot service environment so the manager can communicate with it after Android starts.
3. **Boot backend** — actually transfers execution from Android to the standalone iDker Linux kernel. Candidates are kexec or a bootloader-selected image/slot. This is a separate device capability.

A root provider does not by itself provide a second-kernel boot path. iDker distinguishes the Android bootstrap kernel from the separate iDker host kernel; their requirements are specified in [android-bootstrap-kernel.md](android-bootstrap-kernel.md). A module running inside Android cannot replace the kernel that is already executing. For standalone mode, the target Linux kernel must be loaded by a working kexec path or be selected by the device's bootloader.

## Current upstream integration constraints

- Magisk is installed by patching the image that contains the boot ramdisk. The correct image can be boot, init_boot, vendor_boot or recovery, depending on the device's boot method and partition layout. Android version alone is not a safe selector.
- Current KernelSU releases use LKM mode as the supported path; official ready-to-flash GKI image distribution was discontinued from KernelSU v3.0. LKM loads a module into the existing kernel and does not replace it with the iDker host kernel.
- A KernelSU-compatible module/service or Magisk module can supply Android-side configuration and an early-boot helper. It cannot be treated as proof that kexec or bootloader hand-off works.
- Android 13 launch devices commonly place the generic ramdisk in init_boot; devices upgraded from an earlier Android release can retain their original layout. vendor_boot may hold the vendor ramdisk and DTB. Always inspect the actual images and boot headers.

Official implementation references:
- Magisk boot-image model: https://topjohnwu.github.io/Magisk/boot.html
- Magisk install/image selection: https://topjohnwu.github.io/Magisk/install.html
- KernelSU installation and current LKM support: https://kernelsu.org/guide/installation.html
- AOSP generic boot partitions: https://source.android.com/docs/core/architecture/partitions/generic-boot
- AOSP vendor boot partitions: https://source.android.com/docs/core/architecture/partitions/vendor-boot-partitions

## iDker provider adapters

The core manager must not depend on the presence of Magisk or KernelSU. Provider adapters are optional:

| Provider | Adapter responsibility | What it does not guarantee |
| --- | --- | --- |
| Magisk | install/update/remove iDker early-boot module; start helper; expose su-mediated helper access | kexec, correct boot image selection, AVB acceptance or successful second-kernel boot |
| KernelSU | install/update/remove iDker module/service when the installed KernelSU release supports it; expose privileged helper access | that the current Android kernel contains kexec support, or that an alternate image is bootable |
| Direct root | perform read-only privileged probes or run the helper without installing a module | persistence across Android restarts or early-boot execution |
| No root | read app-visible device information and inspect bundled profiles | any operation that needs access to protected partitions or kernel interfaces |

Provider discovery is informational. Presence of a su binary is not proof that authorization will be granted. The app must not label the device rooted until an explicit, bounded permission check succeeds.

## Privileged bridge contract

The application communicates with a narrowly scoped helper. It must never expose an unrestricted root shell or accept arbitrary partition paths from UI text.

Protocol version 1 operations:

- get_capabilities
- get_device_fingerprint
- list_profiles
- inspect_boot_artifacts
- verify_stock_backup
- collect_diagnostics
- set_next_boot_target
- cancel_next_boot_target
- restore_stock_boot

Boot-changing operations are provider- and backend-specific, and remain unavailable until the profile has a verified return-to-Android path.

Each request includes a protocol version, request ID, operation enum and typed payload. Each response includes the same request ID, status code, capability state and a human-readable diagnostic. The helper validates the full device fingerprint against the selected profile before accepting any operation.

The helper should run with the minimum required privileges, communicate through a private Unix-domain socket or a fixed command interface, verify peer identity, and write an append-only audit log for image operations. Do not pass untrusted strings through sh -c.

## Boot-target state machine

~~~text
ANDROID
  |
  | set_next_boot_target(IDKER), only when backend is verified
  v
PENDING_IDKER
  |
  | verified kexec or bootloader hand-off
  v
IDKER_LINUX
  |
  | iDroid host starts and confirms boot
  v
IOS_USERSPACE
  |
  | explicit return request
  v
PENDING_ANDROID
  |
  | verified reverse hand-off
  v
ANDROID
~~~

Every transition must have a timeout/failure path. The manager must never assume that the next boot succeeded just because it wrote a flag. A boot counter and last-known-good target are needed to prevent an endless boot loop. Rescue Linux must always retain a way to return to the stock Android image.

## Current implementation

The first shared module is under `root/modules/idker/`. It uses the common Magisk/KernelSU module layout, writes a small provider marker from its late-start service, and exports a single `probe` command through `bin/idker-rootctl`. The Manager invokes this fixed command only after the user taps the Root probe button; it does not interpolate UI values into a shell command.

Build the ZIP with `bash scripts/build-root-module.sh`. The archive is suitable for manual installation through Magisk or KernelSU Manager. Its `customize.sh` reapplies executable permissions after the module installer has extracted files and set default permissions. The ZIP is intended for installation from the root manager app, not custom recovery. CI checks module shell syntax, shell lint and executable modes inside the ZIP.

The current helper is intentionally read-only. It reports Android build properties, boot slot, verified boot state, kexec disable flag, seccomp/devtmpfs observations and common by-name symlink targets. It does not claim that kexec is supported merely because a sysctl is readable, and it does not modify or flash any image. The typed bridge interface is present, but only the read-only probe is wired into the app.

## UMI status

The current UMI profile has no verified boot header, ramdisk location, partition map, AVB state, kexec capability, bootloader hand-off or reverse-boot path. The manager therefore has no privileged helper or boot operation enabled. The read-only Compose UI is only the first layer of this architecture.
