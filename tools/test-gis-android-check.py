import importlib.util
import json
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("gischeck", Path(__file__).with_name("gis-android-check.py"))
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


class GISAndroidCheckTests(unittest.TestCase):
    def test_crash_attribution_and_old_entries(self):
        crash = (
            "1700000000.100 10 10 E AndroidRuntime: FATAL EXCEPTION: main\n"
            "1700000000.200 10 10 E AndroidRuntime: Process: ru.dublgis.dgismobile, PID: 10\n"
            "1700000000.300 10 10 E AndroidRuntime: java.lang.NoClassDefFoundError: private-data\n"
            "1700000001.100 11 11 E AndroidRuntime: java.lang.VerifyError: unrelated\n"
            "1699999990.100 10 10 E AndroidRuntime: java.lang.NoSuchFieldError: old\n"
        )
        events = "1700000001.100 100 100 I am_anr: [0,10,ru.dublgis.dgismobile,secret]\n"
        result = m.evidence(crash, events, 1700000000, 1700000002, set())
        self.assertEqual(result["errors"]["class_not_found"], 1)
        self.assertEqual(result["errors"]["verification"], 0)
        self.assertEqual(result["errors"]["member_linkage"], 0)
        self.assertEqual(result["anr_events"], 1)
        self.assertNotIn("private-data", json.dumps(result))
        self.assertEqual(m.classify(True, [{10}], True, result), "failure_evidence")

    def test_process_interruptions_and_incomplete_logs(self):
        clean = m.evidence("", "", 1700000000, 1700000001, {10})
        self.assertEqual(m.classify(True, [{10},{10}], True, clean), "no_failure_observed")
        self.assertEqual(m.classify(True, [{10},{11}], True, clean), "process_interrupted")
        self.assertEqual(m.classify(True, [{10},set()], True, clean), "launch_or_process_failure")
        self.assertEqual(m.classify(True, [{10}], False, clean), "incomplete")
        clean["log_tail_saturated"] = True
        self.assertEqual(m.classify(True, [{10}], True, clean), "incomplete")

    def test_mocked_launch_and_privacy(self):
        now = [0]
        def runner(adb, serial, *args):
            if args[0] == "logcat":
                return ""
            replies = {
                ("devices",): "secret-serial device\n",
                ("shell","getprop","ro.build.version.sdk"): "36\n",
                ("shell","getprop","ro.product.cpu.abilist"): "arm64-v8a\n",
                ("shell","pm","path","--user","0",m.PACKAGE): "package:/data/app/secret/base.apk\n",
                ("shell","dumpsys","package",m.PACKAGE): "versionCode=282010641 minSdk=28\nversionName=7.32.0\n",
                ("shell","cmd","package","resolve-activity","--brief","--user","0","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER","-p",m.PACKAGE): m.PACKAGE+"/.MainActivity\n",
                ("shell","am","start","-W","--user","0","-n",m.PACKAGE+"/.MainActivity"): "Status: ok\n",
                ("shell","pidof "+m.PACKAGE+" || true"): "100\n",
                ("shell","dumpsys","activity","activities"): "topResumedActivity=ActivityRecord{ "+m.PACKAGE+"/.MainActivity }\n",
                ("shell","date","+%s"): str(1700000000+now[0])+"\n",
            }
            return replies[args]
        def sleep(seconds):
            now[0] += int(seconds)
        report = m.run("adb",None,0,"candidate",10,runner=runner,clock=lambda:now[0],sleep=sleep)
        self.assertEqual(report["conclusion"],"no_failure_observed")
        self.assertEqual(report["samples"],6)
        self.assertTrue(all(v=="not_run" for v in report["manual_cases"].values()))
        self.assertNotIn("secret",json.dumps(report))
        self.assertNotIn("/data/app/",json.dumps(report))

    def test_invalid_component(self):
        with self.assertRaises(ValueError):
            m.resolve_component("other.app/.Main\n")
        with self.assertRaises(ValueError):
            m.pids("unrecognized")


if __name__ == "__main__":
    unittest.main()
