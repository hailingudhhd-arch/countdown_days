#!/usr/bin/env python3
"""Static checks for the independent HarmonyOS Stage project.

This script checks project layout, pure-HarmonyOS runtime selection, native
service surfaces and design-token usage. Native compilation/HAP packaging is
performed separately by run_openharmony_preflight.sh (OpenHarmony SDK preflight)
or by an official HarmonyOS Command Line Tools runner.
"""
from __future__ import annotations

import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
REPO = ROOT.parent

def fail(message: str) -> None:
    raise SystemExit(f"FAIL: {message}")

def text(path: pathlib.Path) -> str:
    if not path.exists():
        fail(f"missing {path.relative_to(REPO)}")
    return path.read_text(encoding="utf-8")

def main() -> None:
    app_json = text(ROOT / "AppScope/app.json5")
    module_json = text(ROOT / "entry/src/main/module.json5")
    build_profile = text(ROOT / "build-profile.json5")
    contract = json.loads(text(REPO / "shared_contracts/contracts/platform-contract.json"))

    if '"runtimeOS": "HarmonyOS"' not in build_profile:
        fail("build-profile must select native HarmonyOS runtime")
    for forbidden in ("AndroidManifest", "com.android", "android.app", "gradle", "AOSP"):
        for path in ROOT.rglob("*"):
            if path.is_file() and path.suffix in {".ets", ".json5", ".json", ".ts"}:
                content = path.read_text(encoding="utf-8", errors="ignore")
                if forbidden in content:
                    fail(f"forbidden Android/AOSP reference {forbidden!r} in {path.relative_to(REPO)}")
    app_manifest = json.loads(app_json)
    if app_manifest.get("app", {}).get("bundleName") != "io.github.hailingudhhd.countdown_days":
        fail("unexpected bundleName")
    pubspec_match = re.search(r"^version:\s*([^\s#]+)", (REPO / "pubspec.yaml").read_text(encoding="utf-8"), re.M)
    if not pubspec_match:
        fail("missing root pubspec version")
    pubspec_full = pubspec_match.group(1)
    pubspec_name, _, pubspec_build = pubspec_full.partition("+")
    if (
        app_manifest.get("app", {}).get("versionName") != pubspec_name
        or str(app_manifest.get("app", {}).get("versionCode")) != pubspec_build
    ):
        fail(f"Harmony app version {app_manifest.get('app', {}).get('versionName')}+{app_manifest.get('app', {}).get('versionCode')} != pubspec {pubspec_full}")
    for device in ("phone", "tablet", "2in1"):
        if f'"{device}"' not in module_json:
            fail(f"module.json5 missing device type {device}")
    if "ohos.permission.PUBLISH_AGENT_REMINDER" not in module_json:
        fail("reminder permission must be declared")

    ets_root = ROOT / "entry/src/main/ets"
    capabilities = {
        "data_import_export": ["DataExchangeService.ets", "sha256Hex", "canonicalEvents", "JSON.parse"],
        "event_calculation": ["CountdownCalculator.ets", "effectiveTargetAt", "statusAt"],
        "audio": ["AudioService.ets", "media.createAVPlayer"],
        "notification": ["ReminderService.ets", "reminderAgentManager.publishReminder", "notificationManager.publish"],
        "file_access": ["DataExchangeService.ets", "DocumentViewPicker", "fileIo.openSync"],
        "foldable_layout": [
            "FoldableLayout.ets",
            "FoldableCapabilityService.ets",
            "getCurrentFoldCreaseRegion",
            "foldStatusChange",
            "windowSizeChange",
            "avoidAreaChange",
            "keyboardHeightChange",
            "TYPE_KEYBOARD",
            "keyboard-visible-single-column",
            "AppStorage.setOrCreate",
        ],
        "full_backup_cdbak": [
            "CdbackArchiveService.ets",
            "ZipStoreCodec.ets",
            "ZipStoreWriter.encode",
            "ZipDirectoryReader.read",
            "zlib.decompressFile",
            "moduleRevisions",
            "snapshotAttempt",
            "references",
        ],
        "design_tokens": [
            "DesignTokens.ets",
            "DesignTokens.radiusCard",
            "DesignTokens.theme('aurora')",
        ],
    }
    combined = "\n".join(p.read_text(encoding="utf-8") for p in ets_root.rglob("*.ets"))
    files_present = {p.name for p in ets_root.rglob("*.ets")}
    for capability, needles in capabilities.items():
        for needle in needles:
            if needle.endswith(".ets"):
                if needle not in files_present:
                    fail(f"capability {capability} missing file {needle}")
            elif needle not in combined:
                fail(f"capability {capability} missing symbol {needle}")
    # Check contract constants match the shared contract file.
    constants = text(ets_root / "contract/ContractModels.ets")
    expected = {
        "CONTRACT_VERSION": contract["contractVersion"],
        "STORE_SCHEMA_VERSION": contract["storage"]["schemaVersion"],
        "LEGACY_STORE_SCHEMA_VERSION": contract["storage"]["legacySchemaVersion"],
        "FULL_BACKUP_FORMAT_VERSION": contract["backup"]["formatVersion"],
        "LEGACY_FULL_BACKUP_FORMAT_VERSION": contract["backup"]["legacyFormatVersion"],
        "MAX_ARCHIVE_BYTES": contract["backup"]["limits"]["archiveBytes"],
        "MAX_UNCOMPRESSED_BYTES": contract["backup"]["limits"]["uncompressedBytes"],
        "MAX_ARCHIVE_ENTRIES": contract["backup"]["limits"]["entries"],
        "MAX_JSON_BYTES": contract["backup"]["limits"]["jsonBytes"],
        "MAX_COVER_BYTES": contract["backup"]["limits"]["coverBytes"],
        "MAX_AUDIO_BYTES": contract["backup"]["limits"]["audioBytes"],
        "MAX_BACKGROUND_BYTES": contract["backup"]["limits"]["backgroundBytes"],
        "MAX_SNAPSHOT_ATTEMPTS": contract["backup"]["maximumSnapshotAttempts"],
    }
    for name, value in expected.items():
        pattern = rf"export const {name}: number = ([^;]+);"
        match = re.search(pattern, constants)
        if not match:
            fail(f"missing numeric contract constant {name}")
        expr = match.group(1).strip()
        if expr.isdigit() and int(expr) != value:
            fail(f"{name} disagrees with platform-contract.json")
        if "1024 * 1024" in expr and "*" in expr:
            computed = eval(expr, {"__builtins__": {}})  # numeric literal arithmetic only
            if computed != value:
                fail(f"{name} disagrees with platform-contract.json")
        if "*" not in expr and not expr.isdigit():
            fail(f"{name} has non-literal expression {expr}")
    fmt = re.search(r"export const FULL_BACKUP_FORMAT: string = '([^']+)';", constants)
    if not fmt or fmt.group(1) != contract["backup"]["format"]:
        fail("FULL_BACKUP_FORMAT disagrees with contract")
    required = re.search(r"export const FULL_BACKUP_REQUIRED_FILES: string\[\] = \[(.*?)\];", constants, re.S)
    if not required:
        fail("missing FULL_BACKUP_REQUIRED_FILES")
    files = re.findall(r"'([^']+)'", required.group(1))
    if files != contract["backup"]["requiredFiles"]:
        fail("FULL_BACKUP_REQUIRED_FILES disagrees with contract")
    for required_file in (
        ROOT / "hvigor/hvigor-config.json5",
        ROOT / "scripts/run_openharmony_preflight.sh",
        ROOT / "scripts/verify_design_tokens.mjs",
        REPO / "shared_contracts/contracts/design-tokens.json",
    ):
        if not required_file.exists():
            fail(f"missing {required_file.relative_to(REPO)}")
    if '"world"' in module_json or "module.json5 中" in module_json:
        fail("unexpected module configuration")
    print("PASS HarmonyOS static feasibility: Stage layout, fold/window adapter, .cdbak, design tokens, contract constants, no Android dependency")

if __name__ == "__main__":
    main()
