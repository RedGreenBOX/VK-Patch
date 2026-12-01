import Foundation

/// Conservative diagnostic evidence. DEX byte matches can be data rather
/// than executable references; runtime-computed resource IDs are not resolved.
public struct GISResourceReferenceAudit: Codable, Sendable {
    public struct FileEvidence: Codable, Sendable, Identifiable {
        public var id: String { path }
        public let path: String
        public let ids: [UInt32]
    }
    public let dex: [FileEvidence]
    public let xml: [FileEvidence]
    public let binaryXMLCount: Int
    public let textXMLCount: Int
    public let resourceFilesScanned: Int
    public let resourceFilesExpected: Int
    public let protectedIDs: [UInt32]
    public let remainingIDs: [UInt32]
    public let reviewFiles: [String]
    public let error: String?
    public var lines: [String] {
        var result = [
            "Звук · DEX: \(dex.count) файлов, числовые совпадения \(Set(dex.flatMap(\.ids)).count) ID",
            "XML: \(binaryXMLCount) бинарных, \(textXMLCount) текстовых; \(Set(xml.flatMap(\.ids)).count) защищённых ID",
            "Файлы ресурсов: \(resourceFilesScanned)/\(resourceFilesExpected)",
            "Таблица + DEX + XML: защищено \(protectedIDs.count) ID, без обнаруженной ссылки \(remainingIDs.count)",
            "Файлы для ручной проверки: \(reviewFiles.count). Это не разрешение на удаление."
        ]
        if let error { result.append("Неполная проверка ссылок: " + error) }
        return result
    }
}

enum GISResourceReferences {
    private static let invalid = PatchError("2ГИС: неподдерживаемая структура XML или неполный набор ресурсов.")
    private static let limit = 32 * 1024 * 1024

    /// Search every byte alignment; this intentionally also finds constants in
    /// field initializers, annotations, arrays and non-code data. Do not equate
    /// this with decoded invoke sites. Protect high16-only IDs separately.
    static func numericMatches(_ data: Data, candidates: Set<UInt32>) -> Set<UInt32> {
        guard data.count >= 4, !candidates.isEmpty else { return [] }
        return data.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            var found = Set<UInt32>()
            for i in 3..<b.count where b[i] == 0x7f {
                let v = UInt32(b[i-3]) | UInt32(b[i-2]) << 8 | UInt32(b[i-1]) << 16 | UInt32(b[i]) << 24
                if candidates.contains(v) { found.insert(v) }
            }
            return found
        }
    }

    /// Parse resource-map IDs and typed values in binary XML. Some AXML text
    /// nodes have an all-zero optional typed value, accepted only there.
    static func binaryXML(_ data: Data, candidates: Set<UInt32>) throws -> Set<UInt32> {
        guard data.count >= 8, data.count <= limit else { throw invalid }
        func h(_ p: Int) -> Int { Int(data[p]) | Int(data[p+1]) << 8 }
        func w(_ p: Int) -> UInt32 { UInt32(h(p)) | UInt32(h(p+2)) << 16 }
        guard h(0) == 3, h(2) == 8, Int(w(4)) == data.count else { throw invalid }
        var found = Set<UInt32>(), p = 8, chunks = 0, depth = 0, roots = 0
        var sawPool = false, sawMap = false
        func protect(_ value: UInt32) {
            if candidates.contains(value) { found.insert(value) }
        }
        while p < data.count {
            guard p <= data.count-8, chunks < 200_000 else { throw invalid }
            chunks += 1
            let kind = h(p), header = h(p+2), size = Int(w(p+4))
            guard header >= 8, size >= header, size <= data.count-p, size % 4 == 0 else { throw invalid }
            let end = p+size, ext = p+header
            func typed(_ at: Int, optional: Bool = false) throws {
                guard at <= end-8 else { throw invalid }
                if optional && h(at) == 0 && w(at) == 0 && w(at+4) == 0 { return }
                guard h(at) == 8, data[at+2] == 0 else { throw invalid }
                if [UInt8(1),2,7,8].contains(data[at+3]) { protect(w(at+4)) }
            }
            switch kind {
            case 1:
                guard !sawPool, depth == 0, header >= 28 else { throw invalid }
                sawPool = true
            case 0x180:
                guard sawPool, !sawMap, depth == 0, header == 8, (end-ext)%4 == 0 else { throw invalid }
                sawMap = true
                for pos in stride(from: ext, to: end, by: 4) { protect(w(pos)) }
            case 0x100,0x101:
                guard sawPool, header == 16, ext <= end-8 else { throw invalid }
            case 0x102:
                guard sawPool, header == 16, ext <= end-20 else { throw invalid }
                let start = h(ext+8), stride = h(ext+10), count = h(ext+12)
                guard start >= 20, stride == 20, start <= end-ext,
                      count <= (end-ext-start)/stride else { throw invalid }
                if depth == 0 { roots += 1 }
                depth += 1
                guard depth <= 256, roots == 1 else { throw invalid }
                for i in 0..<count { try typed(ext+start+i*stride+12) }
            case 0x103:
                guard sawPool, header == 16, ext <= end-8, depth > 0 else { throw invalid }
                depth -= 1
            case 0x104:
                guard sawPool, header == 16, ext <= end-12, depth > 0 else { throw invalid }
                try typed(ext+4, optional: true)
            default: throw invalid
            }
            p = end
        }
        guard sawPool, roots == 1, depth == 0 else { throw invalid }
        return found
    }

    static func names(_ data: Data, resources: [GISResourceAudit.Resource]) -> Set<UInt32> {
        // Conservative substring matching of plain XML and dynamic name
        // literals; the input is bounded. UTF-16LE names are included.
        var result = Set<UInt32>()
        for item in resources {
            let utf8 = Data(item.name.utf8)
            let wide = item.name.data(using: .utf16LittleEndian) ?? Data()
            if !utf8.isEmpty && (data.range(of: utf8) != nil || (!wide.isEmpty && data.range(of: wide) != nil)) {
                result.insert(item.id)
            }
        }
        return result
    }

    static func resolve(table: GISResourceAudit, roots: Set<UInt32>) -> Set<UInt32> {
        let map = Dictionary(uniqueKeysWithValues: table.sdkResources.map { ($0.id,$0) })
        var seen = roots.intersection(map.keys)
        seen.formUnion(table.sdkResources.filter(\.tableProtected).map(\.id))
        // const/high16 can represent these without storing all four bytes.
        seen.formUnion(map.keys.filter { $0 & 0xffff == 0 })
        var queue = Array(seen), i = 0
        while i < queue.count {
            let id = queue[i]; i += 1
            for target in map[id]?.references ?? [] where map[target] != nil {
                if seen.insert(target).inserted { queue.append(target) }
            }
        }
        return seen
    }

    static func scan(apk: URL, archive: APKArchive, root: URL, table: GISResourceAudit,
                     progress: (Int,Int) -> Void) -> GISResourceReferenceAudit {
        let candidates = Set(table.sdkResources.map(\.id))
        let paths = archive.entries.keys.filter { $0.hasPrefix("res/") }.sorted()
        var dex: [GISResourceReferenceAudit.FileEvidence] = [], xml: [GISResourceReferenceAudit.FileEvidence] = []
        var binaryCount = 0, textCount = 0, scanned = 0
        var roots = Set<UInt32>()
        func result(_ error: String?) -> GISResourceReferenceAudit {
            let protected = resolve(table: table, roots: roots)
            let complete = error == nil && scanned == paths.count && dex.count == archive.dex.count
            let blockedFiles = Set(table.sdkResources.filter { protected.contains($0.id) }.flatMap(\.files))
            return .init(dex: dex, xml: xml, binaryXMLCount: binaryCount, textXMLCount: textCount,
                resourceFilesScanned: scanned, resourceFilesExpected: paths.count,
                protectedIDs: protected.sorted(), remainingIDs: complete ? candidates.subtracting(protected).sorted() : [],
                reviewFiles: complete ? table.reviewFiles.filter { !blockedFiles.contains($0) } : [],
                error: error)
        }
        do {
            guard table.error == nil, !candidates.isEmpty, table.sdkResources.allSatisfy({ $0.references != nil }),
                  paths.count <= 100_000, archive.dex.count <= 32 else { throw invalid }
            for path in archive.dex.sorted() {
                let data = try APKInspector.readDEX(apk,name:path,maxBytes:GISMusicDEX.maxDexBytes,expectedSize:archive.entries[path]?.size)
                guard UInt64(data.count) == archive.entries[path]?.size, data.count >= 112,
                      data.prefix(4).elementsEqual([0x64,0x65,0x78,0x0a]) else { throw invalid }
                let found = numericMatches(data, candidates: candidates)
                roots.formUnion(found)
                dex.append(.init(path: path, ids: found.sorted()))
            }
            let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
            var total: UInt64 = 0
            for path in ["AndroidManifest.xml"] + paths {
                let url = root.appendingPathComponent(path)
                let info = try url.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                guard info.isRegularFile == true, info.isSymbolicLink != true,
                      let size = info.fileSize, size >= 0, size <= limit,
                      UInt64(size) <= 256*1024*1024-total,
                      Engine.scanPath(url.resolvingSymlinksInPath().path) == rootPath + "/" + path,
                      path == "AndroidManifest.xml" || UInt64(size) == archive.entries[path]?.size else { throw invalid }
                total += UInt64(size)
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                guard data.count == size else { throw invalid }
                var found = Set<UInt32>()
                if data.prefix(4).elementsEqual([3,0,8,0]) {
                    found = try binaryXML(data, candidates: candidates)
                    binaryCount += 1
                } else if path == "AndroidManifest.xml" || path.lowercased().hasSuffix(".xml") {
                    // Plain XML in APKs (e.g. keep directives) may contain
                    // name-based references. Never expand entities.
                    guard String(data: data, encoding: .utf8) != nil else { throw invalid }
                    found = names(data, resources: table.sdkResources)
                    textCount += 1
                }
                // Also preserve numeric matches in binary resource payloads,
                // including non-XML files. Count actual typed XML separately.
                if !found.isEmpty { xml.append(.init(path: path, ids: found.sorted())) }
                roots.formUnion(found)
                roots.formUnion(numericMatches(data, candidates: candidates))
                if path != "AndroidManifest.xml" {
                    scanned += 1
                    if scanned % 256 == 0 || scanned == paths.count { progress(scanned, paths.count) }
                }
            }
            return result(nil)
        } catch { return result(error.localizedDescription) }
    }
}
