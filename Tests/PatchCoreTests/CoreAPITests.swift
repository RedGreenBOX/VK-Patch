import Foundation
import XCTest
@testable import PatchCore
import VKPatchCoreABI

final class CoreAPITests: XCTestCase {
    func testAndroidHostPathAndRequestValidation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let cache = root.appendingPathComponent("cache")
        let folder = cache.appendingPathComponent("results")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let canonical = try XCTUnwrap(AndroidHostPaths.canonical(cache.path))
        let output = folder.appendingPathComponent("new.apk")
        XCTAssertNotNil(AndroidHostPaths.privatePath(output.path, cache: canonical, output: true))
        XCTAssertNil(AndroidHostPaths.privatePath(root.appendingPathComponent("outside.apk").path, cache: canonical, output: true))
        XCTAssertNil(AndroidHostPaths.privatePath(cache.path, cache: canonical))
        #if !os(Windows)
        let alias = root.appendingPathComponent("alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: cache)
        XCTAssertEqual(AndroidHostPaths.privatePath(alias.appendingPathComponent("results/new.apk").path, cache: canonical, output: true)?.path,
                       AndroidHostPaths.privatePath(output.path, cache: canonical, output: true)?.path)
        #endif
        let request = CoreAPI.Request(operation: "run", run: .init(input: output.path, selected: [.video],
            tools: Tools(apktool: "apktool", zipalign: "zipalign", apksigner: "apksigner", keytool: "keytool")))
        XCTAssertEqual(try AndroidHostRequest.decode(JSONEncoder().encode(request)).run?.selected, [.video])
        XCTAssertThrowsError(try AndroidHostRequest.decode(Data("{\"version\":1,\"operation\":\"run\",\"run\":{\"input\":1}}".utf8))) {
            XCTAssertTrue($0.localizedDescription.contains("run"))
        }
    }

    func testProfilesAndVersion() throws {
        let response = try CoreAPI.execute(.init(operation: "profiles"))
        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.profiles?.count, ApplicationProfile.allCases.count)
        XCTAssertThrowsError(try CoreAPI.execute(.init(operation: "profiles", version: 99)))
    }
    func testMalformedJSONAndMissingRequest() throws {
        for data in [Data("invalid".utf8), try JSONEncoder().encode(CoreAPI.Request(operation: "run"))] {
            let response = try JSONDecoder().decode(CoreAPI.Response.self, from: CoreAPI.executeJSON(data))
            XCTAssertFalse(response.ok)
            XCTAssertNotNil(response.error)
        }
    }
    func testCABIResultOwnership() throws {
        XCTAssertEqual(vkpatch_core_api_version(), 1)
        let result = "{\"version\":1,\"operation\":\"profiles\"}".withCString { vkpatch_core_execute($0, nil, nil) }
        guard let result else { return XCTFail("No C ABI result") }
        defer { vkpatch_core_free(result) }
        let response = try JSONDecoder().decode(CoreAPI.Response.self, from: Data(String(cString: result).utf8))
        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.profiles?.count, ApplicationProfile.allCases.count)
    }
    func testCancellationTokenAndCABI() throws {
        let token = PatchCancellation()
        XCTAssertFalse(token.isCancelled)
        XCTAssertNoThrow(try token.check())
        token.cancel()
        token.cancel()
        XCTAssertTrue(token.isCancelled)
        XCTAssertThrowsError(try token.check())
        XCTAssertThrowsError(try CoreAPI.execute(.init(operation: "profiles"), runtime: PatchRuntime.desktop.withCancellation(token)))

        let handle = vkpatch_core_cancel_token_create()
        defer { vkpatch_core_cancel_token_free(handle) }
        vkpatch_core_cancel_token_cancel(handle)
        let result = "{\"version\":1,\"operation\":\"profiles\"}".withCString {
            vkpatch_core_execute_cancellable($0, nil, nil, handle)
        }
        guard let result else { return XCTFail("No C ABI result") }
        defer { vkpatch_core_free(result) }
        let response = try JSONDecoder().decode(CoreAPI.Response.self, from: Data(String(cString: result).utf8))
        XCTAssertFalse(response.ok)
        XCTAssertNotNil(response.error)
    }
    func testSelectionAPIUsesSharedRules() throws {
        let request = CoreAPI.SelectionRequest(package: ApplicationProfile.vk.rawValue,
            action: "set", selected: [.vkOldDesign], patch: .vkNewDesign, enabled: true)
        let result = try CoreAPI.execute(.init(operation: "selection", selection: request))
        XCTAssertEqual(result.selected, [.vkNewDesign])
        let incompatible = CoreAPI.SelectionRequest(package: ApplicationProfile.gis.rawValue,
            action: "set", patch: .vkNewDesign, enabled: true)
        XCTAssertThrowsError(try CoreAPI.execute(.init(operation: "selection", selection: incompatible)))
        let preset = CoreAPI.SelectionRequest(package: ApplicationProfile.vk.rawValue, action: "recommended")
        XCTAssertEqual(Set(try CoreAPI.execute(.init(operation: "selection", selection: preset)).selected ?? []), ApplicationProfile.vk.recommended)
    }

    func testVKVideoPresetsUseTheAPKFormatInsteadOfVersion() throws {
        let profile = ApplicationProfile.video
        let additions: Set<Patch> = [.videoIndependentInstall, .videoDownload]
        for build in ["58126", "57043", "992200", nil] {
            for standalone in [true, false] {
                let recommended = CoreAPI.SelectionRequest(package: profile.rawValue, action: "recommended", versionCode: build, standaloneAPK: standalone)
                let all = CoreAPI.SelectionRequest(package: profile.rawValue, action: "all", versionCode: build, standaloneAPK: standalone)
                let recommendedPatches = Set(try CoreAPI.execute(.init(operation: "selection", selection: recommended)).selected ?? [])
                let allPatches = Set(try CoreAPI.execute(.init(operation: "selection", selection: all)).selected ?? [])
                XCTAssertEqual(recommendedPatches, standalone ? profile.recommended.union([.videoIndependentInstall]) : profile.recommended)
                XCTAssertEqual(allPatches, standalone ? profile.allCompatibleSelection.union(additions) : profile.allCompatibleSelection)
                XCTAssertEqual(profile.selectionForOperation(requested: [], autoSelect: true, analysisOnly: false, standaloneAPK: standalone), allPatches)
            }
        }
    }
    func testHostCommandRunner() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let log = root.appendingPathComponent("command.log")
        let runner = HostCommandRunner(available: ["unzip"]) { bytes in
            guard let command = try? JSONDecoder().decode(HostCommandRunner.Command.self, from: bytes),
                  command.tool == "unzip", command.arguments == ["-tq", "APK with spaces.apk"],
                  command.log == log.path else { return 1 }
            do { try Data("Проверено\\n".utf8).write(to: URL(fileURLWithPath: command.log)); return 0 }
            catch { return 2 }
        }
        var output = ""
        let result = try runner.execute("unzip", ["-tq", "APK with spaces.apk"], log: log,
            temporaryDirectory: root, captureOutput: true) { output += $0 }
        XCTAssertEqual(result, "Проверено\\n")
        XCTAssertEqual(output, result)
        XCTAssertThrowsError(try runner.execute("apktool", [], log: log, temporaryDirectory: nil,
            captureOutput: false) { _ in })
        XCTAssertThrowsError(try runner.execute("unzip", ["bad"], log: log, temporaryDirectory: nil,
            captureOutput: false) { _ in })
    }
    func testHostedDiagnosticsDistinguishExecutionFromAvailability() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let tools = Tools(apktool: "apktool", zipalign: "zipalign", apksigner: "apksigner", keytool: "keytool")
        let available: Set<String> = ["apktool", "zipalign", "keytool"]
        let runner = HostCommandRunner(available: available) { bytes in
            guard let command = try? JSONDecoder().decode(HostCommandRunner.Command.self, from: bytes),
                  command.tool == "apktool", command.arguments == ["v"] else { return 1 }
            do { try Data("fixture tool version".utf8).write(to: URL(fileURLWithPath: command.log)); return 0 }
            catch { return 2 }
        }
        let runtime = PatchRuntime(runner: runner, zip: "", unzip: "",
            signingKey: { throw PatchError("Diagnostics must not generate a key") },
            workspaceBase: root, toolchain: ConfiguredToolchain(tools: tools),
            isToolAvailable: { available.contains($0) })
        defer { try? FileManager.default.removeItem(at: root) }
        let result = try CoreAPI.execute(.init(operation: "diagnose"), runtime: runtime)
        let checks = try XCTUnwrap(result.checks)
        #if os(macOS)
        XCTAssertEqual(checks.count, 7)
        XCTAssertNotNil(checks.first { $0.id == "gpu" })
        #else
        XCTAssertEqual(checks.count, 6)
        #endif
        XCTAssertEqual(checks.first { $0.id == "apktool" }?.state, .passed)
        XCTAssertEqual(checks.first { $0.id == "apksigner" }?.state, .failed)
        XCTAssertEqual(checks.first { $0.id == "zipalign" }?.state, .notChecked)
        XCTAssertEqual(checks.first { $0.id == "keytool" }?.state, .failed)
        XCTAssertEqual(checks.first { $0.id == "java" }?.state, .notChecked)
        let decoded = try JSONDecoder().decode(CoreAPI.Response.self, from: JSONEncoder().encode(result))
        XCTAssertEqual(decoded.checks?.map(\.id), checks.map(\.id))
    }

    func testNativeOptionIDsAreValidated() throws {
        XCTAssertEqual(try CoreAPI.nativeOptions(ids: ["adStories", "zvukFlags"]).rawValue, 9)
        XCTAssertEqual(try CoreAPI.nativeOptions(ids: []).rawValue, 0)
        XCTAssertThrowsError(try CoreAPI.nativeOptions(ids: ["invalid"]))
    }

    func testCompatibilitySummaryDoesNotConfuseCandidatesWithConfirmedRules() throws {
        let item = Compatibility(patch: .banners, expected: 2, matched: 1, missingRules: ["missing"],
            ambiguousRules: [], unexpectedRules: [], candidateCount: 150)
        let candidates = (0..<150).map { Hit(patch: .banners, file: "file\($0)", target: "candidate") }
        let summary = CoreAPI.CompatibilitySummary(item, hits: [], candidates: candidates, compatible: false, applied: false)
        XCTAssertFalse(summary.ready)
        XCTAssertFalse(summary.compatible)
        XCTAssertFalse(summary.applied)
        XCTAssertEqual(summary.lines.first, "Не найдено: missing")
        XCTAssertEqual(summary.lines.count, 100)
        XCTAssertEqual(summary.lineCount, 151)
        let decoded = try JSONDecoder().decode(CoreAPI.CompatibilitySummary.self, from: JSONEncoder().encode(summary))
        XCTAssertEqual(decoded.id, .banners)
        XCTAssertEqual(decoded.status, item.status)
    }

    func testPrivateSessionPreferences() async {
        await MainActor.run {
            var preferences = StudioPreferences()
            preferences.workers = 2
            let session = StudioSession(cleanupStaleWorkspaces: false, preferences: preferences, preferenceDefaults: nil)
            XCTAssertEqual(session.preferences.workers, 2)
        }
    }
    func testBinaryDEXRejectsOutputBeforeReadingInput() throws {
        var request = CoreRunRequest(input: "/missing.apk", output: "/result.apk", tools: Tools.discover())
        request.binaryDEXOnly = true
        XCTAssertThrowsError(try CoreAPI.run(request) { _ in }) {
            XCTAssertTrue($0.localizedDescription.contains("не модифицирует"))
        }
    }
    func testOptionalGPUCheckResponse() throws {
        let response = try CoreAPI.execute(.init(operation: "gpuCheck"))
        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.checks?.count,1)
        XCTAssertEqual(response.checks?.first?.id,"gpu")
        XCTAssertFalse(response.checks?.first?.detail.isEmpty ?? true)
    }

}
