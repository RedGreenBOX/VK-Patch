import Foundation

/// Bounded, read-only review of possible references to already inert
/// telemetry methods. Absence of a string is never a deletion allowlist.
public struct UniversalTelemetryBinaryAudit: Codable, Sendable {
    public struct Evidence: Codable, Sendable {
        public let file: String
        public let method: String
        public let encoding: String
        public let kind: String
    }
    public var expected = 0
    public var scanned = 0
    public var bytesScanned: UInt64 = 0
    public var limited = false
    public var referencedNames: [String] = []
    public var examples: [Evidence] = []
    public var complete: Bool { !limited && scanned == expected }
    public var lines: [String] {
        ["  Ссылки на методы в файлах APK: \(scanned)/\(expected), имён с совпадениями \(referencedNames.count), прочитано \(bytesScanned) байт.",
         "  Покрытие строкового поиска: " + (complete ? "полное в пределах бюджета" : "неполное") +
            ". Совпадения не доказывают вызов; отсутствие совпадений не разрешает удаление."] +
        examples.prefix(24).map { "  " + $0.file + " → " + $0.method + " (" + $0.kind + ", " + $0.encoding + ")" }
    }
}

enum UniversalTelemetryBinaryReview {
    static let maxFile: UInt64 = 16*1024*1024
    static let maxTotal: UInt64 = 64*1024*1024
    static let maxFiles = 256
    static let maxTokens = 1_000_000
    static let maxToken = 4096
    static let maxExamples = 128

    struct Names {
        let plain: Set<String>
        let encoded: [String:Set<String>]
        init(_ names:Set<String>) {
            plain = names
            var index:[String:Set<String>] = [:]
            for name in names {
                index[UniversalJNIBridge.mangle(name),default:[]].insert(name)
            }
            encoded = index
        }
        /// Exact tokens and possible JNI method suffixes. No class ownership
        /// or signature is inferred from a mangled name.
        func match(_ token:String,budget:inout Int) -> [(String,String)]? {
            var result:[(String,String)] = []
            if plain.contains(token) { result.append((token,"имя метода")) }
            if token.hasPrefix("Java_") {
                let body = token.dropFirst(5)
                // Bound the loop by the number of characters actually visited.
                for i in body.indices where body[i] == "_" {
                    guard budget > 0 else { return nil }; budget -= 1
                    let tail = body[body.index(after:i)...]
                    let short = tail.range(of:"__").map { String(tail[..<$0.lowerBound]) } ?? String(tail)
                    if let matches = encoded[short] {
                        for name in matches.sorted() { result.append((name,"кандидат JNI-имени")) }
                    }
                }
            }
            return result
        }
    }

    static func inspect(_ data:Data,names:Names,budget:inout Int) -> [UniversalTelemetryBinaryAudit.Evidence]? {
        var seen = Set<String>(), found:[UniversalTelemetryBinaryAudit.Evidence] = []
        func allowed(_ b:UInt8) -> Bool {
            (65...90).contains(b) || (97...122).contains(b) || (48...57).contains(b) || b == 95 || b == 36
        }
        return data.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) -> [UniversalTelemetryBinaryAudit.Evidence]? in
            for (step,alignment,encoding) in [(1,0,"ASCII"),(2,0,"UTF-16LE"),(2,1,"UTF-16LE")] {
                var i = alignment
                while i <= bytes.count-step {
                    let start = i
                    while i <= bytes.count-step,allowed(bytes[i]),step == 1 || bytes[i+1] == 0 { i += step }
                    let length = (i-start)/step
                    if length >= 3 {
                        guard budget > 0,length <= maxToken else { return nil }; budget -= 1
                        let token = String(decoding:stride(from:start,to:i,by:step).map{bytes[$0]},as:UTF8.self)
                        guard let matches = names.match(token,budget:&budget) else { return nil }
                        for (name,kind) in matches {
                            let key = name+"|"+encoding+"|"+kind
                            if seen.insert(key).inserted {
                                // Retain every matched name, but no raw strings.
                                found.append(.init(file:"",method:name,encoding:encoding,kind:kind))
                            }
                        }
                    }
                    if i <= bytes.count-step { i += step }
                }
            }
            return found
        }
    }

    static func scan(root:URL,archive:APKArchive?,candidates:[UniversalTelemetryMethods.Candidate]) -> UniversalTelemetryBinaryAudit {
        var audit = UniversalTelemetryBinaryAudit()
        guard !candidates.isEmpty else { return audit }
        guard let archive else { audit.limited = true; return audit }
        let paths = archive.entries.keys.filter {
            $0 != "AndroidManifest.xml" && !APKArchive.isDex($0) && !APKArchive.isSignature($0)
        }.sorted()
        audit.expected = paths.count
        guard candidates.count <= UniversalTelemetryMethods.maxCandidates else { audit.limited = true; return audit }
        let names = Names(Set(candidates.map(\.name)))
        let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
        var budget = maxTokens, referenced = Set<String>()
        for path in paths.prefix(maxFiles) {
            let url = root.appendingPathComponent(path)
            guard budget > 0,let entry = archive.entries[path],entry.size <= maxFile,
                  entry.size <= maxTotal-audit.bytesScanned,
                  let info = try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                  info.isRegularFile == true,info.isSymbolicLink != true,info.fileSize == Int(entry.size),
                  Engine.scanPath(url.resolvingSymlinksInPath().path) == rootPath+"/"+path,
                  let data = try? Data(contentsOf:url,options:.mappedIfSafe),UInt64(data.count) == entry.size else {
                audit.limited = true; continue
            }
            audit.bytesScanned += entry.size
            guard let hits = inspect(data,names:names,budget:&budget) else { audit.limited = true; continue }
            audit.scanned += 1
            for hit in hits {
                referenced.insert(hit.method)
                if audit.examples.count < maxExamples {
                    audit.examples.append(.init(file:path,method:hit.method,encoding:hit.encoding,kind:hit.kind))
                }
            }
        }
        if audit.scanned != audit.expected { audit.limited = true }
        audit.referencedNames = referenced.sorted()
        return audit
    }
}
