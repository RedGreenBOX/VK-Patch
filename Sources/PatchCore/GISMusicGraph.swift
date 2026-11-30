import Foundation

/// Conservative lexical dependency graph. Its complement is a review queue,
/// never a deletion allowlist. Native code, resource IDs, dynamic class names
/// and references assembled at runtime are not fully represented here.
public struct GISMusicGraph: Codable, Sendable {
    public let scannedClasses: Int
    public let sdkClasses: Int
    public let expectedClasses: Int
    public let expectedSDKClasses: Int
    public let externalRoots: Int
    public let manifestRoots: Int
    public let nativeRoots: Int?
    public let resourceRoots: Int?
    public let reachable: Int
    public let reviewCandidates: Int?
    public let externalInvokeSites: Int
    public let externalFieldSites: Int
    public let missingDefinitions: Int
    public let examples: [String]
    public let candidateExamples: [String]
    public let error: String?
    public var lines: [String] {
        var result = ["Звук · Smali: \(scannedClasses)/\(expectedClasses) классов, SDK \(sdkClasses)/\(expectedSDKClasses)",
                      "Внешние invoke: \(externalInvokeSites) · обращения к полям: \(externalFieldSites)",
                      "Корни: внешние \(externalRoots), манифест \(manifestRoots) · достижимые классы SDK \(reachable)",
                      "Ссылки без определения: \(missingDefinitions)"]
        if let nativeRoots, let resourceRoots {
            result.append("Дополнительные защищённые корни: нативные \(nativeRoots), ресурсы \(resourceRoots)")
        }
        if let reviewCandidates { result.append("Кандидатов для ручной проверки: \(reviewCandidates). Удаление запрещено.") }
        if let error { result.append("Граф неполный: " + error) }
        return result
    }
}

enum GISMusicGraphScanner {
    private static let descriptor = try! NSRegularExpression(pattern: #"Lcom/zvuk/[^\s;"'<>]+;"#)
    private static let dotted = try! NSRegularExpression(pattern: #"(?<![A-Za-z0-9_.$])com\.zvuk\.[A-Za-z0-9_$]+(?:\.[A-Za-z0-9_$]+)*"#)
    private static let invalid = PatchError("Не удалось полностью прочитать классы Smali или обнаружены дубликаты.")
    private static let sdkPrefix = "Lcom/zvuk/"

    struct ClassInfo {
        let owner: String
        let references: Set<String>
        let invokeSites: Int
        let fieldSites: Int
    }

    static func references(_ text: String) -> Set<String> {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var refs = Set<String>()
        if text.contains(sdkPrefix) {
            for match in descriptor.matches(in: text, range: range) {
                if let r = Range(match.range, in: text) { refs.insert(String(text[r])) }
            }
        }
        if text.contains("com.zvuk.") {
            for match in dotted.matches(in: text, range: range) {
                if let r = Range(match.range, in: text) {
                    refs.insert("L" + text[r].replacingOccurrences(of: ".", with: "/") + ";")
                }
            }
        }
        return refs
    }

    static func inspect(_ source: String) throws -> ClassInfo {
        // Keep comments and string literals in the dependency set: false
        // positives are preferable to an unsafe deletion candidate.
        var owner: String?
        var invokes = 0, fields = 0
        for line in source.split(whereSeparator: \.isNewline) {
            let code = line.drop(while: \.isWhitespace)
            if code.hasPrefix(".class ") || code.hasPrefix(".class\t") {
                guard owner == nil, let cls = code.split(whereSeparator: \.isWhitespace).last,
                      cls.hasPrefix("L"), cls.hasSuffix(";") else { throw invalid }
                owner = String(cls)
            }
            guard code.contains(sdkPrefix), code.contains(";->") else { continue }
            let op = code.prefix(while: { !$0.isWhitespace })
            let isInvoke = op.hasPrefix("invoke-")
            let isField = ["iget","iput","sget","sput"].contains { op == $0 || op.hasPrefix($0 + "-") }
            guard isInvoke || isField else { continue }
            // Count lines with the SDK as the member owner, not simply as a
            // parameter or return type. Count source sites, not executed calls.
            if let arrow = code.range(of: ";->"),
               code[..<arrow.lowerBound].contains(sdkPrefix) {
                if isInvoke { invokes += 1 } else { fields += 1 }
            }
        }
        guard let owner else { throw invalid }
        var refs = references(source)
        refs.remove(owner)
        return ClassInfo(owner: owner, references: refs, invokeSites: invokes, fieldSites: fields)
    }

    struct Accumulator {
        private var owners = Set<String>()
        private var graph: [String: Set<String>] = [:]
        private var external = Set<String>()
        private var examples: [String] = []
        private var invokes = 0, fields = 0

        mutating func add(_ cls: ClassInfo) throws {
            guard owners.insert(cls.owner).inserted, owners.count <= 200_000 else { throw invalid }
            if cls.owner.hasPrefix(sdkPrefix) {
                graph[cls.owner] = cls.references
            } else {
                external.formUnion(cls.references)
                invokes += cls.invokeSites
                fields += cls.fieldSites
                for target in cls.references.sorted() where examples.count < 64 {
                    examples.append(cls.owner + " → " + target)
                }
            }
        }

        func finish(expected: Int, expectedSDK: Int, manifest: Set<String>, error: String?,
                    binary: GISMusicBinaryAudit? = nil) -> GISMusicGraph {
            let definitions = Set(graph.keys)
            let direct = external.intersection(definitions)
            let manifestRoots = manifest.intersection(definitions)
            let native = binary?.nativeRoots ?? []
            let resources = binary?.resourceRoots ?? []
            var seen = direct.union(manifestRoots).union(native.intersection(definitions)).union(resources.intersection(definitions))
            var queue = Array(seen), index = 0
            var missing = external.union(manifest).union(native).union(resources).subtracting(definitions)
            for targets in graph.values { missing.formUnion(targets.subtracting(definitions)) }
            while index < queue.count {
                let next = queue[index]; index += 1
                for target in graph[next] ?? [] where definitions.contains(target) {
                    if seen.insert(target).inserted { queue.append(target) }
                }
            }
            let complete = error == nil && binary?.error == nil && expected > 0 && owners.count == expected && graph.count == expectedSDK && missing.isEmpty
            let candidates = complete ? definitions.subtracting(seen) : []
            let reason = error ?? binary?.error ?? (complete ? nil : "Число классов не совпало с DEX или есть неразрешённые ссылки.")
            return GISMusicGraph(scannedClasses: owners.count, sdkClasses: graph.count,
                expectedClasses: expected, expectedSDKClasses: expectedSDK,
                externalRoots: direct.count, manifestRoots: manifestRoots.count,
                nativeRoots: binary.map { $0.nativeRoots.intersection(definitions).count },
                resourceRoots: binary.map { $0.resourceRoots.intersection(definitions).count }, reachable: seen.count,
                reviewCandidates: complete ? candidates.count : nil, externalInvokeSites: invokes,
                externalFieldSites: fields, missingDefinitions: missing.count, examples: examples,
                candidateExamples: Array(candidates.sorted().prefix(128)), error: reason)
        }
    }

    static func scan(root: URL, inventory: GISMusicInventory, binary: GISMusicBinaryAudit, progress: (Int) -> Void) -> GISMusicGraph {
        let expected = inventory.dex.reduce(0) { $0 + $1.classCount }
        var acc = Accumulator()
        var manifest = Set<String>()
        var count = 0, bytes = 0
        do {
            guard inventory.error == nil else { throw invalid }
            let fm = FileManager.default
            let data = try Data(contentsOf: root.appendingPathComponent("AndroidManifest.xml"))
            _ = try APKInspector.parse(data) { node in
                for value in node.androidStrings.values {
                    manifest.formUnion(references(value))
                }
            }
            let keys: [URLResourceKey] = [.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]
            let rootPath = root.resolvingSymlinksInPath().path
            let dirs = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys)
            for dir in dirs.sorted(by: { $0.path < $1.path }) {
                let name = dir.lastPathComponent
                let suffix = name.dropFirst("smali_classes".count)
                guard name == "smali" || (name.hasPrefix("smali_classes") && Int(suffix).map { $0 >= 2 && String($0) == String(suffix) } == true) else { continue }
                let info = try dir.resourceValues(forKeys: Set(keys))
                guard info.isDirectory == true, info.isSymbolicLink != true,
                      dir.resolvingSymlinksInPath().path == rootPath + "/" + name else { throw invalid }
                var failed = false
                guard let entries = fm.enumerator(at: dir, includingPropertiesForKeys: keys, options: [],
                    errorHandler: { _, _ in failed = true; return false }) else { throw invalid }
                for case let file as URL in entries {
                    let info = try file.resourceValues(forKeys: Set(keys))
                    guard info.isSymbolicLink != true else { throw invalid }
                    if info.isDirectory == true { continue }
                    guard file.pathExtension == "smali", info.isRegularFile == true,
                          let size = info.fileSize, size > 0, size <= 8 * 1024 * 1024,
                          bytes <= 2 * 1024 * 1024 * 1024 - size,
                          file.resolvingSymlinksInPath().path.hasPrefix(rootPath + "/" + name + "/") else { throw invalid }
                    bytes += size
                    let source = try String(contentsOf: file, encoding: .utf8)
                    try acc.add(inspect(source))
                    count += 1
                    if count % 2048 == 0 { progress(count) }
                }
                guard !failed else { throw invalid }
            }
            progress(count)
            return acc.finish(expected: expected, expectedSDK: inventory.sdkClasses, manifest: manifest, error: nil, binary: binary)
        } catch {
            return acc.finish(expected: expected, expectedSDK: inventory.sdkClasses, manifest: manifest, error: error.localizedDescription, binary: binary)
        }
    }
}
