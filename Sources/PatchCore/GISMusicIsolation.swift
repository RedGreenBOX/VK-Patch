import Foundation

public struct GISMusicIsolationResult: Codable, Sendable {
    public let methods: [String]
    public let changedMethods: Int
    public let alreadyIsolated: Int
}

enum GISMusicIsolation {
    static let owner = "Lru/dublgis/zvuk/ZvukSdkWrapper;"
    private static let page = "Lru/dublgis/zvuk/ZvukFragment$Page;"
    private static let ui = "Lru/dublgis/zvuk/ZvukUiManager;"
    private static let show = "showUiPage(" + page + ")V"
    static let signatures = ["showUi()V", "showMaxiPlayer()V", show, "handleDeeplink(Ljava/lang/String;)V"]
    static let startupSignatures = ["initSdk(Ljava/lang/String;)V", "initPlayer()V"]
    private static let invalid = PatchError("2ГИС: не подтверждён полный набор методов изоляции «Звук». APK не создан.")

    /// The two audited launchers only construct and enqueue their Runnable.
    /// No success callback is synthesized: the SDK remains uninitialized.
    private static func matchesStartup(_ signature: String, _ code: [String]) -> Bool {
        let run = "invoke-direct {p0, v0}, " + owner + "->runOnUiThread(Ljava/lang/Runnable;)V"
        switch signature {
        case "initSdk(Ljava/lang/String;)V":
            return code == [
                "new-instance v0, Lmpe;",
                "const/4 v1, 0x0",
                "invoke-direct {v0, p0, p1, v1}, Lmpe;-><init>(" + owner + "Ljava/lang/String;I)V",
                run, "return-void"
            ]
        case "initPlayer()V":
            return code == [
                "new-instance v0, Llpe;",
                "const/16 v1, 0x8",
                "invoke-direct {v0, p0, v1}, Llpe;-><init>(" + owner + "I)V",
                run, "return-void"
            ]
        default: return false
        }
    }

    private static func calls(_ code: [String]) -> [String]? {
        var result: [String] = []
        for line in code where line.hasPrefix("invoke-") {
            guard let separator = line.range(of: "}, ") else { return nil }
            result.append(String(line[separator.upperBound...]))
        }
        return result
    }

    private static func stringLiteral(_ code: [String], _ text: String) -> Bool {
        code.contains { line in
            (line.hasPrefix("const-string ") || line.hasPrefix("const-string/jumbo ")) &&
                line.hasSuffix(", \"" + text + "\"")
        }
    }

    private static func matches(_ signature: String, _ code: [String]) -> Bool {
        if signature == "showUi()V" || signature == "showMaxiPlayer()V" {
            let field = signature == "showUi()V" ? "DEFAULT" : "MAXI_PLAYER"
            guard code.count == 3, code[2] == "return-void" else { return false }
            let operands = code[0].replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
            return operands.count == 3 && operands[0] == "sget-object" &&
                operands[1] == "v0" && operands[2] == page + "->" + field + ":" + page &&
                code[1] == "invoke-direct {p0, v0}, " + owner + "->" + show
        }
        guard let references = calls(code), code.contains("return-void") else { return false }
        let log = "Lru/dublgis/logging/Log;->e(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V"
        if signature == show {
            return references == [
                owner + "->isInitialized()Z",
                owner + "->logSdkNotInitializedError(Ljava/lang/String;)V",
                owner + "->isPlayerInitialized()Z",
                owner + "->initPlayer()V",
                owner + "->getActivity()Landroid/app/Activity;",
                ui + "-><init>(Landroid/app/Activity;)V",
                ui + "->setEventListener(Lru/dublgis/zvuk/ZvukUiManagerEventListener;)V",
                ui + "->show(" + page + ")V",
                log
            ] && stringLiteral(code, "show UI") && stringLiteral(code, "Exception while showing UI: ")
        }
        if signature == "handleDeeplink(Ljava/lang/String;)V" {
            return references == [
                owner + "->getActiveSdkSnapshot()Lcom/zvuk/playersdk/a;",
                owner + "->logSdkNotInitializedError(Ljava/lang/String;)V",
                "Lpr3;->c(Ljava/lang/String;)V",
                log
            ] && stringLiteral(code, "handle deeplink") && stringLiteral(code, "Exception while handling deeplink: ")
        }
        return false
    }

    // Prepare the entire replacement in memory, then write once. Preserve
    // declaration, register count, method/parameter annotations, and every
    // unrelated method. Startup isolation is separate and opt-in. Never
    // modify constructors, native declarations, state getters, release or
    // callback methods, or send a false success notification to JNI.
    static func transform(_ source: String, blockStartup: Bool = false) throws -> (String, GISMusicIsolationResult) {
        let selected = signatures + (blockStartup ? startupSignatures : [])
        let lines = source.components(separatedBy: "\n")
        func trim(_ line: String) -> String { line.trimmingCharacters(in: .whitespacesAndNewlines) }
        let declarations = lines.filter { trim($0).hasPrefix(".class ") }
        guard declarations.count == 1, trim(declarations[0]).split(whereSeparator: \.isWhitespace).last == Substring(owner) else { throw invalid }
        var result: [String] = [], seen = Set<String>(), changed = 0, already = 0, index = 0
        while index < lines.count {
            let line = lines[index]
            let header = trim(line)
            guard header.hasPrefix(".method ") else {
                result.append(line); index += 1; continue
            }
            guard let end = lines[(index+1)...].firstIndex(where: { trim($0) == ".end method" }),
                  !lines[(index+1)..<end].contains(where: { trim($0).hasPrefix(".method ") }) else { throw invalid }
            let words = header.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let signature = words.last else { throw invalid }
            if !selected.contains(signature) {
                result.append(contentsOf: lines[index...end])
                index = end + 1
                continue
            }
            let modifiers = Array(words.dropFirst().dropLast())
            let access = signature == show ? "private" : "public"
            guard seen.insert(signature).inserted, modifiers == [access],
                  let parsed = PrivacyProfile.parse(Array(lines[(index+1)..<end])) else { throw invalid }
            let registers = trim(parsed.registers).split(whereSeparator: \.isWhitespace)
            let parameterCount = signature == show || signature.hasPrefix("handleDeeplink(") || signature.hasPrefix("initSdk(") ? 2 : 1
            guard registers.count == 2, let count = Int(registers[1]), count >= 0, count <= 255,
                  registers[0] == ".locals" || (registers[0] == ".registers" && count >= parameterCount) else { throw invalid }
            let code = VK62209Profile.instructions(parsed.code)
            if code == ["return-void"] {
                result.append(contentsOf: lines[index...end])
                already += 1
            } else {
                guard startupSignatures.contains(signature) ? matchesStartup(signature, code) : matches(signature, code) else { throw invalid }
                result.append(line)
                result.append(parsed.registers)
                result.append(contentsOf: parsed.metadata)
                result.append("    return-void")
                result.append(lines[end])
                changed += 1
            }
            index = end + 1
        }
        guard seen == Set(selected) else { throw invalid }
        return (result.joined(separator: "\n"), .init(methods: selected, changedMethods: changed, alreadyIsolated: already))
    }

    static func apply(root: URL, blockStartup: Bool = false) throws -> GISMusicIsolationResult {
        let fm = FileManager.default
        let rootPath = root.resolvingSymlinksInPath().path
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        let relative = "ru/dublgis/zvuk/ZvukSdkWrapper.smali"
        var candidates: [URL] = []
        for dir in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys) {
            let name = dir.lastPathComponent
            let suffix = name.dropFirst("smali_classes".count)
            guard name == "smali" || (name.hasPrefix("smali_classes") && Int(suffix).map { $0 >= 2 && String($0) == String(suffix) } == true) else { continue }
            let info = try dir.resourceValues(forKeys: Set(keys))
            guard info.isDirectory == true, info.isSymbolicLink != true,
                  dir.resolvingSymlinksInPath().path == rootPath + "/" + name else { throw invalid }
            let file = dir.appendingPathComponent(relative)
            guard fm.fileExists(atPath: file.path) else { continue }
            let values = try file.resourceValues(forKeys: Set(keys))
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  let size = values.fileSize, size > 0, size <= 8 * 1024 * 1024,
                  file.resolvingSymlinksInPath().path == rootPath + "/" + name + "/" + relative else { throw invalid }
            candidates.append(file)
        }
        guard candidates.count == 1, let file = candidates.first else { throw invalid }
        let source = try String(contentsOf: file, encoding: .utf8)
        let (updated, result) = try transform(source, blockStartup: blockStartup)
        let (verified, repeated) = try transform(updated, blockStartup: blockStartup)
        guard verified == updated, repeated.changedMethods == 0,
              repeated.alreadyIsolated == result.methods.count else { throw invalid }
        if result.changedMethods > 0 { try updated.write(to: file, atomically: true, encoding: .utf8) }
        return result
    }
}
