"""Stage the transitive ELF dependencies, never copy host or NDK system stubs."""
from pathlib import Path
import re
import shutil
import subprocess
import sys

stage, sdk, ndk = (Path(arg).resolve(strict=True) for arg in sys.argv[1:])
readelf = ndk / "bin/llvm-readelf"
sysroot = ndk / "sysroot/usr/lib/aarch64-linux-android"
runtime = sdk / "swift-resources/usr/lib/swift-aarch64/android"
search = [
    runtime / "aarch64", runtime,
    sdk / "ndk-sysroot/usr/lib/swift/android/aarch64",
    sdk / "ndk-sysroot/usr/lib/swift/android",
    sysroot,
]
# Public libraries available at the selected minimum API are provided by Android.
system = {p.name for p in (sysroot / "28").glob("*.so")}
system.update({"libc.so", "libm.so", "libdl.so", "liblog.so", "libz.so", "libandroid.so"})
system.discard("libc++_shared.so")

def output(*args):
    return subprocess.check_output([str(readelf), *map(str, args)], text=True)

pending = list(stage.glob("*.so"))
seen = set()
while pending:
    lib = pending.pop()
    if lib.name in seen:
        continue
    seen.add(lib.name)
    header = output("-h", lib)
    if not re.search(r"Machine:\s+AArch64", header):
        raise SystemExit(f"Wrong ELF architecture: {lib}")
    for dependency in re.findall(r"\(NEEDED\).*?\[([^\]]+)\]", output("-d", lib)):
        if dependency in system:
            continue
        if not re.fullmatch(r"[A-Za-z0-9_.+-]+\.so", dependency):
            raise SystemExit(f"Unsupported dependency: {dependency}")
        dest = stage / dependency
        if not dest.is_file():
            source = next((p / dependency for p in search if (p / dependency).is_file()), None)
            if source is None:
                raise SystemExit(f"Missing target runtime library: {dependency}, needed by {lib.name}")
            shutil.copyfile(source, dest)
        pending.append(dest)
print("ARM64 libraries:", ", ".join(sorted(seen)))
