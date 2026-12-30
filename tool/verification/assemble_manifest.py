#!/usr/bin/env python3
"""Assembles a single-platform runtime evidence manifest for CI jobs."""
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
from datetime import datetime, timezone


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--platform", required=True)
    parser.add_argument("--status", required=True,
                        choices=["passed", "failed", "blocked", "not_run"])
    parser.add_argument("--reason", default="")
    parser.add_argument("--dir", required=True, type=pathlib.Path)
    parser.add_argument("--commit", default="")
    parser.add_argument("--os", default="")
    parser.add_argument("--runner", default="")
    parser.add_argument("--launch-log", default="")
    parser.add_argument("--screenshot", action="append", default=[])
    parser.add_argument("--step", action="append", default=[],
                        help="name|command|log-file|status")
    args = parser.parse_args()
    base = args.dir
    base.mkdir(parents=True, exist_ok=True)
    steps = []
    for raw in args.step:
        parts = raw.split("|")
        if len(parts) != 4:
            raise SystemExit(f"--step must be name|command|log|status: {raw}")
        steps.append({
            "name": parts[0],
            "command": parts[1],
            "log": parts[2],
            "status": parts[3],
        })
    entry = {
        "platform": args.platform,
        "status": args.status,
        "reason": args.reason,
        "commit": args.commit,
        "environment": {
            "os": args.os,
            "runner": args.runner,
        },
        "launchLog": args.launch_log,
        "steps": steps,
        "screenshots": args.screenshot,
    }
    manifest = {
        "schemaVersion": 1,
        "generatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "commit": args.commit,
        "platforms": [entry],
        "artifacts": [],
    }
    for candidate in base.iterdir():
        if candidate.is_file() and candidate.name != "manifest.json":
            manifest["artifacts"].append({
                "path": candidate.name,
                "sha256": hashlib.sha256(candidate.read_bytes()).hexdigest(),
            })
    out = base / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
