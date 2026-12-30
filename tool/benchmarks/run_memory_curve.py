#!/usr/bin/env python3
"""Runs the 1k/10k/25k/50k memory curve tiers in isolated Flutter test processes."""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "build" / "benchmarks"
SCALES = [1000, 10000, 25000, 50000]
CYCLES = int(os.environ.get("COUNTDOWN_MEMORY_CURVE_CYCLES", "8"))


def main() -> int:
    out_dir = Path(os.environ.get("COUNTDOWN_MEMORY_CURVE_DIR", OUT_DIR))
    out_dir.mkdir(parents=True, exist_ok=True)
    rows = []
    for scale in SCALES:
        output = out_dir / f"memory_curve_{scale}.json"
        env = os.environ.copy()
        env["COUNTDOWN_MEMORY_CURVE_SCALE"] = str(scale)
        env["COUNTDOWN_MEMORY_CURVE_CYCLES"] = str(CYCLES)
        env["COUNTDOWN_MEMORY_CURVE_OUTPUT"] = str(output)
        print(f"[memory-curve] running {scale} events ...", flush=True)
        result = subprocess.run(
            [
                "flutter",
                "test",
                "--no-pub",
                "tool/benchmarks/memory_curve_benchmark_test.dart",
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
        row = json.loads(output.read_text(encoding="utf-8"))
        rows.append(row)
        print(
            f"[memory-curve] n={scale} firstHalf={row['firstHalfAvgMb']}MB "
            f"secondHalf={row['secondHalfAvgMb']}MB "
            f"sustainedDelta={row['sustainedDeltaMb']}MB "
            f"slope={row['linearSlopeMbPerCycle']}MB/cycle",
            flush=True,
        )
    payload = {
        "scales": SCALES,
        "cycles": CYCLES,
        "rows": rows,
        "note": "Host-process RSS curves; not device PSS. Each tier runs in a separate process.",
    }
    combined = out_dir / "memory_curve.json"
    combined.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    markdown = [
        "# Countdown Days 1k/10k/25k/50k Memory Curve",
        "",
        "| Events | RSS before | First half avg | Second half avg | Sustained delta | Linear slope/cycle | Search P95 | Sort P95 | Filter P95 |",
        "| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in rows:
        markdown.append(
            f"| {row['eventCount']} | {row['rssBeforeMb']} MB | "
            f"{row['firstHalfAvgMb']} MB | {row['secondHalfAvgMb']} MB | "
            f"{row['sustainedDeltaMb']} MB | {row['linearSlopeMbPerCycle']} MB | "
            f"{row['searchMsP95']} ms | {row['sortMsP95']} ms | "
            f"{row['filterMsP95']} ms |"
        )
    markdown.extend(
        [
            "",
            "执行方式：每个规模独立 `flutter test` 进程，避免 RSS 交叉污染。",
            "数据来源为 Linux 主机 `ProcessInfo.currentRss`，不是 Android/iOS 真机 PSS。",
            "`sustainedDelta` 为后半段平均值减前半段平均值；`linearSlope` 为全周期线性回归斜率。",
            "事件生命周期统计见每行 JSON 的 `eventLifecycle` / `controllerLifecycle` 字段。",
            "",
        ]
    )
    (out_dir / "memory_curve.md").write_text(
        "\n".join(markdown), encoding="utf-8"
    )
    print(f"[memory-curve] wrote {combined} and memory_curve.md", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())