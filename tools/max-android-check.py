#!/usr/bin/env python3
"""Read-only MAX Android smoke-test inventory and manual result comparison."""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

PACKAGE = "ru.oneme.app"
CASES = (
    "launch", "login", "send_message", "receive_message",
    "background_push", "voice_call", "video_call", "restart_session",
    "send_media", "share_location",
)
STATES = {"pass", "fail", "not_run"}
MAX_JSON = 64 * 1024


def adb_call(adb, serial, *args):
    command = [adb] + (["-s", serial] if serial else []) + list(args)
    try:
        result = subprocess.run(command, capture_output=True, text=True,
                                encoding="utf-8", errors="replace", timeout=30,
                                check=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ValueError("ADB unavailable or timed out") from exc
    if result.returncode:
        # Never reproduce arbitrary device output in a shared report.
        raise ValueError("ADB command failed: " + args[0])
    return result.stdout


def choose_device(output, requested=None):
    devices = {}
    for line in output.splitlines():
        fields = line.split()
        if len(fields) >= 2 and fields[1] in {"device", "offline", "unauthorized", "recovery", "sideload", "bootloader"}:
            if fields[0] in devices:
                raise ValueError("Duplicate ADB device")
            devices[fields[0]] = fields[1]
    if requested:
        if devices.get(requested) != "device":
            raise ValueError("Selected device is not authorized and online")
        return requested
    online = [serial for serial, state in devices.items() if state == "device"]
    if len(online) != 1:
        raise ValueError("Connect exactly one authorized device or choose --serial")
    return online[0]


def package_info(paths, dump):
    entries = [line for line in paths.splitlines() if line.startswith("package:")]
    if not entries:
        raise ValueError("MAX not installed for the selected Android user")
    codes = set(re.findall(r"(?m)^\s*versionCode=(\d+)(?:\s|$)", dump))
    names = set(re.findall(r"(?m)^\s*versionName=([0-9][0-9A-Za-z._+-]{0,79})\s*$", dump))
    if len(codes) != 1 or len(names) != 1:
        raise ValueError("Installed MAX version could not be determined unambiguously")
    return {"package": PACKAGE, "version_code": next(iter(codes)),
            "version_name": next(iter(names)), "apk_count": len(entries)}


def snapshot(adb, serial, label, user, runner=adb_call):
    chosen = choose_device(runner(adb, None, "devices"), serial)
    sdk = runner(adb, chosen, "shell", "getprop", "ro.build.version.sdk").strip()
    abis = runner(adb, chosen, "shell", "getprop", "ro.product.cpu.abilist").strip().split(",")
    if not re.fullmatch(r"[0-9]{1,3}", sdk) or not abis or any(
            not re.fullmatch(r"[a-zA-Z0-9_-]{1,40}", abi) for abi in abis):
        raise ValueError("Invalid Android environment metadata")
    paths = runner(adb, chosen, "shell", "pm", "path", "--user", str(user), PACKAGE)
    dump = runner(adb, chosen, "shell", "dumpsys", "package", PACKAGE)
    return {
        "schema": 1, "label": label, "android_sdk": int(sdk), "abis": abis,
        "app": package_info(paths, dump),
        "cases": {case: "not_run" for case in CASES},
        "note": "Set case statuses manually after testing. No runtime tests are executed by this tool.",
    }


def load_snapshot(path):
    with open(path, "rb") as stream:
        raw = stream.read(MAX_JSON + 1)
    if len(raw) > MAX_JSON:
        raise ValueError("Snapshot exceeds size limit")
    data = json.loads(raw)
    if not isinstance(data, dict) or data.get("schema") != 1:
        raise ValueError("Unknown snapshot schema")
    if data.get("label") not in {"original", "candidate"}:
        raise ValueError("Invalid snapshot label")
    app, cases = data.get("app"), data.get("cases")
    if not isinstance(app, dict) or app.get("package") != PACKAGE:
        raise ValueError("Snapshot is not MAX")
    if not isinstance(app.get("version_code"), str) or not re.fullmatch(r"[0-9]+", app["version_code"]):
        raise ValueError("Invalid version code")
    if not isinstance(app.get("version_name"), str) or not re.fullmatch(r"[0-9][0-9A-Za-z._+-]{0,79}", app["version_name"]):
        raise ValueError("Invalid version name")
    if type(data.get("android_sdk")) is not int or not 1 <= data["android_sdk"] <= 999:
        raise ValueError("Invalid Android SDK")
    if not isinstance(data.get("abis"), list) or not data["abis"] or not all(
            isinstance(abi, str) and re.fullmatch(r"[a-zA-Z0-9_-]{1,40}", abi) for abi in data["abis"]):
        raise ValueError("Invalid ABI list")
    if type(app.get("apk_count")) is not int or not 1 <= app["apk_count"] <= 1000:
        raise ValueError("Invalid APK count")
    if not isinstance(cases, dict) or set(cases) != set(CASES) or not all(
            isinstance(state, str) and state in STATES for state in cases.values()):
        raise ValueError("Invalid or incomplete case map")
    return data


def compare(original, candidate):
    if original["label"] != "original" or candidate["label"] != "candidate":
        raise ValueError("Expected original snapshot, then candidate snapshot")
    environment_match = all(original[key] == candidate[key] for key in ("android_sdk", "abis"))
    version_match = all(original["app"][key] == candidate["app"][key]
                        for key in ("version_code", "version_name", "apk_count"))
    rows = []
    for case in CASES:
        a, b = original["cases"][case], candidate["cases"][case]
        if "not_run" in (a, b):
            status = "not_run"
        elif a == "pass" and b == "fail":
            status = "candidate_failure"
        elif a == b == "pass":
            status = "both_pass"
        else:
            status = "baseline_failure"
        rows.append({"case": case, "original": a, "candidate": b, "status": status})
    done = sum(row["status"] != "not_run" for row in rows)
    candidate_failures = sum(row["status"] == "candidate_failure" for row in rows)
    baseline_failures = sum(row["status"] == "baseline_failure" for row in rows)
    if not environment_match or not version_match:
        conclusion = "different_environment_or_build"
    elif candidate_failures:
        conclusion = "candidate_failure_observed"
    elif baseline_failures:
        conclusion = "baseline_failure_observed"
    elif done != len(rows):
        conclusion = "incomplete"
    else:
        conclusion = "all_manual_cases_passed"
    return {
        "schema": 1, "environment_match": environment_match,
        "version_match": version_match, "total": len(rows), "completed": done,
        "remaining": len(rows) - done, "candidate_failures": candidate_failures,
        "baseline_failures": baseline_failures, "conclusion": conclusion, "cases": rows,
        "limitation": "Manual observations only. Matching SDK/ABIs does not prove identical devices or networks; no server or security checks are bypassed.",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    capture = sub.add_parser("snapshot")
    capture.add_argument("--adb", default="adb")
    capture.add_argument("--serial")
    capture.add_argument("--user", type=int, default=0)
    capture.add_argument("--label", choices=("original", "candidate"), required=True)
    review = sub.add_parser("compare")
    review.add_argument("original", type=Path)
    review.add_argument("candidate", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "snapshot":
            if not 0 <= args.user <= 99999:
                raise ValueError("Invalid Android user")
            report = snapshot(args.adb, args.serial, args.label, args.user)
        else:
            report = compare(load_snapshot(args.original), load_snapshot(args.candidate))
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0 if args.command == "snapshot" or report["conclusion"] == "all_manual_cases_passed" else 2
    except (ValueError, OSError) as exc:
        print("Error: " + str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
