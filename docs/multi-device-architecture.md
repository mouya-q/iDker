# Multi-device architecture

## Product definition

iDker is a multi-device Android-to-iOS boot and device-integration framework. The Android app is the management console; the privileged boot layer prepares or selects the iDker boot target; the Linux host starts the existing iDroid `ikernel`; `ikernel` runs Apple's user space.

**The guest is not XNU booted directly on the phone.** The native path is:

```text
Android Manager
    |
    | configure profile / install boot integration / select next target
    v
Boot Controller (root / Magisk / KernelSU integration)
    |
    | kexec OR device-specific bootloader hand-off
    v
iDker Linux kernel + device tree + initramfs
    |
    v
Minimal Linux host userspace
    |
    v
iDroid ikernel
    |
    v
iOS launchd -> SpringBoard
```

Returning to Android is the reverse boot hand-off. The exact hand-off mechanism is a device capability, not an assumption in the shared manager.

## Two runtime modes

### Android-hosted mode

This is the upstream iDroid model: Android remains the host, `ikernel` runs as a normal native process inside the Android app, and the app provides display, touch, audio and other host links. It does not require root or a reboot. It is useful for compatibility checks, firmware preparation and development, but it is not the standalone dual-boot experience.

### Standalone dual-boot mode

The phone restarts into an iDker Linux environment. Android Framework, Zygote and SystemUI are not running in this mode. The Linux host then starts `ikernel` and iOS user space.

The Android app configures this environment before reboot and can select the next boot target. It cannot remain available as an ordinary Android app while Android itself is not running. The iOS guest or the Linux rescue environment must provide the in-session UI and a return-to-Android command.

Both modes can share the same firmware store, device profile format, diagnostics and `ikernel` builds.

## Android-side components

| Component | Responsibility |
| --- | --- |
| iDker Manager | Device dashboard, firmware/data management, profile settings, install/update, reboot selector, logs and recovery guidance |
| DeviceProbe | Reads SoC, CPU features, RAM, kernel release/config, boot image layout, AVB state, GPU/display/input/audio nodes and storage |
| PrivilegedBridge | Narrow command API to the boot-time helper; validates requests and reports capabilities; does not expose an unrestricted root shell |
| BootController | Selects the next target through a backend supported by that device |
| ImageManager | Extracts, verifies, patches and repacks only the matching device's boot artifacts; retains stock images and hashes |
| ProfileManager | Loads a versioned device profile and validates source/kernel/DTB/partition compatibility |

The UI is deliberately separate from kernel code. The app must never assume that every device has the same boot partitions or can use the same patched image. The current Compose manager is read-only; see [android-manager.md](android-manager.md) and [privileged-bridge.md](privileged-bridge.md) for the implementation boundary and root-provider constraints.

## Boot-controller backends

The manager calls one stable interface, while the device profile chooses a backend only after probing proves it is available.

1. **Kexec backend.** Load a second Linux kernel, DTB and initramfs from the running Android kernel and hand off with kexec. This requires compatible ARM64 kexec support, memory placement, a complete device tree and working teardown of the Android kernel's devices. Vendor kernels may omit or constrain this support. It is an optional backend, not the universal fallback.
2. **Bootloader backend.** Select a separately prepared iDker boot image or supported slot, then reboot through the bootloader. This depends on the device's A/B layout, boot-control metadata, AVB chain and OEM bootloader behavior. A/B slots are not automatically a free second operating system slot.
3. **Android-hosted backend.** Launch upstream `ikernel` within Android without rebooting. This is the universal development fallback where native hand-off is not yet supported.

A target is not marked as supported until both directions are proven: Android -> iDker and iDker -> Android. A failed boot must return to the known-good Android image without formatting user data.

## Kernel integration model

Every device has two kernel identities in standalone mode:

- The **Android bootstrap kernel** is the kernel currently running under Android. It must be able to hand off to the iDker host using a verified kexec or bootloader backend.
- The **iDker host kernel** is the separate Linux kernel that starts after hand-off and hosts `ikernel`.

They may come from the same source family, but their config, modules, firmware, ramdisk and boot-chain requirements are not interchangeable. The profile stores them separately. See [android-bootstrap-kernel.md](android-bootstrap-kernel.md).

Do not maintain one universal patched kernel binary. Maintain a common capability contract plus a patch/config stack per kernel source family and device profile.

The common contract covers the capabilities that iDker actually needs, such as ARM64/LSE, seccomp filtering, required process and memory primitives, devtmpfs/initramfs support, and the chosen kexec or bootloader hand-off backend. The exact requirements are derived from the pinned `ikernel` and host implementation, not copied blindly from another phone.

Installation may use a boot-ramdisk integration (Magisk-style), a KernelSU-compatible boot module/service, or a device-specific kernel build. These are integration mechanisms, not proof that the underlying kernel or bootloader can start a second OS. Current Magisk documentation distinguishes `boot`, `init_boot`, `vendor_boot` and recovery-based layouts; current KernelSU guidance also distinguishes LKM and kernel-build paths. Always inspect the actual firmware and partition layout before choosing one.

The first version should minimize kernel code changes. Prefer:
- a boot-time initramfs/service for orchestration;
- a small optional kernel patch set for capabilities that cannot be supplied by userspace;
- loadable modules only when the target kernel exports a compatible interface;
- a device profile for DTB, modules, firmware, display, input, audio and partition metadata.

## Device profiles

A profile describes a device, not just a SoC. Two phones using the same Snapdragon platform can still have different panels, touch controllers, PMICs, vendor modules, boot image layouts and AVB policies.

Each profile must record:
- manufacturer, marketing model, codename, SoC/platform and supported board IDs;
- iDker host-kernel source URL, exact commit, base defconfig, config fragment and ordered patch series;
- kernel release, compiler/toolchain and build reproducibility metadata;
- boot header version, `boot`/`init_boot`/`vendor_boot`/`dtbo`/`vbmeta`/slot layout and AVB state;
- DTB/DTBO and vendor module/firmware dependencies;
- display backend and panel geometry, GPU userspace/driver pair, input event mapping, audio route and power/sensor integrations;
- Android bootstrap-kernel source/config/build identity, KEXEC and bootloader capability observations;\n- verified Android -> iDker and iDker -> Android boot methods;
- validation status and known issues.

The shared schema and APIs are device-neutral. The UMI profile is the first reference implementation, not the product's only target.

## Hardware adapter layers

| Interface | Preferred abstraction | Initial implementation |
| --- | --- | --- |
| Display | DRM/KMS -> fbdev fallback -> Android panel link | UMI fbdev prototype |
| Touch/input | Linux evdev with per-device axis/rotation mapping | UMI evdev prototype |
| GPU | Vulkan loader + vendor driver + iDroid GPU host | KGSL/DRM discovery only; no standalone acceleration claim |
| Audio | ALSA/PulseAudio-compatible host endpoint | UMI device discovery only |
| Power/thermal | battery, thermal zones, suspend/resume and reboot hooks | not implemented |
| Sensors | IIO/input/sensor-hub adapters | not implemented |
| Storage | independent Linux root/data volume with explicit encryption support | disposable test volume first |

The Android-hosted mode may use Android's existing HAL/API surface. The standalone mode must not silently depend on Android services.

## Device expansion strategy

1. **UMI reference device (SM8250).** Complete the kernel build, initramfs console, boot metadata probe, and a reversible temporary boot test. Confirm display/input separately.
2. **Second device on the same SoC family.** This separates shared SM8250 support from Xiaomi Mi 10-specific panel, touch, PMIC and bootloader assumptions.
3. **Another Qualcomm generation.** Validate that the profile schema and kernel adapter boundary are actually reusable.
4. **Other SoC vendors.** Add MediaTek and Exynos only with separate platform backends; do not pretend Qualcomm KGSL/SDE patches apply to them.

## Safety and release gates

- Require an unlocked/compatible bootloader for image installation, unless an explicitly supported non-flashing backend exists.
- Patch only images extracted from the exact device and firmware build being installed.
- Keep verified stock boot artifacts and hashes; offer an explicit restore path.
- Never write `userdata`, re-partition storage or disable AVB automatically.
- Never report a device as supported from a successful kernel compile alone.
- Require successful reverse-boot testing before enabling the in-app reboot-to-iDker action by default.
