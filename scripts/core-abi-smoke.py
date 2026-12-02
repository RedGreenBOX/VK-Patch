"""Exercise the actual shared library through the public C ABI."""
import ctypes
import json
import os
from pathlib import Path
import sys

library = Path(sys.argv[1]).resolve(strict=True)
dll_dirs = []
if os.name == "nt":
    for directory in [library.parent, *map(Path, os.environ.get("PATH", "").split(os.pathsep))]:
        if directory.is_absolute() and directory.is_dir():
            dll_dirs.append(os.add_dll_directory(str(directory)))
core = ctypes.CDLL(str(library))
core.vkpatch_core_api_version.restype = ctypes.c_int32
assert core.vkpatch_core_api_version() == 1
core.vkpatch_core_execute.argtypes = [ctypes.c_char_p, ctypes.c_void_p, ctypes.c_void_p]
core.vkpatch_core_execute.restype = ctypes.c_void_p
core.vkpatch_core_free.argtypes = [ctypes.c_void_p]
core.vkpatch_core_free.restype = None

def execute(request):
    ptr = core.vkpatch_core_execute(json.dumps(request).encode(), None, None)
    if not ptr:
        raise RuntimeError("Core returned NULL")
    try:
        return json.loads(ctypes.string_at(ptr).decode("utf-8"))
    finally:
        core.vkpatch_core_free(ptr)

profiles = execute({"version": 1, "operation": "profiles"})
assert profiles["ok"] and profiles["profiles"]
invalid = execute({"version": 99, "operation": "profiles"})
assert not invalid["ok"] and invalid["error"]
print("Core ABI smoke test passed")
