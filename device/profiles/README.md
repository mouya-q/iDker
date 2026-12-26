# Device profiles

Device profiles are the contract between the device-neutral manager/boot controller and a concrete Android device.

- `../profile.schema.json` defines schema version 1.
- `umi.json` is the first reference profile. It records the UMI source lock and only the runtime observations currently verified.
- Boot partition layout, AVB, kexec, standalone display/GPU and reverse boot remain explicitly unknown/unverified until inspected on the physical device.

A profile must never infer support from the SoC name alone. Device-specific panel, touch, PMIC, vendor modules, firmware, bootloader and partition layout are required fields in the support process.

The manager must reject a boot artifact when its device codename, board ID, firmware fingerprint, boot header and profile revision do not match. Unknown values are not wildcards.
