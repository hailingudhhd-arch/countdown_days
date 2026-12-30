#!/usr/bin/env python3
"""Runs .cdbak export/import timing for 1k/10k/25k/50k events."""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "build" / "benchmarks"
SCALES = [1000, 10000, 25000, 50000]


def main() -> int:
    out_dir = Path(os.environ.get("COUNTDOWN_BACKUP_BENCH_DIR", OUT_DIR))
    out_dir.mkdir(parents=True, exist_ok=True)
    rows = []
    for scale in SCALES:
        output = out_dir / f"backup_roundtrip_{scale}.json"
        env = os.environ.copy()
        env["COUNTDOWN_BENCH_SCALE"] = str(scale)
        env["COUNTDOWN_BENCH_OUTPUT"] = str(output)
        print(f"[backup-bench] running {scale} events ...", flush=True)
        result = subprocess.run(
            [
                "flutter",
                "test",
                "--no-pub",
                "tool/benchmarks/backup_roundtrip_benchmark_test.dart",
            ],
            cwd=ROOT,
            env=env,
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            print(result.stdout[-4000:], file=sys.stderr)
            print(result.stderr[-4000:], file=sys.stderr)
            return result.returncode
        payload = json.loads(output.read_text(encoding="utf-8"))
        rows.extend(payload["rows"])
    combined = {
        "generatedAt": rows and json.loads(
            (out_dir / "backup_roundtrip_1000.json").read_text(encoding="utf-8")
        )["generatedAt"],
        "environment": json.loads(
            (out_dir / "backup_roundtrip_1000.json").read_text(encoding="utf-8")
        )["environment"],
        "scales": SCALES,
        "rows": rows,
        "note": "Host-side .cdbak timing without cover/audio resources; not device storage or battery measurement.",
    }
    (out_dir / "backup_roundtrip.json").write_text(
        json.dumps(combined, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    markdown = [
        "# Countdown Days 1k/10k/25k/50k 完整备份导出/导入基线",
        "",
        "| Events | Archive | Export | Import | Restored | RSS after import |",
        "| ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in rows:
        markdown.append(
            f"| {row['eventCount']} | {row['archiveMb']} MB | "
            f"{row['exportMs']} ms | {row['importMs']} ms | "
            f"{row['restoredCount']} | {row['rssAfterImportMb']} MB |"
        )
    markdown.extend(
        [
            "",
            "每个规模独立 `flutter test` 进程；仅事件 JSON 与 manifest/ZIP 事务，不含封面/音频资源。",
            "数据来自 Linux 主机，不能替代 Android/iOS 真机存储与低内存设备基线。",
            "",
        ]
    )
    (out_dir / "backup_roundtrip.md").write_text(
        "\n".join(markdown), encoding="utf-8"
    )
    print(f"[backup-bench] wrote {out_dir / 'backup_roundtrip.json'}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
