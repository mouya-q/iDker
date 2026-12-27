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
    if not isinstance(kernel.get("patches", []), list):
        raise ValueError(f"{path.name}: kernel.patches must be an array")
    if not isinstance(kernel.get("config_fragments", []), list):
        raise ValueError(f"{path.name}: kernel.config_fragments must be an array")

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

    for field in ("config_fragments", "patches"):
        for item in kernel.get(field, []):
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
