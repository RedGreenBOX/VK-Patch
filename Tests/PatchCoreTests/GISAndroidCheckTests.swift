import Foundation
import XCTest
@testable import PatchCore

final class GISAndroidCheckTests: XCTestCase {
    func testDevicesAndPIDs() throws {
        let devices = try GISAndroidCheck.devices(adb: "/adb") { _, _ in
            "List of devices attached\nemulator-5554 device\nother unauthorized\n"
        }
        XCTAssertEqual(devices.map(\.id), ["emulator-5554"])
        XCTAssertThrowsError(try GISAndroidCheck.devices(adb: "/adb") { _, _ in "-bad device\n" })
        XCTAssertEqual(try GISAndroidCheck.parsePIDs("12 13"), [12,13])
        XCTAssertTrue(try GISAndroidCheck.parsePIDs("").isEmpty)
        XCTAssertThrowsError(try GISAndroidCheck.parsePIDs("not a pid"))
        XCTAssertTrue(GISAndroidCheck.foreground("topResumedActivity=ActivityRecord{ ru.dublgis.dgismobile/.Main }"))
        XCTAssertFalse(GISAndroidCheck.foreground("topResumedActivity=ActivityRecord{ ru.dublgis.dgismobile.other/.Main }"))
    }

    func testCrashAttributionAndProcessState() throws {
        let crash = """
        1700000000.100 10 10 E AndroidRuntime: Process: ru.dublgis.dgismobile, PID: 10
        1700000000.200 10 10 E AndroidRuntime: java.lang.NoClassDefFoundError: secret
        1700000000.300 11 11 E AndroidRuntime: java.lang.VerifyError: unrelated
        1699999990.000 10 10 E AndroidRuntime: java.lang.NoSuchFieldError: old
        """
        let events = "1700000001.100 20 20 I am_anr: [0,10,ru.dublgis.dgismobile,secret]"
        let e = try GISAndroidCheck.evidence(crash: crash, events: events, start: 1700000000, end: 1700000002, pids: [])
        XCTAssertEqual(e.errors["class_not_found"], 1)
        XCTAssertEqual(e.errors["verification"], 0)
        XCTAssertEqual(e.errors["member_linkage"], 0)
        XCTAssertEqual(e.anr, 1)
        XCTAssertEqual(GISAndroidCheck.conclusion(launch: true, samples: [[10]], foreground: true, evidence: e), "failure_evidence")
        let clean = try GISAndroidCheck.evidence(crash: "", events: "", start: 1700000000, end: 1700000002, pids: [])
        XCTAssertEqual(GISAndroidCheck.conclusion(launch: true, samples: [[10],[10]], foreground: true, evidence: clean), "no_failure_observed")
        XCTAssertEqual(GISAndroidCheck.conclusion(launch: true, samples: [[10],[11]], foreground: true, evidence: clean), "process_interrupted")
        XCTAssertEqual(GISAndroidCheck.conclusion(launch: true, samples: [[10]], foreground: false, evidence: clean), "incomplete")
        XCTAssertThrowsError(try GISAndroidCheck.evidence(crash: "unexpected", events: "", start: 0, end: 1, pids: []))
    }

    func testOtherProfilesAndInstallArguments() throws {
        for profile in ApplicationProfile.allCases {
            XCTAssertTrue(GISAndroidCheck.foreground("topResumedActivity=ActivityRecord{ " + profile.rawValue + "/.Main }", profile: profile))
            XCTAssertFalse(GISAndroidCheck.foreground("topResumedActivity=ActivityRecord{ " + profile.rawValue + ".other/.Main }", profile: profile))
            let crash = "1700000000.100 10 10 E AndroidRuntime: Process: " + profile.rawValue + ", PID: 10\n1700000000.200 10 10 E AndroidRuntime: java.lang.VerifyError: secret"
            let evidence = try GISAndroidCheck.evidence(crash: crash, events: "", start: 1700000000, end: 1700000001, pids: [], profile: profile)
            XCTAssertEqual(evidence.errors["verification"],1)
        }
        XCTAssertEqual(AndroidAPKInstall.arguments(serial:"device",path:"/tmp/file name.apk"),
            ["-s","device","install","-r","--user","0","/tmp/file name.apk"])
        let identity = APKIdentity(package: ApplicationProfile.gis.rawValue, versionName:"7", versionCode:"1", isSplit:false)
        let valid = APKInspector.ManifestDetails(identity:identity,splitName:nil,isFeatureSplit:false,dependsOnSplit:false,versionCodeMajor:0)
        XCTAssertNoThrow(try AndroidAPKInstall.validate(valid,profile:.gis))
        XCTAssertThrowsError(try AndroidAPKInstall.validate(valid,profile:.vk))
        let split = APKInspector.ManifestDetails(identity:identity,splitName:nil,isFeatureSplit:false,dependsOnSplit:true,versionCodeMajor:0)
        XCTAssertThrowsError(try AndroidAPKInstall.validate(split,profile:.gis))
    }

    func testPerformanceParsing() {
        let package = GISAndroidCheck.package
        XCTAssertEqual(AndroidPerformanceParser.launch("Status: ok\nTotalTime: 923\nWaitTime: 1050\n",field:"TotalTime"),923)
        XCTAssertNil(AndroidPerformanceParser.launch("TotalTime: 0\n",field:"TotalTime"))
        XCTAssertNil(AndroidPerformanceParser.launch("TotalTime: 1\nTotalTime: 2",field:"TotalTime"))
        let memory = "** MEMINFO in pid 100 [" + package + "] **\n TOTAL PSS: 12345 TOTAL RSS: 45678\n"
        XCTAssertEqual(AndroidPerformanceParser.pss(memory,pid:100,package:package),12345)
        XCTAssertNil(AndroidPerformanceParser.pss(memory,pid:101,package:package))
        let cpu = "  142.5% 100/" + package + ": 120% user + 22% kernel\n"
        XCTAssertEqual(AndroidPerformanceParser.cpu(cpu,pid:100,package:package),142.5)
        XCTAssertNil(AndroidPerformanceParser.cpu(cpu,pid:101,package:package))
    }

    func testMockedRun() throws {
        final class Clock: @unchecked Sendable { var time: Double = 0; var background = false }
        let clock = Clock()
        let runner: GISAndroidCheck.Runner = { _, args in
            if args == ["devices"] { return "secret-device device\n" }
            switch Array(args.dropFirst(2)) {
            case ["shell","getprop","ro.build.version.sdk"]: return "36\n"
            case ["shell","getprop","ro.product.cpu.abilist"]: return "arm64-v8a\n"
            case ["shell","pm","path","--user","0",GISAndroidCheck.package]: return "package:/data/app/secret/base.apk\n"
            case ["shell","dumpsys","package",GISAndroidCheck.package]: return "versionCode=282010641 minSdk=28\nversionName=7.32.0\n"
            case ["shell","date","+%s"]: return String(1700000000+Int(clock.time))
            case ["shell","pidof " + GISAndroidCheck.package + " || true"]: return "100\n"
            case ["shell","dumpsys","activity","activities"]:
                return clock.background ? "topResumedActivity=ActivityRecord{ launcher/.Main }\n" : "topResumedActivity=ActivityRecord{ ru.dublgis.dgismobile/.Main }\n"
            case ["shell","dumpsys","meminfo","100"]: return "** MEMINFO in pid 100 [ru.dublgis.dgismobile] **\n TOTAL PSS: 12345 TOTAL RSS: 45678\n"
            case ["shell","dumpsys","cpuinfo"]: return "  15.5% 100/ru.dublgis.dgismobile: 10% user + 5.5% kernel\n"
            case ["shell","input","keyevent","KEYCODE_HOME"]: clock.background = true; return ""
            default:
                if args.contains("resolve-activity") { return GISAndroidCheck.package + "/.Main\n" }
                if args.contains("start") { clock.background = false; return "Status: ok\nTotalTime: 500\nWaitTime: 600\n" }
                if args.contains("logcat") { return "" }
                throw PatchError("Unexpected mock call")
            }
        }
        let report = try GISAndroidCheck.run(adb: "/adb", serial: "secret-device", label: "candidate", seconds: 10,
            runner: runner, now: { clock.time }, pause: { clock.time += $0 })
        XCTAssertEqual(report.conclusion, "no_failure_observed")
        XCTAssertEqual(report.samples, 6)
        XCTAssertEqual(report.manualCases.count, 8)
        let json = String(decoding: try JSONEncoder().encode(report), as: UTF8.self)
        XCTAssertFalse(json.contains("secret"))
        XCTAssertFalse(json.contains("/data/app/"))
        let original = try GISAndroidCheck.run(adb: "/adb", serial: "secret-device", label: "original", seconds: 10,
            runner: runner, now: { clock.time }, pause: { clock.time += $0 })
        let comparison = try AndroidRunComparison.compare(original: original,candidate: report)
        XCTAssertTrue(comparison.comparableConditions)
        XCTAssertTrue(comparison.errorDeltas.values.allSatisfy { $0 == 0 })
        XCTAssertThrowsError(try AndroidRunComparison.compare(original:report,candidate:original))
        let measured = try GISAndroidCheck.run(adb:"/adb",serial:"secret-device",label:"candidate",seconds:10,
            measurePerformance:true,exerciseLifecycle:true,runner:runner,now:{ clock.time },pause:{ clock.time += $0 })
        XCTAssertEqual(measured.performance?.launchTotalMilliseconds,500)
        XCTAssertEqual(measured.performance?.pssKiB,[12345,12345])
        XCTAssertEqual(measured.performance?.cpuPercent,[15.5,15.5])
        XCTAssertEqual(measured.lifecycle?.passed,true)
        XCTAssertEqual(measured.conclusion,"no_failure_observed")
        let mismatch = try AndroidRunComparison.compare(original:original,candidate:measured)
        XCTAssertFalse(mismatch.comparableConditions)
        XCTAssertNil(mismatch.averagePSSDeltaKiB)
    }
    func testInstallFailureClassification() {
        XCTAssertTrue(AndroidAPKInstall.failure("adb: failed to install: Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE: signatures do not match]")?.contains("Несовместимая подпись") == true)
        XCTAssertTrue(AndroidAPKInstall.failure("Failure [INSTALL_FAILED_CONFLICTING_PROVIDER]")?.contains("ContentProvider") == true)
        XCTAssertTrue(AndroidAPKInstall.failure("Failure [INSTALL_FAILED_DUPLICATE_PERMISSION]")?.contains("разрешение") == true)
        XCTAssertNil(AndroidAPKInstall.failure("device offline"))
        XCTAssertNil(AndroidAPKInstall.failure("Success"))
    }

}
