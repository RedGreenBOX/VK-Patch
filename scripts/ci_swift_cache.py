#!/usr/bin/env python3
"""CI-only SwiftPM incremental cache, scoped to the same compiler/SDK/path.

Git checkout changes mtimes even when content is identical. Restore timestamps
only for byte-identical tracked compiler inputs from a successful cached build.
Only additive Swift sources inside existing targets can retain intermediates.
CI always replans the build graph; removed/renamed files or package changes
still require a cold build.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import stat
import subprocess
import time

SCHEMA = 1
MANIFEST = "vkpatch-ci-inputs.json"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def command(*args):
    return subprocess.check_output(args, stderr=subprocess.STDOUT).decode().strip()


def toolchain():
    parts = [str(SCHEMA), str(Path.cwd().resolve()), platform.system(),
             platform.machine(), platform.release(), os.environ.get("ImageOS", ""),
             os.environ.get("ImageVersion", ""), str(Path(shutil.which("swift")).resolve()),
             command("swift", "--version"), command("swiftc", "-print-target-info"),
             digest(Path(__file__))]
    if platform.system() == "Darwin":
        parts += [command("xcode-select", "-p"), command("xcodebuild", "-version"),
                  command("xcrun", "--sdk", "macosx", "--show-sdk-build-version")]
    return hashlib.sha256("\n".join(parts).encode()).hexdigest()


def inputs(root):
    listing = subprocess.check_output(
        ["git", "ls-files", "-z", "--", "Package.swift", "Package.resolved", "Sources", "Tests"],
        cwd=root)
    result = {}
    for entry in listing.split(b"\0"):
        if not entry:
            continue
        name = os.fsdecode(entry)
        path = root / name
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode):
            raise ValueError("Non-regular compiler input: " + name)
        result[name] = {"sha256": digest(path), "mtime_ns": info.st_mtime_ns}
    if "Package.swift" not in result:
        raise ValueError("Missing Package.swift")
    return result


def discard(root, reason):
    build = root / ".build"
    if build.is_symlink():
        raise ValueError("Unexpected symlink at .build")
    if build.exists():
        shutil.rmtree(build)
    print("Cold SwiftPM build: " + reason)


def restore(root, key):
    build = root / ".build"
    if build.is_symlink():
        raise ValueError("Unexpected symlink at .build")
    if not build.exists():
        print("Cold SwiftPM build: no cache")
        return
    try:
        record = json.loads((build / MANIFEST).read_text())
        previous = record["inputs"]
        current = inputs(root)
        if record["schema"] != SCHEMA or record["toolchain"] != key:
            raise ValueError("compiler/SDK mismatch")
        removed = set(previous) - set(current)
        added = set(current) - set(previous)
        def existing_target(name):
            parts = Path(name).parts
            return len(parts) >= 3 and parts[0] in ("Sources", "Tests") and any(
                Path(old).parts[:2] == parts[:2] for old in previous)
        if removed or any(not name.endswith(".swift") or not existing_target(name) for name in added):
            raise ValueError("incompatible compiler input list changed")
        for name in set(previous) & set(current):
            old = previous[name]
            stamp = old["mtime_ns"]
            if not isinstance(stamp, int) or stamp <= 0 or stamp > time.time_ns():
                raise ValueError("invalid input timestamp")
            if name in ("Package.swift", "Package.resolved") and old["sha256"] != current[name]["sha256"]:
                raise ValueError("package manifest changed")
    except (OSError, ValueError, TypeError, KeyError) as error:
        discard(root, str(error))
        return
    identical = 0
    for name, now in current.items():
        if name not in previous:
            continue
        old = previous[name]
        path = root / name
        if now["sha256"] == old["sha256"]:
            os.utime(path, ns=(path.stat().st_atime_ns, old["mtime_ns"]))
            identical += 1
        elif now["mtime_ns"] == old["mtime_ns"]:
            # Force changed bytes to be noticed even on a timestamp collision.
            os.utime(path, ns=(path.stat().st_atime_ns, max(time.time_ns(), old["mtime_ns"] + 1)))
    print(f"SwiftPM cache: {identical}/{len(current)} byte-identical inputs; "
          f"{len(current)-identical} changed/new ({len(added)} added). Build and tests still run.")


def snapshot(root, key):
    build = root / ".build"
    if build.is_symlink() or not build.is_dir():
        raise ValueError("Missing regular SwiftPM build directory")
    record = {"schema": SCHEMA, "toolchain": key, "inputs": inputs(root)}
    target = build / MANIFEST
    tmp = target.with_suffix(".tmp")
    tmp.write_text(json.dumps(record, sort_keys=True))
    tmp.replace(target)
    print(f"Recorded {len(record['inputs'])} successful-build input fingerprints")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["key", "restore", "snapshot"])
    parser.add_argument("--key")
    args = parser.parse_args()
    if args.action == "key":
        print(toolchain())
    else:
        if not args.key or len(args.key) != 64:
            parser.error("--key must be a toolchain SHA-256")
        (restore if args.action == "restore" else snapshot)(Path.cwd(), args.key)


if __name__ == "__main__":
    main()
