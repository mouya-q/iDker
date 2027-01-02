#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Validate versioned iDker device profiles without third-party dependencies."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_PATH = ROOT / "device" / "profile.schema.json"
PROFILE_DIR = ROOT / "device" / "profiles"


def load_json(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"{path.relative_to(ROOT)}: {exc}") from exc
    if not isinstance(data, dict):
        raise ValueError(f"{path.relative_to(ROOT)}: top-level JSON value must be an object")
    return data


def require(mapping: dict[str, Any], keys: tuple[str, ...], context: str) -> None:
    missing = [key for key in keys if key not in mapping]
    if missing:
        raise ValueError(f"{context}: missing required fields: {', '.join(missing)}")


def enum_value(mapping: dict[str, Any], key: str, allowed: tuple[str, ...], context: str) -> None:
    value = mapping.get(key)
    if value not in allowed:
        raise ValueError(f"{context}.{key}: expected one of {', '.join(allowed)}, got {value!r}")


def string_or_null(mapping: dict[str, Any], key: str, context: str) -> None:
    value = mapping.get(key)
    if value is not None and not isinstance(value, str):
        raise ValueError(f"{context}.{key}: expected a string or null")


def string_array(mapping: dict[str, Any], key: str, context: str) -> list[str]:
    value = mapping.get(key, [])
    if not isinstance(value, list) or any(not isinstance(item, str) for item in value):
        raise ValueError(f"{context}.{key}: expected an array of strings")
    return value


def validate_profile(path: Path) -> None:
    profile = load_json(path)
    require(
        profile,
        ("schema_version", "id", "device", "soc", "kernel", "android_bootstrap", "boot", "hardware", "validation"),
        path.name,
    )
    if profile["schema_version"] != 2:
        raise ValueError(f"{path.name}: unsupported schema_version {profile['schema_version']!r}")
    if profile["id"] != path.stem:
        raise ValueError(f"{path.name}: id must match the filename stem")

    for section, keys in (
        ("device", ("vendor", "model", "codename")),
        ("soc", ("vendor", "platform")),
        ("kernel", ("source", "ref", "commit", "version", "defconfig")),
        ("android_bootstrap", ("status", "kernel", "kexec", "bootloader")),
        ("boot", ("status",)),
        ("validation", ("level", "notes")),
    ):
        value = profile.get(section)
        if not isinstance(value, dict):
            raise ValueError(f"{path.name}: {section} must be an object")
        require(value, keys, f"{path.name}:{section}")

    kernel = profile["kernel"]
    if not re.fullmatch(r"[0-9a-f]{40}", str(kernel["commit"])):
        raise ValueError(f"{path.name}: kernel.commit must be a 40-character lowercase SHA")
    host_patches = string_array(kernel, "patches", f"{path.name}:kernel")
    host_fragments = string_array(kernel, "config_fragments", f"{path.name}:kernel")

    bootstrap = profile["android_bootstrap"]
    enum_value(bootstrap, "status", ("unknown", "probed", "patched", "boot-tested", "supported"),
               f"{path.name}:android_bootstrap")
    bootstrap_kernel = bootstrap["kernel"]
    if not isinstance(bootstrap_kernel, dict):
        raise ValueError(f"{path.name}: android_bootstrap.kernel must be an object")
    require(bootstrap_kernel, ("source", "ref", "commit", "version", "defconfig"),
            f"{path.name}:android_bootstrap.kernel")
    for field in ("source", "ref", "commit", "version", "defconfig"):
        string_or_null(bootstrap_kernel, field, f"{path.name}:android_bootstrap.kernel")
    bootstrap_commit = bootstrap_kernel.get("commit")
    if bootstrap_commit is not None and not re.fullmatch(r"[0-9a-f]{40}", bootstrap_commit):
        raise ValueError(f"{path.name}: android_bootstrap.kernel.commit must be null or a 40-character lowercase SHA")
    bootstrap_patches = string_array(bootstrap_kernel, "patches", f"{path.name}:android_bootstrap.kernel")
    bootstrap_fragments = string_array(bootstrap_kernel, "config_fragments", f"{path.name}:android_bootstrap.kernel")

    kexec = bootstrap["kexec"]
    if not isinstance(kexec, dict):
        raise ValueError(f"{path.name}: android_bootstrap.kexec must be an object")
    require(kexec, ("config", "load_disabled", "forward_tested", "reverse_tested"),
            f"{path.name}:android_bootstrap.kexec")
    enum_value(kexec, "config", ("unknown", "yes", "no"), f"{path.name}:android_bootstrap.kexec")
    enum_value(kexec, "load_disabled", ("unknown", "0", "1"), f"{path.name}:android_bootstrap.kexec")
    if not isinstance(kexec.get("forward_tested"), bool) or not isinstance(kexec.get("reverse_tested"), bool):
        raise ValueError(f"{path.name}: KEXEC test results must be booleans")

    bootloader = bootstrap["bootloader"]
    if not isinstance(bootloader, dict):
        raise ValueError(f"{path.name}: android_bootstrap.bootloader must be an object")
    require(bootloader, ("status", "ramdisk_partition", "avb_state"),
            f"{path.name}:android_bootstrap.bootloader")
    enum_value(bootloader, "status", ("unknown", "probed", "boot-tested", "supported"),
               f"{path.name}:android_bootstrap.bootloader")
    string_or_null(bootloader, "ramdisk_partition", f"{path.name}:android_bootstrap.bootloader")
    string_or_null(bootloader, "avb_state", f"{path.name}:android_bootstrap.bootloader")

    boot = profile["boot"]
    enum_value(boot, "status", ("unknown", "probed", "buildable", "boot-tested", "supported"),
               f"{path.name}:boot")
    methods = boot.get("methods", [])
    allowed_methods = ("kexec", "bootloader-slot", "bootloader-chainload", "android-hosted")
    if not isinstance(methods, list) or any(method not in allowed_methods for method in methods):
        raise ValueError(f"{path.name}:boot.methods contains an unsupported method")
    if len(set(methods)) != len(methods):
        raise ValueError(f"{path.name}:boot.methods must not contain duplicates")
    if not isinstance(boot.get("verified_return_to_android", False), bool):
        raise ValueError(f"{path.name}:boot.verified_return_to_android must be a boolean")

    validation = profile["validation"]
    enum_value(validation, "level",
               ("unprobed", "runtime-probed", "build-verified", "boot-tested", "release-supported"),
               f"{path.name}:validation")

    if profile["id"] == "umi":
        source_manifest = ROOT / "device" / "umi" / "sources.env"
        manifest = {}
        for line in source_manifest.read_text(encoding="utf-8").splitlines():
            if "=" in line and not line.lstrip().startswith("#"):
                key, value = line.split("=", 1)
                manifest[key.strip()] = value.strip()
        if manifest.get("KERNEL_COMMIT") != kernel["commit"]:
            raise ValueError(f"{path.name}: kernel.commit differs from sources.env")
        if manifest.get("KERNEL_DEFCONFIG") != kernel["defconfig"]:
            raise ValueError(f"{path.name}: kernel.defconfig differs from sources.env")

    for field, entries in (("config_fragments", host_fragments), ("patches", host_patches),
                           ("android bootstrap config_fragments", bootstrap_fragments),
                           ("android bootstrap patches", bootstrap_patches)):
        for item in entries:
            candidate = ROOT / item
            if not candidate.is_file():
                raise ValueError(f"{path.name}: missing {field} file {item}")

    if not isinstance(profile["validation"]["notes"], list):
        raise ValueError(f"{path.name}: validation.notes must be an array")


def main() -> int:
    try:
        schema = load_json(SCHEMA_PATH)
        if schema.get("$schema") != "https://json-schema.org/draft/2020-12/schema":
            raise ValueError("profile schema must declare JSON Schema 2020-12")
        if schema.get("properties", {}).get("schema_version", {}).get("const") != 2:
            raise ValueError("profile schema and validator must both use schema_version 2")
        profiles = sorted(PROFILE_DIR.glob("*.json"))
        if not profiles:
            raise ValueError("no device profiles found")
        for profile in profiles:
            validate_profile(profile)
        print(f"Validated {len(profiles)} device profile(s) and {SCHEMA_PATH.relative_to(ROOT)}")
        return 0
    except ValueError as exc:
        print(f"profile validation failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
