#!/usr/bin/env python3
"""Validate shared Countdown Days contracts, fixtures and canonical digests.

Runs in CI and locally. Requires the `jsonschema` Python package.
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import re
import sys
from datetime import datetime

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCHEMAS = ROOT / "schemas"
VALID = ROOT / "fixtures" / "valid"
INVALID = ROOT / "fixtures" / "invalid"

try:
    from jsonschema import Draft202012Validator
except ImportError as exc:  # pragma: no cover - message tested by humans
    raise SystemExit("install jsonschema: python3 -m pip install jsonschema") from exc

SHA256 = re.compile(r"^[0-9a-f]{64}$")
DATE_TIME = re.compile(
    r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})?$"
)


def load(path: pathlib.Path):
    return json.loads(path.read_text(encoding="utf-8"))


def canonical(value) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def digest(value) -> str:
    return hashlib.sha256(canonical(value).encode("utf-8")).hexdigest()


def datetime_from_iso(value: str):
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def fail(message: str) -> None:
    print(f"FAIL: {message}", file=sys.stderr)
    raise SystemExit(1)


def expect_valid(validator, document, label: str) -> None:
    errors = sorted(validator.iter_errors(document), key=lambda e: list(e.path))
    if errors:
        details = "; ".join(
            f"{'/'.join(map(str, e.path)) or '<root>'}: {e.message}" for e in errors
        )
        fail(f"{label} should be valid: {details}")


def expect_invalid(validator, document, label: str) -> None:
    if validator.is_valid(document):
        fail(f"{label} should fail schema validation")


SYNC_PAYLOAD_KEYS = (
    "schemaVersion",
    "sourcePlatform",
    "baseRevision",
    "revision",
    "events",
    "deletedEventIds",
    "pendingOps",
    "conflicts",
    "resources",
)


def sync_payload(doc):
    payload = {key: doc[key] for key in SYNC_PAYLOAD_KEYS}
    if doc.get("schemaVersion", 2) >= 2:
        payload["eventRevisions"] = doc.get("eventRevisions", {})
        payload["tombstones"] = doc.get("tombstones", [])
    return payload


def main() -> None:
    contract = load(ROOT / "contracts" / "platform-contract.json")
    event_schema = load(SCHEMAS / "countdown-event.schema.json")
    store_schema = load(SCHEMAS / "countdown-store.schema.json")
    manifest_schema = load(SCHEMAS / "full-backup-manifest.schema.json")
    sync_schema = load(SCHEMAS / "sync-envelope.schema.json")
    validators = {
        "event": Draft202012Validator(event_schema),
        "store": Draft202012Validator(store_schema),
        "manifest": Draft202012Validator(manifest_schema),
        "sync": Draft202012Validator(sync_schema),
    }
    for name, validator in validators.items():
        validator.check_schema(validator.schema)

    # Contract constants must stay aligned with the published JSON Schemas.
    event_required = contract["event"]["requiredFields"]
    if event_schema["required"] != event_required:
        fail("platform-contract event.requiredFields disagrees with event schema")
    if event_schema["properties"]["repeatRule"]["enum"] != contract["event"]["repeatRules"]:
        fail("platform-contract repeatRules disagrees with event schema")
    if manifest_schema["properties"]["format"]["const"] != contract["backup"]["format"]:
        fail("backup format disagrees between contract and manifest schema")
    if manifest_schema["properties"]["formatVersion"]["enum"] != [
        contract["backup"]["legacyFormatVersion"],
        contract["backup"]["formatVersion"],
    ]:
        fail("backup format versions disagree between contract and manifest schema")
    limits = contract["backup"]["limits"]
    if manifest_schema["properties"]["snapshotAttempt"]["maximum"] != contract["backup"]["maximumSnapshotAttempts"]:
        fail("snapshotAttempt maximum disagrees with contract")
    if manifest_schema["properties"]["dataFiles"]["maxItems"] != limits["entries"]:
        fail("manifest entry limit disagrees with contract")
    if store_schema["properties"]["integrity"]["properties"]["algorithm"]["const"] != contract["storage"]["integrityAlgorithm"]:
        fail("integrity algorithm disagrees with contract")
    if store_schema["properties"]["schemaVersion"]["enum"] != [
        contract["storage"]["legacySchemaVersion"],
        contract["storage"]["schemaVersion"],
    ]:
        fail("store schema versions disagree with contract")
    sync_contract = contract["sync"]
    if sync_schema["properties"]["protocolVersion"]["const"] != sync_contract["protocolVersion"]:
        fail("sync protocolVersion disagrees with contract")
    if sync_schema["properties"]["schemaVersion"]["enum"] != sync_contract["schemaVersions"]:
        fail("sync schema versions disagree with contract")
    if sync_schema["properties"]["sourcePlatform"]["enum"] != sync_contract["sourcePlatforms"]:
        fail("sync source platforms disagree with contract")
    if "wearos" not in contract["app"]["platforms"]:
        fail("wearos must be a first-class contract platform")
    if sync_schema["properties"]["pendingOps"]["items"]["properties"]["type"]["enum"] != sync_contract["operationTypes"]:
        fail("sync operation types disagree with contract")
    if sync_schema["properties"]["conflicts"]["items"]["properties"]["resolution"]["enum"] != sync_contract["conflictResolutions"]:
        fail("sync conflict resolutions disagree with contract")
    for key in ("eventRevisions", "tombstones", "retryPolicy", "idempotency", "deviceIdentity"):
        if key not in sync_contract:
            fail(f"sync contract missing {key}")
        if key in ("eventRevisions", "tombstones") and key not in sync_schema["properties"]:
            fail(f"sync schema missing {key}")

    # Valid fixtures: schema + semantics.
    store_v2 = load(VALID / "countdown-store-v2.json")
    store_v1 = load(VALID / "countdown-store-v1.json")
    store_validator = validators["store"]
    expect_valid(store_validator, store_v2, "countdown-store-v2.json")
    expect_valid(store_validator, store_v1, "countdown-store-v1.json")
    if store_v1.get("schemaVersion") != 1 or "integrity" in store_v1:
        fail("v1 fixture must not contain integrity metadata")
    events = store_v2["events"]
    if store_v2["integrity"]["digest"] != digest(events):
        fail("v2 fixture digest does not match canonical events digest")
    if len(events) != 2 or events[0]["id"] != "sample-all-day":
        fail("v2 fixture events changed unexpectedly")
    for event in events:
        expect_valid(validators["event"], event, f"event {event.get('id')}")

    for name, kind in (
        ("countdown-event-timed-offset.json", "event"),
        ("countdown-event-allday-utc.json", "event"),
    ):
        doc = load(VALID / name)
        expect_valid(validators[kind], doc, name)
        for field in ("targetAt", "createdAt"):
            if not DATE_TIME.match(doc[field]):
                fail(f"{name} has malformed {field}")

    manifest = load(VALID / "full-backup-manifest.json")
    manifest_validator = validators["manifest"]
    expect_valid(manifest_validator, manifest, "full-backup-manifest.json")
    data_files = manifest["dataFiles"]
    resource_files = manifest["resourceFiles"]
    all_entries = data_files + resource_files
    paths = [entry["path"] for entry in all_entries]
    if len(paths) != len(set(paths)):
        fail("manifest fixture contains duplicate paths")
    for required_path in contract["backup"]["requiredFiles"]:
        if required_path == "manifest.json":
            continue
        matching = [entry for entry in data_files if entry["path"] == required_path]
        if len(matching) != 1 or not matching[0]["required"]:
            fail(f"manifest fixture missing required data file {required_path}")
    for name, role in contract["backup"]["dataFileRoles"].items():
        matching = [entry for entry in data_files if entry["path"] == name]
        if not matching or matching[0]["role"] != role:
            fail(f"manifest role mismatch for {name}")
    for entry in all_entries:
        if not SHA256.match(entry["sha256"]):
            fail(f"malformed sha256 for {entry['path']}")
        if entry["byteSize"] < 0:
            fail(f"negative byteSize for {entry['path']}")
        role = entry["role"]
        if role == "cover" and not entry["path"].startswith("assets/covers/"):
            fail("cover path must stay under assets/covers/")
        if role == "audio" and not entry["path"].startswith("assets/audio/"):
            fail("audio path must stay under assets/audio/")
        if role == "background" and not re.match(
            r"^assets/backgrounds/custom-background\.(jpg|jpeg|png)$", entry["path"]
        ):
            fail("background path must match custom-background pattern")
    covers = [entry for entry in resource_files if entry["role"] == "cover"]
    audios = [entry for entry in resource_files if entry["role"] == "audio"]
    if manifest["coverCount"] != len(covers) or manifest["audioCount"] != len(audios):
        fail("manifest resource counts disagree with resourceFiles")
    event_ids = {event["id"] for event in events}
    resource_paths = {entry["path"] for entry in resource_files}
    for reference in manifest["references"]:
        if reference["from"] not in event_ids:
            fail(f"reference source event missing: {reference['from']}")
        if reference["to"] not in resource_paths:
            fail(f"reference target missing: {reference['to']}")
        if reference["type"] == "event_cover" and reference["to"] not in {
            entry["path"] for entry in covers
        }:
            fail("event_cover reference must target a cover")
        if reference["type"] == "event_sound" and reference["to"] not in {
            entry["path"] for entry in audios
        }:
            fail("event_sound reference must target an audio resource")

    # Invalid fixtures: schema-invalid ones must be rejected structurally;
    # bad-digest fixture is structurally valid and rejected by semantic check.
    expect_invalid(store_validator, load(INVALID / "store-v1-with-integrity.json"), "store-v1-with-integrity.json")
    expect_invalid(validators["event"], load(INVALID / "event-bad-repeat.json"), "event-bad-repeat.json")
    expect_invalid(manifest_validator, load(INVALID / "manifest-v2-missing-datafiles.json"), "manifest-v2-missing-datafiles.json")
    bad_digest = load(INVALID / "store-bad-digest.json")
    expect_valid(store_validator, bad_digest, "store-bad-digest.json (shape)")
    if digest(bad_digest["events"]) == bad_digest["integrity"]["digest"]:
        fail("store-bad-digest.json should not contain a matching digest")

    # Cross-device sync envelopes: schema shape, canonical digest, conflict
    # semantics, chunk bounds, and legacy schemaVersion=1 upcast.
    sync_validator = validators["sync"]
    sync_names = (
        "sync-envelope-incremental.json",
        "sync-envelope-wear-offline-queue.json",
        "sync-envelope-legacy-v1.json",
    )
    for name in sync_names:
        doc = load(VALID / name)
        expect_valid(sync_validator, doc, name)
        if doc["revision"] < doc["baseRevision"]:
            fail(f"{name} revision regressed")
        if doc["chunkIndex"] >= doc["chunkCount"]:
            fail(f"{name} chunk index is outside chunk count")
        if doc["schemaVersion"] >= 2 and (
            "eventRevisions" not in doc or "tombstones" not in doc
        ):
            fail(f"{name} must declare eventRevisions and tombstones")
        if doc["payloadSha256"] != digest(sync_payload(doc)):
            fail(f"{name} payload digest does not match canonical payload")
        for event_id, metadata in doc.get("eventRevisions", {}).items():
            if not event_id or not isinstance(metadata, dict):
                fail(f"{name} invalid eventRevisions entry")
            if not isinstance(metadata.get("revision"), int) or metadata["revision"] < 1:
                fail(f"{name} eventRevisions revision must be positive")
            if not metadata.get("deviceId"):
                fail(f"{name} eventRevisions deviceId is required")
            if not DATE_TIME.match(metadata.get("updatedAt", "")):
                fail(f"{name} eventRevisions updatedAt is malformed")
        tombstone_ids = []
        for tombstone in doc.get("tombstones", []):
            tombstone_ids.append(tombstone.get("eventId"))
            if not isinstance(tombstone.get("revision"), int) or tombstone["revision"] < 1:
                fail(f"{name} tombstone revision must be positive")
            if not tombstone.get("deviceId"):
                fail(f"{name} tombstone deviceId is required")
            if not DATE_TIME.match(tombstone.get("deletedAt", "")):
                fail(f"{name} tombstone deletedAt is malformed")
        if len(tombstone_ids) != len(set(tombstone_ids)):
            fail(f"{name} tombstones must be unique by eventId")
        for event in doc["events"]:
            expect_valid(validators["event"], event, f"{name} event {event.get('id')}")
        for op in doc["pendingOps"]:
            if "event" in op:
                expect_valid(validators["event"], op["event"], f"{name} pending op {op['opId']}")
        if not DATE_TIME.match(doc["generatedAt"]):
            fail(f"{name} has malformed generatedAt")
        try:
            datetime_from_iso(doc["generatedAt"])
        except ValueError:
            fail(f"{name} generatedAt is not a valid timestamp")

    legacy = load(VALID / "sync-envelope-legacy-v1.json")
    if legacy["schemaVersion"] != 1:
        fail("legacy sync fixture must use schemaVersion=1")
    upcast = json.loads(json.dumps(legacy))
    upcast["schemaVersion"] = 2
    upcast["eventRevisions"] = {}
    upcast["tombstones"] = []
    upcast["payloadSha256"] = digest(sync_payload(upcast))
    expect_valid(sync_validator, upcast, "legacy v1 upcast to v2")
    if upcast["events"] != legacy["events"]:
        fail("legacy v1 migration must not rewrite event fields")

    revision_regression = load(INVALID / "sync-envelope-revision-regression.json")
    expect_valid(
        sync_validator,
        revision_regression,
        "sync-envelope-revision-regression.json (shape)",
    )
    if revision_regression["revision"] >= revision_regression["baseRevision"]:
        fail("sync-envelope-revision-regression.json should regress revision")
    expect_invalid(
        sync_validator,
        load(INVALID / "sync-envelope-bad-platform.json"),
        "sync-envelope-bad-platform.json",
    )
    for name in ("sync-envelope-bad-digest.json", "sync-envelope-bad-chunk.json"):
        doc = load(INVALID / name)
        expect_valid(sync_validator, doc, f"{name} (shape)")
        if doc["payloadSha256"] == digest(sync_payload(doc)):
            fail(f"{name} should not contain a matching payload digest")
        if name.endswith("bad-chunk.json") and doc["chunkIndex"] < doc["chunkCount"]:
            fail("sync-envelope-bad-chunk.json should violate chunk bounds")

    print(
        "PASS shared contracts: schemas aligned, "
        f"{len(list(VALID.glob('*.json')))} valid fixtures and "
        f"{len(list(INVALID.glob('*.json')))} invalid fixtures checked"
    )


if __name__ == "__main__":
    main()
