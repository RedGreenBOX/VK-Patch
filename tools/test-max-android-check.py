import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("maxcheck", Path(__file__).with_name("max-android-check.py"))
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


class AndroidCheckTests(unittest.TestCase):
    def fixture(self, label):
        def runner(adb, serial, *args):
            replies = {
                ("devices",): "List of devices attached\nsecret-serial\tdevice\n",
                ("shell", "getprop", "ro.build.version.sdk"): "36\n",
                ("shell", "getprop", "ro.product.cpu.abilist"): "arm64-v8a,armeabi-v7a\n",
                ("shell", "pm", "path", "--user", "0", m.PACKAGE): "package:/data/app/private/base.apk\n",
                ("shell", "dumpsys", "package", m.PACKAGE): "  versionCode=6936 minSdk=26\n  versionName=26.42.0\n  private-data=secret\n",
            }
            return replies[args]
        return m.snapshot("adb", None, label, 0, runner=runner)

    def test_snapshot_does_not_disclose_raw_device_data(self):
        result = self.fixture("original")
        raw = json.dumps(result)
        self.assertNotIn("secret", raw)
        self.assertNotIn("/data/app/", raw)
        self.assertEqual(result["app"]["version_code"], "6936")
        self.assertEqual(len(result["cases"]), 10)
        self.assertTrue(all(v == "not_run" for v in result["cases"].values()))

    def test_manual_comparison_requires_baseline_and_completed_cases(self):
        a, b = self.fixture("original"), self.fixture("candidate")
        self.assertEqual(m.compare(a, b)["remaining"], 10)
        for key in m.CASES:
            a["cases"][key] = b["cases"][key] = "pass"
        self.assertEqual(m.compare(a, b)["conclusion"], "all_manual_cases_passed")
        b["cases"]["login"] = "fail"
        self.assertEqual(m.compare(a, b)["candidate_failures"], 1)
        self.assertEqual(m.compare(a, b)["conclusion"], "candidate_failure_observed")
        a["cases"]["login"] = "fail"
        self.assertEqual(m.compare(a, b)["conclusion"], "baseline_failure_observed")
        b["android_sdk"] = 35
        self.assertEqual(m.compare(a, b)["conclusion"], "different_environment_or_build")

    def test_rejects_ambiguous_device_or_version(self):
        with self.assertRaises(ValueError):
            m.choose_device("a device\nb device\n")
        with self.assertRaises(ValueError):
            m.choose_device("a unauthorized\n", "a")
        with self.assertRaises(ValueError):
            m.package_info("package:/base.apk\n", "versionCode=1\nversionCode=2\nversionName=1\n")
        with self.assertRaises(ValueError):
            m.package_info("", "versionCode=1\nversionName=1\n")

    def test_validate_saved_snapshot(self):
        data = self.fixture("candidate")
        with tempfile.TemporaryDirectory() as root:
            file = Path(root) / "snapshot.json"
            file.write_text(json.dumps(data))
            self.assertEqual(m.load_snapshot(file), data)
            data["cases"]["login"] = "unknown"
            file.write_text(json.dumps(data))
            with self.assertRaises(ValueError):
                m.load_snapshot(file)


if __name__ == "__main__":
    unittest.main()
