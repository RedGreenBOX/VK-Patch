#!/usr/bin/env python3
"""Read-only inventory of ARM64 native feature keys and candidate ADRP/ADD xrefs.

No instruction is modified, and candidates are never accepted as patch rules.
"""
import argparse
import hashlib
import json
import struct
import zipfile

LIB = "lib/arm64-v8a/libv4android.so"
LIMIT = 768 * 1024 * 1024
KEYS = (
    "features/sber_assistant/available",
    "features/sber_assistant/available_in_nav",
    "features/self_promo/enabled",
    "features/ads_ecom/enabled",
    "features/map/markers/ads_marker_coloring_enabled",
    "features/map/ads_on_viewport_edge_enabled",
    "features/discounts_promo_banner/enabled",
    "features/sidebar_zvuk/enabled",
    "features/zvuk/enabled",
    "features/zvuk/miniPlayerPromo/enabled",
    "features/ads_stories/card_result/enabled",
)

def loads(data):
    if len(data) < 64 or data[:7] != b"\x7fELF\x02\x01\x01":
        raise ValueError("expected little-endian ELF64")
    if struct.unpack_from("<H", data, 18)[0] != 183:
        raise ValueError("expected AArch64")
    offset = struct.unpack_from("<Q", data, 32)[0]
    size, count = struct.unpack_from("<HH", data, 54)
    if size != 56 or not 1 <= count <= 4096 or offset + size * count > len(data):
        raise ValueError("invalid program headers")
    result = []
    for i in range(count):
        kind, flags, pos, va, _, length, memory, _ = struct.unpack_from(
            "<IIQQQQQQ", data, offset + i * size)
        if kind != 1:
            continue
        if pos + length > len(data) or length > memory:
            raise ValueError("invalid PT_LOAD")
        result.append((flags, pos, va, length))
    if not result:
        raise ValueError("missing PT_LOAD")
    return result

def inspect(data):
    segments = loads(data)
    result = {key: {"anchors": [], "candidates": []} for key in KEYS}
    pages = {}
    for key in KEYS:
        needle = key.encode() + b"\0"
        for flags, pos, va, length in segments:
            if flags & 1 or not flags & 4:
                continue
            start = pos
            while True:
                found = data.find(needle, start, pos + length)
                if found < 0:
                    break
                start = found + len(needle)
                target = va + found - pos
                result[key]["anchors"].append(hex(found))
                pages.setdefault(target & ~4095, {}).setdefault(target, []).append(key)
    if pages:
        for flags, pos, va, length in segments:
            if not flags & 1 or pos % 4 != va % 4:
                continue
            first = (-va) % 4
            end = length - length % 4
            for relative in range(first, end - 3, 4):
                at = pos + relative
                word = struct.unpack_from("<I", data, at)[0]
                if word & 0x9f000000 != 0x90000000:
                    continue
                imm = ((word >> 29) & 3) | (((word >> 5) & 0x7ffff) << 2)
                if imm & 0x100000:
                    imm -= 0x200000
                page = ((va + relative) & ~4095) + (imm << 12)
                if page not in pages:
                    continue
                register = word & 31
                if register == 31:
                    continue
                for step in range(4, min(32, length - relative - 4) + 1, 4):
                    add = struct.unpack_from("<I", data, at + step)[0]
                    if add & 0xffc00000 != 0x91000000 or (add >> 5) & 31 != register:
                        continue
                    target = page + ((add >> 10) & 4095)
                    for key in pages[page].get(target, []):
                        result[key]["candidates"].append({"adrp": hex(at), "add": hex(at + step)})
    return {"sha256": hashlib.sha256(data).hexdigest(),
            "found": sum(bool(v["anchors"]) for v in result.values()),
            "total": len(KEYS), "features": result,
            "note": "Candidate references only; no control-flow or compatibility proof."}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk")
    args = parser.parse_args()
    with zipfile.ZipFile(args.apk) as archive:
        matches = [i for i in archive.infolist() if i.filename == LIB]
        if len(matches) != 1 or not 0 < matches[0].file_size <= LIMIT:
            raise ValueError("missing, duplicate or oversized native library")
        with archive.open(matches[0]) as source:
            data = source.read(LIMIT + 1)
        if len(data) != matches[0].file_size:
            raise ValueError("native library size mismatch")
    print(json.dumps(inspect(data), indent=2))

if __name__ == "__main__":
    main()
