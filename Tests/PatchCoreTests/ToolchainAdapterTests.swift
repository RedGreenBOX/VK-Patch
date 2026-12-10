import Foundation
import XCTest
@testable import PatchCore

final class ToolchainAdapterTests: XCTestCase {
    private final class Runner: PatchCommandRunner, @unchecked Sendable {
        private let lock = NSLock()
        private var calls: [[String]] = []
        func snapshot() -> [[String]] { lock.lock(); defer { lock.unlock() }; return calls }
        func execute(_ path: String, _ args: [String], log: URL, temporaryDirectory: URL?,
                     captureOutput: Bool, onOutput: (String) -> Void) throws -> String {
            lock.lock(); calls.append([path] + args); lock.unlock()
            onOutput("ok")
            return "ok"
        }
    }
    func testConfiguredToolsRemainAfterCancellation() throws {
        let tools = Tools(apktool:"apktool-id",zipalign:"zipalign-id",apksigner:"signer-id",keytool:"keytool-id")
        let chain = ConfiguredToolchain(tools:tools,aapt2ID:"aapt2-id")
        let runtime = PatchRuntime(runner:Runner(),zip:"zip-id",unzip:"unzip-id",
            signingKey:{ URL(fileURLWithPath:"/test.p12") },toolchain:chain,isToolAvailable:{ !$0.isEmpty })
        let derived = runtime.withCancellation(PatchCancellation())
        XCTAssertEqual(derived.toolchain.discover(),tools)
        XCTAssertEqual(derived.toolchain.aapt2(for:tools),"aapt2-id")
        XCTAssertNil(derived.toolchain.javaCheck(for:tools))
        XCTAssertEqual(derived.toolchain.rebuildCommand(for:tools),"b")
        XCTAssertNil(derived.toolchain.selectiveAnalysisTool(for:tools))
        XCTAssertEqual(try CoreAPI.execute(.init(operation:"tools"),runtime:derived).tools,tools)
    }

    func testJarRunnerPreservesArgumentBoundaries() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        defer { try? FileManager.default.removeItem(at:dir) }
        let jar = dir.appendingPathComponent("apk tool.jar")
        try Data([1]).write(to:jar)
        let native = Runner()
        let java = "java-executable"
        let runner = JavaToolRunner(java:java,jars:["apktool":.init(jar:jar,javaOptions:["-Xmx512m"])],
                                    native:native,nativeAvailable:{ $0 == java || $0 == "zipalign" })
        let log = dir.appendingPathComponent("log")
        var output = ""
        XCTAssertEqual(try runner.execute("apktool",["d","file with spaces.apk","; echo ignored"],
            log:log,temporaryDirectory:dir,captureOutput:true,onOutput:{ output += $0 }),"ok")
        XCTAssertEqual(native.snapshot(),[[java,"-Xmx512m","-jar",jar.path,"d","file with spaces.apk","; echo ignored"]])
        XCTAssertEqual(output,"ok")
        XCTAssertTrue(runner.isAvailable("zipalign"))
        XCTAssertFalse(runner.isAvailable("missing"))
        try FileManager.default.removeItem(at:jar)
        XCTAssertFalse(runner.isAvailable("apktool"))
        XCTAssertThrowsError(try runner.execute("apktool",[],log:log,temporaryDirectory:nil,captureOutput:false,onOutput:{ _ in }))
    }
}
