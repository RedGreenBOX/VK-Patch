#!/usr/bin/env python3
"""Measure SwiftPM builds and full tests without altering the normal cache."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import tempfile
import time


def run(root, scratch, name, log_dir):
    log = log_dir / (name + ".log")
    command = ["swift", "test", "--disable-build-manifest-caching", "--scratch-path", str(scratch)]
    start = time.monotonic()
    with log.open("w", encoding="utf-8") as output:
        result = subprocess.run(command, cwd=root, stdout=output, stderr=subprocess.STDOUT)
    elapsed = time.monotonic() - start
    content = log.read_text(encoding="utf-8", errors="replace")
    builds = re.findall(r"Build complete!\s*\(([\d.]+)\s*(?:secs?|s)\)", content)
    tests = re.findall(r"Executed (\d+) tests?, with (\d+) failures?[^\n]*? in ([\d.]+)\s*\(", content)
    aggregate = max(tests, key=lambda row: int(row[0]), default=None)
    record = {"name": name, "wall_seconds": round(elapsed, 3), "exit_code": result.returncode,
              "build_seconds": float(builds[-1]) if builds else None,
              "tests": int(aggregate[0]) if aggregate else None,
              "failures": int(aggregate[1]) if aggregate else None,
              "test_seconds": float(aggregate[2]) if aggregate else None,
              "log": log.name}
    print(json.dumps(record, ensure_ascii=False), flush=True)
    if result.returncode:
        print("\n".join(content.splitlines()[-60:]), flush=True)
    return record


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--output", type=Path, default=Path("diagnostics/swift-benchmark"))
    parser.add_argument("--warm-only", action="store_true", help="Use the existing normal .build cache")
    args = parser.parse_args()
    root = args.project.resolve()
    if not (root / "Package.swift").is_file():
        parser.error("Package.swift not found")
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    if args.warm_only:
        scratch = root / ".build"
        if not scratch.is_dir():
            parser.error("--warm-only requires an existing .build directory")
        rows.append(run(root, scratch, "warm", out))
    else:
        # Same scratch path for both passes; never destroy a developer cache.
        with tempfile.TemporaryDirectory(prefix="vkpatch-bench-") as temp:
            scratch = Path(temp) / "build"
            rows.append(run(root, scratch, "cold", out))
            if rows[-1]["exit_code"] == 0:
                rows.append(run(root, scratch, "warm", out))
    summary = {"runs": rows}
    if len(rows) == 2 and rows[1]["exit_code"] == 0:
        summary["speedup"] = round(rows[0]["wall_seconds"] / max(rows[1]["wall_seconds"], 0.001), 3)
    (out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    if any(row["exit_code"] for row in rows):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
