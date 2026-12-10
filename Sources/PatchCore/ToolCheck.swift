import Foundation

public struct ToolCheck: Identifiable, Codable, Sendable {
    public enum State: String, Codable, Sendable { case passed, failed, notChecked }
    public let id: String
    public let title: String
    public let state: State
    public let detail: String
}

extension Pipeline {
    /// Explicit, read-only tool diagnostics. No APK, no signing key changes,
    /// no network downloads and no modification of Gatekeeper.
    public static func diagnose(tools: Tools, runtime: PatchRuntime = .desktop, onCheck: @Sendable (ToolCheck) -> Void) throws {
        let workspace = try runtime.workspaces.create(base: runtime.workspaceBase)
        defer { workspace.cleanup() }
        let temp = workspace.root.appendingPathComponent("tmp")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: false)
        func check(_ id: String, _ title: String, _ path: String, _ args: [String]?) {
            guard runtime.isToolAvailable(path) else {
                onCheck(ToolCheck(id: id, title: title, state: .failed, detail: "Не найден исполняемый файл: " + path))
                return
            }
            guard let args else {
                onCheck(ToolCheck(id: id, title: title, state: .notChecked, detail: "Путь доступен. Запуск в этой проверке не выполнялся."))
                return
            }
            var output = ""
            do {
                _ = try runtime.runner.execute(path, args, log: workspace.root.appendingPathComponent(id + ".log"), temporaryDirectory: temp, captureOutput: true) { output += $0 }
                onCheck(ToolCheck(id: id, title: title, state: .passed, detail: output.isEmpty ? "Запуск успешен." : output))
            } catch {
                onCheck(ToolCheck(id: id, title: title, state: .failed, detail: error.localizedDescription + "\n" + output))
            }
        }
        if let java = runtime.toolchain.javaCheck(for: tools) {
            check("java", "Oracle Java", java, [])
            onCheck(ToolCheck(id: "aapt2", title: "AAPT2", state: .notChecked, detail: "Для штатной обработки не требуется. Запуск не выполняется."))
        } else {
            for (id, title) in [("java", "Java"), ("aapt2", "AAPT2")] {
                onCheck(ToolCheck(id: id, title: title, state: .notChecked, detail: "Используется внешний Apktool; встроенная проверка этого компонента недоступна."))
            }
        }
        check("apktool", "Apktool", tools.apktool, ["v"])
        check("apksigner", "APKSigner", tools.apksigner, ["version"])
        check("zipalign", "Zipalign", tools.zipalign, nil)
        check("keytool", "Keytool", tools.keytool, ["-help"])
        #if os(macOS)
        onCheck(GPUByteSearch.check())
        #endif
    }
}

public struct AAPT2Check: Sendable {
    public enum State: Sendable { case ready, launchFailed, invalidSignature, unavailable }
    public let state: State
    public let detail: String
    static func classify(_ text: String, success: Bool) -> State {
        if success && text.contains("AAPT2_LAUNCH_OK") { return .ready }
        if text.contains("AAPT2_SIGNATURE_INVALID:") { return .invalidSignature }
        if text.contains("AAPT2_LAUNCH_FAILED:") { return .launchFailed }
        return .unavailable
    }
}

extension Pipeline {
    /// Explicit user-requested execution of the same compiler used by full builds.
    /// No approval is persisted by this app: the OS decides on every launch.
    public static func checkAAPT2(tools: Tools, runtime: PatchRuntime = .desktop) -> AAPT2Check {
        guard runtime.toolchain.javaCheck(for: tools) != nil else {
            return AAPT2Check(state: .unavailable, detail: "Для внешнего Apktool эта проверка недоступна. Выберите встроенные инструменты.")
        }
        var output = ""
        do {
            let workspace = try runtime.workspaces.create(base: runtime.workspaceBase)
            defer { workspace.cleanup() }
            _ = try runtime.runner.execute(tools.apktool, ["--check-aapt2"],
                log: workspace.root.appendingPathComponent("aapt2.log"), temporaryDirectory: nil, captureOutput: true) { output += $0 }
            return AAPT2Check(state: AAPT2Check.classify(output, success: true), detail: output)
        } catch {
            return AAPT2Check(state: AAPT2Check.classify(output, success: false),
                detail: error.localizedDescription + "\n" + output)
        }
    }
}
