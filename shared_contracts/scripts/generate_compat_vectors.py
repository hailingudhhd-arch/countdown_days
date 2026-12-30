#!/usr/bin/env python3
"""Regenerates shared_contracts/fixtures/compat/vectors.json.

Run after changing any referenced shared contract/fixture, then rerun:
  python3 shared_contracts/scripts/verify_compat_vectors.py
  node harmony_app/scripts/verify_compat_vectors.mjs
  flutter test --no-pub test/contracts/cross_language_compat_test.dart
"""
from __future__ import annotations

import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
COMPAT = ROOT / "fixtures" / "compat"


def canonical(value) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def sha(value) -> str:
    return hashlib.sha256(canonical(value).encode("utf-8")).hexdigest()


def date_sem(name, iso, all_day, repeat="none", milestones=()):
    dt = datetime.fromisoformat(iso.replace("Z", "+00:00"))
    utc = dt.astimezone(timezone.utc)
    ms = int(utc.timestamp() * 1000)
    return {
        "name": name,
        "input": iso,
        "allDay": all_day,
        "repeatRule": repeat,
        "epochMs": ms,
        "utcIso": utc.strftime("%Y-%m-%dT%H:%M:%S.") + f"{utc.microsecond // 1000:03d}Z",
        "dateKey": iso[:10],
        "milestones": [
            {"label": label, "targetAt": target} for label, target in milestones
        ],
        "milestoneOffsets": [
            {
                "label": label,
                "offsetMs": int(
                    datetime.fromisoformat(target.replace("Z", "+00:00"))
                    .astimezone(timezone.utc)
                    .timestamp()
                    * 1000
                )
                - ms,
            }
            for label, target in milestones
        ],
    }


def main() -> int:
    # Compat-only fixtures are stable inputs; regenerate them here so the file
    # is self-contained if the fixtures directory is copied.
    event_ms = {
        "id": "milestone-vector-1",
        "title": "里程碑与 Unicode ⌛️",
        "targetAt": "2027-06-01T09:30:00+08:00",
        "allDay": False,
        "repeatRule": "yearly",
        "emoji": "⌛️",
        "colorValue": 4280391411,
        "isPinned": True,
        "createdAt": "2026-12-29T08:00:00+08:00",
        "note": '包含 "引号" 与换行\n第二行',
        "milestones": [
            {"label": "100 天", "targetAt": "2027-02-09T09:30:00+08:00"},
            {"label": "周年", "targetAt": "2028-06-01T09:30:00+08:00"},
        ],
    }
    (ROOT / "fixtures/valid/countdown-event-with-milestones.json").write_text(
        json.dumps(event_ms, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    canonical_unicode = {
        "z": "最后",
        "a": {"β": "希腊字母", "emoji": "⌚", "nested": [3, 2, 1]},
        "emptyObj": {},
        "emptyArr": [],
        "boolFalse": False,
        "boolTrue": True,
        "nullValue": None,
        "integer": 4280391411,
        "negative": -42,
        "unicodeEscape": 'line1\nline2\t"quote"\\slash',
    }
    (COMPAT / "canonical-unicode.json").write_text(
        json.dumps(canonical_unicode, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    files = [
        ("event-timed-offset", "../valid/countdown-event-timed-offset.json", "event"),
        ("event-allday-utc", "../valid/countdown-event-allday-utc.json", "event"),
        ("event-with-milestones", "../valid/countdown-event-with-milestones.json", "event"),
        ("store-v2", "../valid/countdown-store-v2.json", "store"),
        ("store-v1", "../valid/countdown-store-v1.json", "store"),
        ("full-backup-manifest", "../valid/full-backup-manifest.json", "manifest"),
        ("sync-envelope-incremental", "../valid/sync-envelope-incremental.json", "sync"),
        ("sync-envelope-legacy-v1", "../valid/sync-envelope-legacy-v1.json", "sync"),
        ("sync-envelope-wear-offline-queue", "../valid/sync-envelope-wear-offline-queue.json", "sync"),
        ("design-tokens", "../../contracts/design-tokens.json", "design-tokens"),
        ("canonical-unicode", "canonical-unicode.json", "canonical-json"),
    ]
    vectors = []
    for name, rel, kind in files:
        payload = json.loads((COMPAT / rel).read_text(encoding="utf-8"))
        vectors.append(
            {
                "name": name,
                "kind": kind,
                "file": rel,
                "canonical": canonical(payload),
                "sha256": sha(payload),
            }
        )
    dates = [
        date_sem("offset-plus-8", "2027-01-01T00:00:00+08:00", False),
        date_sem("utc-z", "2027-01-01T00:00:00Z", True, "yearly"),
        date_sem(
            "milestones-offset",
            "2027-06-01T09:30:00+08:00",
            False,
            "yearly",
            [
                ("100 天", "2027-02-09T09:30:00+08:00"),
                ("周年", "2028-06-01T09:30:00+08:00"),
            ],
        ),
        date_sem(
            "negative-offset", "2026-12-31T23:30:00-05:00", False
        ),
    ]
    doc = {
        "version": 1,
        "description": "Cross-language compatibility vectors: Python, Dart, JS/ArkTS-compatible, Kotlin must produce identical canonical JSON, SHA-256, and date semantics.",
        "canonicalization": "recursive key sort, compact separators, UTF-8, non-ASCII preserved, lowercase hex SHA-256",
        "vectors": vectors,
        "dateSemantics": dates,
    }
    (COMPAT / "vectors.json").write_text(
        json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"wrote {COMPAT / 'vectors.json'} ({len(vectors)} vectors, {len(dates)} date vectors)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
