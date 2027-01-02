# Android Manager specification

This defines the Android-side control plane. The initial read-only implementation is under `manager/`: Kotlin/Compose UI, app-visible runtime probe and a local profile matcher. The privileged bridge and boot-control operations below remain specifications, not implemented features.

## Responsibilities

The manager runs only while Android is running. It configures the next boot and manages the iDker installation; it does not implement XNU, run iOS inside an Android Activity, or remain available after Android has been shut down.

### Main screens

1. **Device** — codename, SoC, board IDs, CPU features, RAM, Android/kernel versions, bootloader lock state, AVB, partition map, root provider and discovered graphics/input/audio devices.
2. **Boot** — Android-hosted mode, standalone iDker mode, current/next target, selected boot backend, validation status, restart-to-target and return-to-Android instructions.
3. **iOS system** — firmware version/model compatibility, storage usage, System/Data volume status, backup/restore and preparation progress.
4. **Hardware** — display backend, resolution/refresh, GPU driver capability, touch mapping, audio, sensors, thermal/battery and known issues for the active profile.
5. **Maintenance** — logs, boot attempts, health checks, stock image hash, recovery mode and exported diagnostics.

Buttons that can cause a reboot or modify boot artifacts remain disabled until the exact profile, boot method and recovery path are verified.

## Privileged interface

The app must not call arbitrary shell strings or expose a general root terminal. It talks to a small privileged helper over a versioned local IPC interface.

Proposed operations:

- `get_capabilities`
- `get_device_fingerprint`
- `list_profiles`
- `inspect_boot_artifacts`
- `verify_stock_backup`
- `install_boot_integration`
- `set_next_boot_target`
- `cancel_next_boot_target`
- `reboot`
- `collect_diagnostics`
- `restore_stock_boot`

Each request carries a protocol version, request ID and typed arguments. The helper validates the profile fingerprint and operation preconditions. It logs every boot-image operation and never accepts arbitrary partition paths from the UI.

## Installation model

Support should be discovered rather than presumed:

- **No root / no boot integration:** Android-hosted iDroid compatibility mode only.
- **Magisk present:** install an iDker Magisk module for early-boot service and configuration where the device's ramdisk layout supports it.
- **KernelSU present:** use a supported module/service path where available; do not assume a GKI image or KMI is universally compatible.
- **Custom kernel build:** use the profile's exact kernel source, patch stack, config fragment, toolchain and matching device tree.
- **Standalone boot hand-off:** enable only a verified kexec or bootloader backend.

Magisk/KernelSU are integration providers, not dependencies of the iDker core. Do not patch either project's code or bundle their root binaries. A user may have neither installed; in that case the manager can still perform read-only probing and explain that native boot is unavailable.

## State and safety

Persist only versioned, non-secret configuration:
- selected device profile and profile revision;
- selected runtime mode and boot backend;
- guest firmware identifier and storage location;
- display/input/audio choices;
- last boot result and diagnostics pointer.

Never store user passwords, Android unlock credentials, KeyMint secrets or disk-encryption keys in the manager's preferences.

Before installing an image:
1. verify the complete device fingerprint and firmware build;
2. extract the exact target image from that device's firmware or a verified local backup;
3. hash and retain the stock image;
4. verify image header, ramdisk placement, DTB/DTBO and AVB metadata;
5. produce a patched artifact and inspect its contents;
6. require an explicit confirmation before any write;
7. preserve a documented restore path.

The current MVP implements read-only probing, a profile viewer and a disabled standalone-boot screen. It does not yet launch upstream Android-hosted ikernel. The next implementation stage is a typed PrivilegedBridge and provider discovery; boot image patching and reboot controls follow only after a real UMI reverse-boot path has been proven.
