#!/usr/bin/env python3
"""Opt-in Android smoke test of an already installed 2GIS APK. No install or data reset."""
import argparse
import importlib.util
import json
import re
import sys
import time
from pathlib import Path

PACKAGE = "ru.dublgis.dgismobile"
MANUAL_CASES = ("map_render", "search", "place_card", "route_build", "navigation",
                "offline_map", "background_resume", "music_ui_absent")
LOG_LIMIT = 2000
# Reuse the existing bounded ADB runner and authorized-device selection.
spec = importlib.util.spec_from_file_location("adb_common", Path(__file__).with_name("max-android-check.py"))
common = importlib.util.module_from_spec(spec)
spec.loader.exec_module(common)

ENTRY = re.compile(r"^\s*(\d{9,12}(?:\.\d+)?)\s+(\d+)\s+(\d+)\s+([VDIWEFAS])\s+([^:]+):\s?(.*)$")
TARGET = re.compile(r"(?<![\w.])" + re.escape(PACKAGE) + r"(?::[A-Za-z0-9_.$-]+)?(?![\w.])")
ERRORS = {
    "class_not_found": re.compile(r"\b(?:ClassNotFoundException|NoClassDefFoundError)\b"),
    "verification": re.compile(r"\b(?:VerifyError|ClassFormatError|IncompatibleClassChangeError)\b"),
    "member_linkage": re.compile(r"\b(?:NoSuchMethodError|NoSuchFieldError|AbstractMethodError|IllegalAccessError)\b"),
    "jni_linkage": re.compile(r"\b(?:UnsatisfiedLinkError|JNI DETECTED ERROR|JNI ERROR)\b", re.I),
    "resource_not_found": re.compile(r"Resources\$NotFoundException|InflateException"),
    "native_crash": re.compile(r"Fatal signal\s+\d+|signal \d+ \((?:SIG[A-Z]+)\)|Abort message:"),
    "java_fatal": re.compile(r"FATAL EXCEPTION"),
}


def parse_entries(raw):
    entries = []
    for line in raw.splitlines():
        match = ENTRY.match(line)
        if match:
            stamp, pid, _, level, tag, body = match.groups()
            entries.append((float(stamp), int(pid), level, tag.strip(), body))
        elif line.strip() and not line.startswith("---------"):
            # Continuations can be relevant, but never invent attribution.
            if entries:
                stamp, pid, level, tag, previous = entries[-1]
                entries[-1] = (stamp, pid, level, tag, previous + "\n" + line)
            else:
                raise ValueError("Unexpected logcat format")
    return entries


def evidence(crash, events, start, end, observed_pids):
    crash_entries = parse_entries(crash)
    event_entries = parse_entries(events)
    current = [e for e in crash_entries if start <= e[0] <= end + 1]
    # Native tombstone writer PID differs from the crashed process. Bind
    # crash records to the exact package through explicit Process / >>> markers.
    target_pids = set(observed_pids)
    for _, pid, _, _, body in current:
        if TARGET.search(body) and re.search(r"Process:|>>>\s*|Cmdline:", body):
            target_pids.add(pid)
    counts = dict.fromkeys(ERRORS, 0)
    for _, pid, _, _, body in current:
        if pid in target_pids:
            for name, pattern in ERRORS.items():
                counts[name] += len(pattern.findall(body))
    anr = 0
    crash_events = 0
    for stamp, _, _, tag, body in event_entries:
        if start <= stamp <= end + 1 and TARGET.search(body):
            if tag == "am_anr":
                anr += 1
            elif tag == "am_crash":
                crash_events += 1
    # A saturated tail can conceal earlier records. Never report success.
    return {"errors": counts, "anr_events": anr, "crash_events": crash_events,
            "log_tail_saturated": len(crash_entries) >= LOG_LIMIT or len(event_entries) >= LOG_LIMIT}


def resolve_component(output):
    components = []
    for line in output.splitlines():
        item = line.strip()
        if re.fullmatch(re.escape(PACKAGE) + r"/[.A-Za-z0-9_$]+", item):
            components.append(item)
    if len(components) != 1:
        raise ValueError("Cannot resolve a unique 2GIS launcher activity")
    return components[0]


def pids(output):
    value = output.strip()
    if not value:
        return set()
    if not re.fullmatch(r"[1-9]\d*(?:\s+[1-9]\d*)*", value):
        raise ValueError("Unexpected pidof result")
    return {int(x) for x in value.split()}


def foreground(output):
    return any(TARGET.search(line) for line in output.splitlines()
               if re.search(r"\b(?:topResumedActivity|mResumedActivity|ResumedActivity)\s*[:=]", line))


def classify(launch_ok, samples, foreground_seen, log):
    if any(log["errors"].values()) or log["anr_events"] or log["crash_events"]:
        return "failure_evidence"
    if not launch_ok or not samples or not samples[-1]:
        return "launch_or_process_failure"
    if any(not sample for sample in samples) or len(set.union(*samples)) != 1:
        return "process_interrupted"
    if log["log_tail_saturated"] or not foreground_seen:
        return "incomplete"
    return "no_failure_observed"


def run(adb, serial, user, label, duration, runner=common.adb_call,
        clock=time.monotonic, sleep=time.sleep):
    if not 0 <= user <= 99999 or not 10 <= duration <= 120:
        raise ValueError("Invalid user or duration")
    chosen = common.choose_device(runner(adb, None, "devices"), serial)

    def call(*args):
        return runner(adb, chosen, *args)

    def epoch():
        value = call("shell", "date", "+%s").strip()
        if not re.fullmatch(r"\d{9,12}", value):
            raise ValueError("Device clock unavailable")
        return int(value)

    sdk = call("shell", "getprop", "ro.build.version.sdk").strip()
    abis = call("shell", "getprop", "ro.product.cpu.abilist").strip().split(",")
    if not re.fullmatch(r"\d{1,3}", sdk) or not abis or any(
            not re.fullmatch(r"[A-Za-z0-9_-]{1,40}", a) for a in abis):
        raise ValueError("Invalid device metadata")
    paths = call("shell", "pm", "path", "--user", str(user), PACKAGE)
    apk_count = sum(line.startswith("package:") for line in paths.splitlines())
    if not apk_count:
        raise ValueError("2GIS is not installed")
    dump = call("shell", "dumpsys", "package", PACKAGE)
    codes = set(re.findall(r"(?m)^\s*versionCode=(\d+)(?:\s|$)", dump))
    names = set(re.findall(r"(?m)^\s*versionName=([0-9][0-9A-Za-z._+-]{0,79})\s*$", dump))
    if len(codes) != 1 or len(names) != 1:
        raise ValueError("Ambiguous installed version")
    component = resolve_component(call("shell", "cmd", "package", "resolve-activity", "--brief",
        "--user", str(user), "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER",
        "-p", PACKAGE))
    # Fixed shell command: pidof exits nonzero when the process is absent.
    # No user input is interpolated into this command.
    def process():
        return pids(call("shell", "pidof " + PACKAGE + " || true"))

    before = process()
    start = epoch()
    launch = call("shell", "am", "start", "-W", "--user", str(user), "-n", component)
    launch_ok = bool(re.search(r"(?m)^Status:\s*ok\s*$", launch)) and "Error:" not in launch
    deadline = clock() + duration
    samples = []
    foreground_seen = False
    while True:
        samples.append(process())
        foreground_seen |= foreground(call("shell", "dumpsys", "activity", "activities"))
        left = deadline - clock()
        if left <= 0 or len(samples) >= 61:
            break
        sleep(min(2, left))
    end = epoch()
    if end < start:
        raise ValueError("Device clock moved backwards")
    crash = call("logcat", "-d", "-b", "crash", "-v", "epoch", "-t", str(LOG_LIMIT))
    events = call("logcat", "-d", "-b", "events", "-v", "epoch", "-t", str(LOG_LIMIT),
                  "am_anr:I", "am_crash:I", "*:S")
    log = evidence(crash, events, start, end, set.union(*samples))
    status = classify(launch_ok, samples, foreground_seen, log)
    return {
        "schema": 1, "label": label, "package": PACKAGE,
        "version_code": next(iter(codes)), "version_name": next(iter(names)),
        "apk_count": apk_count, "android_sdk": int(sdk), "abis": abis,
        "duration_requested_seconds": duration, "launch_ok": launch_ok,
        "already_running": bool(before), "foreground_seen": foreground_seen,
        "samples": len(samples), "samples_with_process": sum(bool(s) for s in samples),
        "distinct_main_pids": len(set.union(*samples)), "diagnostics": log,
        "conclusion": status, "manual_cases": dict.fromkeys(MANUAL_CASES, "not_run"),
        "limitation": "Observed launch only; not a cold-start guarantee. Logs may be incomplete, "
                      "caught exceptions and delayed failures may be missed. No navigation or map "
                      "behavior is verified. No raw logs, serials, APK paths or user data are exported."
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--serial")
    parser.add_argument("--user", type=int, default=0)
    parser.add_argument("--duration", type=int, default=30)
    parser.add_argument("--label", choices=("original", "candidate"), required=True)
    parser.add_argument("--launch", action="store_true", required=True,
                        help="Explicit consent to open the installed 2GIS app")
    args = parser.parse_args()
    try:
        report = run(args.adb, args.serial, args.user, args.label, args.duration)
        print(json.dumps(report, ensure_ascii=False, indent=2))
        return 0 if report["conclusion"] == "no_failure_observed" else 2
    except (ValueError, OSError) as exc:
        print("Error: " + str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
