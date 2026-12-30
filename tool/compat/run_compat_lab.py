#!/usr/bin/env python3
"""Runs the local cross-language data compatibility lab and writes a report."""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build" / "compat"


def run(name: str, cmd: list[str], env: dict[str, str] | None = None) -> dict:
    result = subprocess.run(
        cmd, cwd=ROOT, env=env, capture_output=True, text=True
    )
    return {
        "name": name,
        "command": cmd,
        "exitCode": result.returncode,
        "stdout": result.stdout[-4000:],
        "stderr": result.stderr[-4000:],
    }


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env["PATH"] = "/home/user/sdk/flutter/bin:" + env.get("PATH", "")
    checks = [
        run(
            "python-reference",
            ["python3", "shared_contracts/scripts/verify_compat_vectors.py"],
        ),
        run(
            "js-arkts-compatible",
            ["node", "harmony_app/scripts/verify_compat_vectors.mjs"],
        ),
        run(
            "dart-flutter",
            [
                "flutter",
                "test",
                "--no-pub",
                "test/contracts/cross_language_compat_test.dart",
            ],
            env=env,
        ),
        run(
            "shared-contracts-python",
            ["python3", "shared_contracts/scripts/verify_contracts.py"],
        ),
    ]
    vectors = ROOT / "shared_contracts/fixtures/compat/vectors.json"
    report = {
        "version": 1,
        "generatedAt": "2026-12-30T00:00:00Z",
        "vectorsSha256": hashlib.sha256(vectors.read_bytes()).hexdigest(),
        "vectorsCount": len(json.loads(vectors.read_text())["vectors"]),
        "platforms": {
            "python": "executed",
            "dartFlutter": "executed",
            "jsArktsCompatible": "executed",
            "kotlinWear": "source-added-not-executed-in-this-host (needs JDK17+Android SDK)",
        },
        "checks": checks,
        "passed": all(item["exitCode"] == 0 for item in checks),
    }
    (OUT / "lab_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    for item in checks:
        print(
            f"[{'PASS' if item['exitCode'] == 0 else 'FAIL'}] {item['name']}"
        )
        if item["exitCode"] != 0:
            print(item["stdout"][-1200:], file=sys.stderr)
            print(item["stderr"][-1200:], file=sys.stderr)
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
