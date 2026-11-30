import os
from pathlib import Path
import subprocess
import tempfile
import unittest

import ci_swift_cache as cache


class CacheTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        (self.root / "Sources").mkdir()
        (self.root / "Package.swift").write_text("manifest")
        self.a = self.root / "Sources/a.swift"
        self.b = self.root / "Sources/b.swift"
        self.a.write_text("unchanged")
        self.b.write_text("before")
        subprocess.run(["git", "add", "."], cwd=self.root, check=True)
        (self.root / ".build").mkdir()
        self.key = "a" * 64
        cache.snapshot(self.root, self.key)

    def test_only_identical_inputs_recover_old_timestamp(self):
        a_before = self.a.stat().st_mtime_ns
        b_before = self.b.stat().st_mtime_ns
        os.utime(self.a, ns=(a_before, a_before + 1000000))
        self.b.write_text("after")
        os.utime(self.b, ns=(b_before, b_before))
        cache.restore(self.root, self.key)
        self.assertEqual(self.a.stat().st_mtime_ns, a_before)
        self.assertNotEqual(self.b.stat().st_mtime_ns, b_before)
        self.assertEqual(self.b.read_text(), "after")
        self.assertTrue((self.root / ".build").exists())

    def test_manifest_changes_discard_cache(self):
        (self.root / "Package.swift").write_text("other manifest")
        cache.restore(self.root, self.key)
        self.assertFalse((self.root / ".build").exists())

    def test_new_source_discards_cache(self):
        (self.root / "Sources/c.swift").write_text("new")
        subprocess.run(["git", "add", "Sources/c.swift"], cwd=self.root, check=True)
        cache.restore(self.root, self.key)
        self.assertFalse((self.root / ".build").exists())

    def test_toolchain_change_discards_cache(self):
        cache.restore(self.root, "b" * 64)
        self.assertFalse((self.root / ".build").exists())


if __name__ == "__main__":
    unittest.main()
