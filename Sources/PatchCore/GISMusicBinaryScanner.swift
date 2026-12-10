import Foundation

/// Literal evidence only. JNI registration, reflection, resource IDs and
/// runtime-built class names require further analysis.
public struct GISMusicBinaryAudit: Codable, Sendable {
    public struct FileEvidence: Codable, Sendable, Identifiable {
        public var id: String { path }
        public let path: String
        public let sdkClasses: [String]
        public let integrationClasses: [String]
        public let jniSymbols: [String]
    }
    public let nativeScanned: Int
    public let nativeExpected: Int
    public let resourceScanned: Int
    public let resourceExpected: Int
    public let nativeEvidence: [FileEvidence]
    public let resourceEvidence: [FileEvidence]
    public let resourceNames: [String]
    public let sdkNamedFiles: Int
    public let sdkNamedBytes: UInt64
    public let error: String?
    public var nativeRoots: Set<String> { Set(nativeEvidence.flatMap(\.sdkClasses)) }
    public var resourceRoots: Set<String> { Set(resourceEvidence.flatMap(\.sdkClasses)) }
    public var lines: [String] {
        var result = [
            "Звук · нативные файлы: \(nativeScanned)/\(nativeExpected) · с находками: \(nativeEvidence.count)",
            "Ресурсы и assets: \(resourceScanned)/\(resourceExpected) · с находками: \(resourceEvidence.count)",
            "Защищённые типы: JNI/нативные строки \(nativeRoots.count), ресурсы \(resourceRoots.count)",
            "Имена zvuk_ в таблице ресурсов: \(resourceNames.count) · именованные файлы: \(sdkNamedFiles) (\(sdkNamedBytes) байт)"
        ]
        if let error { result.append("Инвентаризация неполная: " + error) }
        result.append("Строковые совпадения, не полный граф JNI и ресурсов. Удаление запрещено.")
        return result
    }
}

enum GISMusicBinaryScanner {
    private static let invalid = PatchError("2ГИС: неполная проверка нативных файлов или ресурсов SDK.")
    private static let maxFile = 768 * 1024 * 1024
    private static let maxTotal: UInt64 = 2 * 1024 * 1024 * 1024
    private static let maxMatches = 100_000

    /// Search ASCII and UTF-16LE literals without decoding entire binary files.
    /// A bounded token tail avoids malformed input causing unbounded allocation.
    static func tokens(_ data: Data, prefix: String, wide: Bool, separators: String) throws -> Set<String> {
        let unit = wide ? 2 : 1
        let needle = Data(prefix.utf8.flatMap { wide ? [$0, 0] : [$0] })
        let allowed = Set(separators.utf8)
        func valid(_ b: UInt8) -> Bool {
            (b >= 65 && b <= 90) || (b >= 97 && b <= 122) ||
            (b >= 48 && b <= 57) || b == 95 || b == 36 || allowed.contains(b)
        }
        guard !needle.isEmpty else { throw invalid }
        var result = Set<String>(), cursor = 0, count = 0
        while cursor < data.count,
              let range = data.range(of: needle, in: cursor..<data.count) {
            cursor = range.upperBound
            count += 1
            guard count <= maxMatches else { throw invalid }
            var tail: [UInt8] = []
            var at = range.upperBound
            while at <= data.count - unit {
                let b = data[at]
                guard valid(b), !wide || data[at+1] == 0 else { break }
                guard tail.count < 1024 else { throw invalid }
                tail.append(b)
                at += unit
            }
            if !tail.isEmpty { result.insert(prefix + String(decoding: tail, as: UTF8.self)) }
        }
        return result
    }

    private static let prefixes = ["com/zvuk/", "com.zvuk.", "ru/dublgis/zvuk/", "ru.dublgis.zvuk.", "Java_com_zvuk_"]
    private static func prefixWord(_ prefix: String, wide: Bool) -> UInt32 {
        GPUByteSearch.word(Data(prefix.utf8.flatMap { wide ? [$0,0] : [$0] }))!
    }

    static func inspect(_ data: Data, path: String, acceleration: GPUByteSearch.Session? = nil) throws -> GISMusicBinaryAudit.FileEvidence {
        let patterns = Array(Set([false,true].flatMap { wide in prefixes.map { prefixWord($0,wide:wide) } })).sorted()
        let mask = acceleration?.mask(data,patterns:patterns)
        func possible(_ prefix: String, _ wide: Bool) -> Bool {
            guard let mask, let index = patterns.firstIndex(of:prefixWord(prefix,wide:wide)) else { return true }
            return mask & (UInt32(1) << index) != 0
        }
        var sdk = Set<String>(), integration = Set<String>(), symbols = Set<String>()
        for wide in [false, true] {
            for prefix in prefixes.dropLast() where possible(prefix,wide) {
                let dotted = prefix.contains(".")
                for name in try tokens(data, prefix: prefix, wide: wide, separators: dotted ? "." : "/") {
                    let normalized = name.replacingOccurrences(of: ".", with: "/")
                    guard !normalized.hasSuffix("/"), !normalized.contains("//") else { continue }
                    let descriptor = "L" + normalized + ";"
                    if normalized.hasPrefix("com/zvuk/") { sdk.insert(descriptor) }
                    else { integration.insert(descriptor) }
                }
            }
            if possible("Java_com_zvuk_",wide) {
                symbols.formUnion(try tokens(data, prefix: "Java_com_zvuk_", wide: wide, separators: ""))
            }
        }
        return .init(path: path, sdkClasses: sdk.sorted(), integrationClasses: integration.sorted(), jniSymbols: symbols.sorted())
    }

    static func scan(root: URL, archive: APKArchive, gpuLog: ((String) -> Void)? = nil,
                     progress: (Int, Int) -> Void) -> GISMusicBinaryAudit {
        // Only read-only diagnostics opt in. Modification callers keep the
        // full existing CPU scan, including all deletion protection checks.
        let acceleration = gpuLog.map { GPUByteSearch.Session(progress:$0) }
        let names = archive.entries.keys.sorted()
        let native = names.filter { $0.hasPrefix("lib/") && $0.hasSuffix(".so") }
        let resources = names.filter { $0 == "resources.arsc" || $0.hasPrefix("res/") || $0.hasPrefix("assets/") }
        let named = resources.filter { $0.lowercased().contains("zvuk") }
        let namedBytes = named.reduce(UInt64(0)) { $0 + (archive.entries[$1]?.size ?? 0) }
        var nativeScanned = 0, resourceScanned = 0
        var nativeEvidence: [GISMusicBinaryAudit.FileEvidence] = [], resourceEvidence: [GISMusicBinaryAudit.FileEvidence] = []
        var resourceNames = Set<String>()
        func result(_ error: String?) -> GISMusicBinaryAudit {
            .init(nativeScanned: nativeScanned, nativeExpected: native.count,
                resourceScanned: resourceScanned, resourceExpected: resources.count,
                nativeEvidence: nativeEvidence, resourceEvidence: resourceEvidence,
                resourceNames: resourceNames.sorted(), sdkNamedFiles: named.count, sdkNamedBytes: namedBytes, error: error)
        }
        do {
            guard !native.isEmpty, resources.contains("resources.arsc"),
                  native.count + resources.count <= 100_000 else { throw invalid }
            let rootPath = root.resolvingSymlinksInPath().path
            var scannedBytes: UInt64 = 0
            for path in native + resources {
                guard let entry = archive.entries[path], entry.size <= UInt64(maxFile),
                      entry.size <= maxTotal - scannedBytes else { throw invalid }
                let url = root.appendingPathComponent(path)
                let values = try url.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true,
                      values.fileSize == Int(entry.size),
                      url.resolvingSymlinksInPath().path == rootPath + "/" + path else {
                    throw PatchError("2ГИС: отсутствует или изменён файл " + path)
                }
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                guard UInt64(data.count) == entry.size else { throw invalid }
                let found = try inspect(data, path: path, acceleration: acceleration)
                let hasEvidence = !found.sdkClasses.isEmpty || !found.integrationClasses.isEmpty || !found.jniSymbols.isEmpty
                if path.hasPrefix("lib/") {
                    nativeScanned += 1
                    if hasEvidence { nativeEvidence.append(found) }
                } else {
                    resourceScanned += 1
                    if hasEvidence { resourceEvidence.append(found) }
                    if path == "resources.arsc" {
                        for wide in [false, true] {
                            resourceNames.formUnion(try tokens(data, prefix: "zvuk_", wide: wide, separators: ""))
                        }
                    }
                }
                scannedBytes += entry.size
                let completed = nativeScanned + resourceScanned
                if completed % 128 == 0 || completed == native.count || completed == native.count + resources.count {
                    progress(completed, native.count + resources.count)
                }
            }
            return result(nil)
        } catch { return result(error.localizedDescription) }
    }
}
