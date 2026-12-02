import Foundation
import Dispatch

/// Host tool execution is independent of the patching algorithm. Implementations
/// must stream tool output, throw on failure, and honor the requested log path.
public protocol PatchCommandRunner: Sendable {
    func execute(_ path: String, _ args: [String], log: URL, temporaryDirectory: URL?,
                 captureOutput: Bool, onOutput: (String) -> Void) throws -> String
}

/// Default desktop implementation; retains existing macOS and Linux semantics.
public struct DesktopCommandRunner: PatchCommandRunner {
    public init() {}
    public func execute(_ path: String, _ args: [String], log: URL, temporaryDirectory: URL? = nil, captureOutput: Bool = true, onOutput: (String) -> Void = { _ in }) throws -> String {
        #if os(Android)
        throw PatchError("Android requires an application-provided command runner")
        #else
        let fm = FileManager.default
        guard DesktopToolchain.isExecutable(path) else { throw PatchError("Не найден исполняемый инструмент: \(path.isEmpty ? "пустой путь" : path)") }
        _ = fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let reader = try FileHandle(forReadingFrom: log)
        defer { try? reader.close() }
        let process = Process(); process.executableURL = URL(fileURLWithPath: path); process.arguments = args
        var env = ProcessInfo.processInfo.environment
        #if !os(Windows)
        env["PATH"] = (env["PATH"] ?? "") + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        #endif
        for key in ["UNZIP", "UNZIPOPT", "ZIP", "ZIPOPT"] { env.removeValue(forKey: key) }
        if let temporaryDirectory {
            env["TMPDIR"] = temporaryDirectory.path
            #if os(Windows)
            env["TEMP"] = temporaryDirectory.path; env["TMP"] = temporaryDirectory.path
            #endif
        }
        process.environment = env; process.standardOutput = handle; process.standardError = handle; process.standardInput = FileHandle.nullDevice
        var buffer = LiveOutputBuffer()
        func drain() -> Bool {
            guard let data = try? reader.read(upToCount: 65_536), !data.isEmpty else { return false }
            if let text = buffer.receive(data), !text.isEmpty { onOutput(text) }
            return true
        }
        // Wake immediately on exit instead of imposing a 150 ms minimum
        // latency on every short-lived zip/unzip/tool process.
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()
        while process.isRunning {
            if !drain() { _ = exited.wait(timeout: .now() + .milliseconds(150)) }
        }
        process.waitUntilExit()
        try handle.synchronize()
        while drain() {}
        if let text = buffer.receive(Data(), final: true), !text.isEmpty { onOutput(text) }
        // Most build steps stream their output and ignore the returned string.
        // Only reread the log when a caller parses it or diagnostics need it.
        let succeeded = process.terminationStatus == 0 && process.terminationReason == .exit
        let text = !succeeded ? APKCommandLog.diagnostic(log) :
            (captureOutput ? ((try? String(contentsOf:log,encoding:.utf8)) ?? "") : "")
        guard succeeded else {
            let name = URL(fileURLWithPath: path).lastPathComponent
            let reason = process.terminationReason == .uncaughtSignal ? "сигнал" : "код"
            let hint = ToolDiagnostics.hint(text).map { "\n" + $0 } ?? ""
            // Complete subprocess output has already been streamed; don't
            // duplicate thousands of characters in the UI error.
            throw PatchError("\(name): \(reason) \(process.terminationStatus). Подробности в журнале." + hint)
        }
        return text
        #endif
    }
}

/// Per-operation dependencies. No mutable global runner or signing-key state.
public struct PatchRuntime: Sendable {
    public let runner: any PatchCommandRunner
    public let zip: String
    public let unzip: String
    public let signingKey: @Sendable () throws -> URL
    public let workspaceBase: URL
    public let workspaces: any PatchWorkspaceProvider
    public let cancellation: PatchCancellation?
    public let toolchain: any PatchToolchain
    public let isToolAvailable: @Sendable (String) -> Bool

    public init(runner: any PatchCommandRunner, zip: String, unzip: String,
                signingKey: @escaping @Sendable () throws -> URL,
                workspaceBase: URL? = nil,
                workspaces: any PatchWorkspaceProvider = DefaultWorkspaceProvider(),
                cancellation: PatchCancellation? = nil,
                toolchain: any PatchToolchain = DesktopToolchain(),
                isToolAvailable: @escaping @Sendable (String) -> Bool = { DesktopToolchain.isExecutable($0) }) {
        self.runner = runner; self.zip = zip; self.unzip = unzip; self.signingKey = signingKey
        self.workspaceBase = workspaceBase ?? Workspace.base()
        self.workspaces = workspaces
        self.cancellation = cancellation
        self.toolchain = toolchain
        self.isToolAvailable = isToolAvailable
    }

    public func withCancellation(_ token: PatchCancellation) -> Self {
        Self(runner: runner, zip: zip, unzip: unzip, signingKey: signingKey, workspaceBase: workspaceBase,
             workspaces: workspaces, cancellation: token, toolchain: toolchain, isToolAvailable: isToolAvailable)
    }
    public func checkCancellation() throws { try cancellation?.check() }

    public static var desktop: Self {
        let toolchain = DesktopToolchain()
        #if os(Windows)
        let zip = toolchain.locate("zip"), unzip = toolchain.locate("unzip")
        #else
        let zip = "/usr/bin/zip", unzip = "/usr/bin/unzip"
        #endif
        return Self(runner: DesktopCommandRunner(), zip: zip, unzip: unzip,
             signingKey: {
                 try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                    appropriateFor: nil, create: true).appendingPathComponent("VKPatchStudio/local-test.p12")
             }, toolchain: toolchain)
    }
}
