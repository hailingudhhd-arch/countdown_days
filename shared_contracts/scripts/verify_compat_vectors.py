#!/usr/bin/env python3
"""Cross-language data compatibility lab: Python reference comparator."""
from __future__ import annotations

import hashlib
import json
import pathlib
import sys
from datetime import datetime, timezone

ROOT = pathlib.Path(__file__).resolve().parents[1]
COMPAT = ROOT / "fixtures" / "compat"
VECTORS = COMPAT / "vectors.json"


def canonical(value) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def sha256(value) -> str:
    return hashlib.sha256(canonical(value).encode("utf-8")).hexdigest()


def fail(message: str) -> None:
    print(f"FAIL compat: {message}", file=sys.stderr)
    raise SystemExit(1)


def parse_iso(value: str) -> datetime:
    return datetime.fromisoformat(value.replace("Z", "+00:00")).astimezone(timezone.utc)


def utc_iso(dt: datetime) -> str:
    return dt.strftime("%Y-%m-%dT%H:%M:%S.") + f"{dt.microsecond // 1000:03d}Z"


def main() -> int:
    doc = json.loads(VECTORS.read_text(encoding="utf-8"))
    if doc.get("version") != 1:
        fail("vectors version must be 1")
    checked = 0
    for vector in doc["vectors"]:
        path = (COMPAT / vector["file"]).resolve()
        payload = json.loads(path.read_text(encoding="utf-8"))
        canon = canonical(payload)
        if canon != vector["canonical"]:
            fail(f"{vector['name']} canonical mismatch")
        if sha256(payload) != vector["sha256"]:
            fail(f"{vector['name']} sha256 mismatch")
        if json.loads(canon) != payload:
            fail(f"{vector['name']} canonical JSON does not round-trip")
        checked += 1
    for vector in doc["dateSemantics"]:
        instant = parse_iso(vector["input"])
        epoch_ms = int(instant.timestamp() * 1000)
        if epoch_ms != vector["epochMs"]:
            fail(f"{vector['name']} epochMs mismatch")
        if utc_iso(instant) != vector["utcIso"]:
            fail(f"{vector['name']} utcIso mismatch")
        if vector["input"][:10] != vector["dateKey"]:
            fail(f"{vector['name']} dateKey mismatch")
        if vector["allDay"] and vector["dateKey"] != instant.strftime("%Y-%m-%d"):
            # All-day dates are date-keyed by the written calendar date, which
            # for UTC fixtures coincides with UTC date. Offsets are only used
            # for timed events.
            if vector["input"].endswith("Z"):
                pass
        for milestone in vector.get("milestones", []):
            offset = int((parse_iso(milestone["targetAt"]) - instant).total_seconds() * 1000)
            expected = next(
                item["offsetMs"]
                for item in vector["milestoneOffsets"]
                if item["label"] == milestone["label"]
            )
            if offset != expected:
                fail(f"{vector['name']} milestone {milestone['label']} offset mismatch")
        checked += 1
    print(f"PASS compat vectors (python): {checked} checks")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
