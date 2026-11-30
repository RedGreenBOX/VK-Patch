import Foundation

public struct UniversalSDKBinaryAudit: Codable, Sendable {
    public struct Evidence: Codable, Sendable {
        public let file: String
        public let owner: String
        public let kind: String
    }
    public var nativeExpected = 0
    public var nativeScanned = 0
    public var resourceExpected = 0
    public var resourceScanned = 0
    public var otherExpected = 0
    public var otherScanned = 0
    public var nativeRoots = 0
    public var resourceRoots = 0
    public var bytesScanned: UInt64 = 0
    public var skipped: [String] = []
    public var oversizedTokens = 0
    public var limited = false
    public var examples: [Evidence] = []
    public var complete: Bool {
        !limited && oversizedTokens == 0 && nativeScanned == nativeExpected &&
        resourceScanned == resourceExpected && otherScanned == otherExpected
    }
    public var lines: [String] {
        ["  Строковые ссылки SDK: native \(nativeScanned)/\(nativeExpected), ресурсы/assets \(resourceScanned)/\(resourceExpected), другие файлы \(otherScanned)/\(otherExpected).",
         "  Защищённые типы: native \(nativeRoots), ресурсы/прочие \(resourceRoots); прочитано \(bytesScanned) байт.",
         "  Длинных токенов пропущено \(oversizedTokens); покрытие " + (complete ? "полное в пределах строкового метода" : "неполное") + ".",
         "  ASCII/UTF-16LE и JNI-имена не раскрывают зашифрованные данные, вложенные архивы, числовые resource ID и динамические ссылки. Удаление не разрешается."] +
        examples.prefix(24).map { "  " + $0.file + " → " + $0.owner + " (" + $0.kind + ")" }
    }
}

struct UniversalSDKBinaryScan {
    let audit: UniversalSDKBinaryAudit
    let nativeRoots: Set<String>
    let resourceRoots: Set<String>
}

/// Bounded three-pass byte scanner: ASCII plus UTF-16LE on both alignments.
/// Only known SDK owner names are retained, never arbitrary file strings.
enum UniversalSDKBinaryDependencies {
    static let maxFile: UInt64 = 384*1024*1024
    static let maxTotal: UInt64 = 768*1024*1024
    static let maxFiles = 65_534
    static let maxToken = 4096
    static let maxTokens = 2_000_000
    static let maxExamples = 128

    struct Names {
        let definitions: Set<String>
        let jni: [String:Set<String>]
        init(_ definitions: Set<String>) {
            self.definitions = definitions
            var names: [String:Set<String>] = [:]
            for owner in definitions where owner.hasPrefix("L") && owner.hasSuffix(";") {
                let key = "Java_" + UniversalJNIBridge.mangle(String(owner.dropFirst().dropLast())) + "_"
                names[key,default:[]].insert(owner)
            }
            jni = names
        }
        func match(_ token: String,budget: inout Int) -> Set<String>? {
            var result = Set<String>()
            if token.hasPrefix("Java_") {
                // Check every possible owner/method separator, not one guessed
                // split: escaping and overloads can make names ambiguous.
                var prefix = ""
                for char in token {
                    prefix.append(char)
                    if char == "_" {
                        guard budget > 0 else { return nil }; budget -= 1
                        if prefix.count < token.count,let owners = jni[prefix] { result.formUnion(owners) }
                    }
                }
            }
            if token.contains("/") || token.contains(".") {
                guard let refs = UniversalSDKDependencies.references(token,budget:&budget) else { return nil }
                result.formUnion(refs.intersection(definitions))
            }
            return result
        }
    }

    static func inspect(_ data: Data,names: Names,budget: inout Int,oversized: inout Int) -> Set<String>? {
        var roots = Set<String>()
        func allowed(_ b: UInt8) -> Bool {
            (65...90).contains(b) || (97...122).contains(b) || (48...57).contains(b) ||
            b == 95 || b == 36 || b == 46 || b == 47
        }
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Set<String>? in
            for (step,alignment) in [(1,0),(2,0),(2,1)] {
                var i = alignment
                while i <= bytes.count-step {
                    let start = i
                    var interesting = false
                    while i <= bytes.count-step,allowed(bytes[i]),step == 1 || bytes[i+1] == 0 {
                        let b = bytes[i]
                        if b == 47 || b == 46 || b == 95 { interesting = true }
                        i += step
                    }
                    let length = (i-start)/step
                    if interesting && length >= 8 {
                        guard budget > 0 else { return nil }
                        budget -= 1
                        if length > maxToken { oversized += 1 }
                        else {
                            let token = String(decoding:stride(from:start,to:i,by:step).map { bytes[$0] },as:UTF8.self)
                            guard let found = names.match(token,budget:&budget) else { return nil }
                            roots.formUnion(found)
                        }
                    }
                    if i <= bytes.count-step { i += step }
                }
            }
            return roots
        }
    }

    static func scan(root: URL,archive: APKArchive,definitions: Set<String>,progress: (Int,Int)->Void) -> UniversalSDKBinaryScan {
        let paths = archive.entries.keys.filter {
            $0 != "AndroidManifest.xml" && !APKArchive.isDex($0) && !APKArchive.isSignature($0)
        }.sorted()
        func native(_ path: String) -> Bool { path.hasPrefix("lib/") && path.hasSuffix(".so") }
        func resource(_ path: String) -> Bool { path == "resources.arsc" || path.hasPrefix("res/") || path.hasPrefix("assets/") }
        var audit = UniversalSDKBinaryAudit()
        audit.nativeExpected = paths.filter(native).count
        audit.resourceExpected = paths.filter(resource).count
        audit.otherExpected = paths.count-audit.nativeExpected-audit.resourceExpected
        var nativeRoots = Set<String>(), resourceRoots = Set<String>()
        // With no SDK classes there is no candidate to protect. Avoid the
        // expensive scan, while leaving its coverage explicitly incomplete.
        guard !definitions.isEmpty,paths.count <= maxFiles else {
            audit.limited = !paths.isEmpty
            return .init(audit:audit,nativeRoots:[],resourceRoots:[])
        }
        let names = Names(definitions)
        let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
        var budget = maxTokens, attempted = 0
        for path in paths {
            defer {
                attempted += 1
                if attempted%128 == 0 || attempted == paths.count { progress(attempted,paths.count) }
            }
            let url = root.appendingPathComponent(path)
            guard budget > 0,let entry = archive.entries[path],entry.size <= maxFile,
                  entry.size <= maxTotal-audit.bytesScanned,
                  let info = try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                  info.isRegularFile == true,info.isSymbolicLink != true,info.fileSize == Int(entry.size),
                  Engine.scanPath(url.resolvingSymlinksInPath().path) == rootPath+"/"+path,
                  let bytes = try? Data(contentsOf:url,options:.mappedIfSafe),UInt64(bytes.count) == entry.size else {
                audit.limited = true
                if audit.skipped.count < maxExamples { audit.skipped.append(path) }
                continue
            }
            audit.bytesScanned += entry.size
            guard let roots = inspect(bytes,names:names,budget:&budget,oversized:&audit.oversizedTokens) else {
                audit.limited = true
                if audit.skipped.count < maxExamples { audit.skipped.append(path) }
                continue
            }
            if native(path) { audit.nativeScanned += 1; nativeRoots.formUnion(roots) }
            else {
                if resource(path) { audit.resourceScanned += 1 } else { audit.otherScanned += 1 }
                resourceRoots.formUnion(roots)
            }
            for owner in roots.sorted().prefix(max(0,maxExamples-audit.examples.count)) {
                audit.examples.append(.init(file:path,owner:owner,kind:native(path) ? "native/JNI" : "resource/asset"))
            }
        }
        audit.nativeRoots = nativeRoots.count; audit.resourceRoots = resourceRoots.count
        return .init(audit:audit,nativeRoots:nativeRoots,resourceRoots:resourceRoots)
    }
}
