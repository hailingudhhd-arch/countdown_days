#!/usr/bin/env python3
"""Validates five-platform runtime evidence manifests.

A manifest may report `passed`, `failed`, `blocked` or `not_run`. Only a
`passed` manifest needs launch log + screenshot + environment; a `passed`
platform without those artifacts is rejected. `blocked` and `not_run` entries
must state a concrete blocker/reason and are never counted as passed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import struct
import sys

REQUIRED_PLATFORMS = {"android", "ios", "windows", "linux", "macos"}
STATUSES = {"passed", "failed", "blocked", "not_run"}


def png_size(path: pathlib.Path) -> tuple[int, int] | None:
    data = path.read_bytes()
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    return struct.unpack(">II", data[16:24])


def validate_manifest(path: pathlib.Path, require_all_platforms: bool = True) -> list[str]:
    errors: list[str] = []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        return [f"invalid JSON: {exc}"]
    base = path.parent
    for key in ("schemaVersion", "generatedAt", "commit", "platforms"):
        if key not in data:
            errors.append(f"missing top-level field {key}")
    if data.get("schemaVersion") != 1:
        errors.append("schemaVersion must be 1")
    platforms = data.get("platforms")
    if not isinstance(platforms, list):
        return errors + ["platforms must be a list"]
    names = set()
    for entry in platforms:
        if not isinstance(entry, dict):
            errors.append("platform entry must be object")
            continue
        name = entry.get("platform")
        names.add(name)
        if name not in REQUIRED_PLATFORMS:
            errors.append(f"unknown platform: {name}")
        status = entry.get("status")
        if status not in STATUSES:
            errors.append(f"{name}: invalid status {status}")
        if status in ("blocked", "not_run", "failed"):
            if not entry.get("reason"):
                errors.append(f"{name}: {status} requires a concrete reason")
            continue
        if status != "passed":
            continue
        # passed requires reproducible artifacts
        if not entry.get("commit"):
            errors.append(f"{name}: passed requires commit")
        env = entry.get("environment")
        if not isinstance(env, dict) or not env.get("os"):
            errors.append(f"{name}: passed requires environment.os")
        launch = entry.get("launchLog")
        if not isinstance(launch, str) or not launch:
            errors.append(f"{name}: passed requires launchLog")
        else:
            log_path = (base / launch).resolve()
            if not log_path.is_file() or log_path.stat().st_size == 0:
                errors.append(f"{name}: launchLog missing or empty: {launch}")
        steps = entry.get("steps")
        if not isinstance(steps, list) or not steps:
            errors.append(f"{name}: passed requires non-empty steps")
        else:
            for i, step in enumerate(steps):
                if step.get("status") != "passed":
                    errors.append(f"{name}: step {i} is not passed")
                if not step.get("command") or not step.get("log"):
                    errors.append(f"{name}: step {i} missing command/log")
                else:
                    sp = (base / step["log"]).resolve()
                    if not sp.is_file() or sp.stat().st_size == 0:
                        errors.append(f"{name}: step log missing or empty: {step['log']}")
        shots = entry.get("screenshots")
        if not isinstance(shots, list) or not shots:
            errors.append(f"{name}: passed requires at least one screenshot")
        else:
            for shot in shots:
                p = (base / shot).resolve()
                if not p.is_file():
                    errors.append(f"{name}: screenshot missing: {shot}")
                    continue
                size = png_size(p)
                if size is None or size[0] <= 0 or size[1] <= 0:
                    errors.append(f"{name}: screenshot is not a valid PNG: {shot}")
    if require_all_platforms:
        missing = REQUIRED_PLATFORMS - names
        if missing:
            errors.append(f"missing platforms: {sorted(missing)}")
    for artifact in data.get("artifacts", []):
        p = (base / artifact["path"]).resolve()
        if not p.is_file():
            errors.append(f"artifact missing: {artifact['path']}")
        elif artifact.get("sha256"):
            digest = hashlib.sha256(p.read_bytes()).hexdigest()
            if digest != artifact["sha256"]:
                errors.append(f"artifact sha256 mismatch: {artifact['path']}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("manifests", nargs="+", type=pathlib.Path)
    parser.add_argument("--allow-partial", action="store_true")
    args = parser.parse_args()
    failed = False
    for path in args.manifests:
        errors = validate_manifest(path, require_all_platforms=not args.allow_partial)
        if errors:
            failed = True
            print(f"FAIL {path}:", file=sys.stderr)
            for error in errors:
                print(f"  - {error}", file=sys.stderr)
        else:
            data = json.loads(path.read_text(encoding="utf-8"))
            counts = {}
            for entry in data["platforms"]:
                counts[entry["status"]] = counts.get(entry["status"], 0) + 1
            print(f"PASS {path}: {counts}")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
