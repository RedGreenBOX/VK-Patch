import Foundation

/// Inventory of the actual resource table, not a string-prefix count.
public struct GISResourceAudit: Codable, Sendable {
    public struct Kind: Codable, Sendable, Identifiable {
        public var id: String { name }
        public let name: String
        public let count: Int
    }
    public struct Resource: Codable, Sendable, Identifiable {
        public let id: UInt32
        public let name: String
        public let type: String
        public let variants: Int
        public let tableProtected: Bool
        public let files: [String]
        public let references: [UInt32]?
    }
    public let resourceCount: Int
    public let variantCount: Int
    public let complexVariants: Int
    public let sdkResources: [Resource]
    public let kinds: [Kind]
    public let directExternalRoots: Int
    public let protectedByTable: Int
    public let resourceFiles: Int
    public let referencedFiles: Int
    public let missingFiles: [String]
    public let unregisteredFiles: [String]
    public let sdkOnlyFiles: Int
    public let sdkOnlyBytes: UInt64
    public let sharedFiles: Int
    public let reviewFiles: [String]
    public let error: String?
    public var lines: [String] {
        var lines = [
            "resources.arsc: \(resourceCount) ID · \(variantCount) вариантов · \(complexVariants) сложных записей",
            "Звук: \(sdkResources.count) именованных ID · \(directExternalRoots) внешних корней · \(protectedByTable) защищено таблицей",
            "Файлы res/: \(referencedFiles)/\(resourceFiles) зарегистрировано · отсутствует \(missingFiles.count) · без записи \(unregisteredFiles.count)",
            "Файлы только SDK: \(sdkOnlyFiles) (\(sdkOnlyBytes) байт распакованных) · совместные: \(sharedFiles)",
            "Кандидаты только для проверки по таблице: \(reviewFiles.count). Файлы не удаляются."
        ]
        if let error { lines.append("Разбор таблицы неполный: " + error) }
        return lines
    }
}

enum GISResourceTable {
    private static let invalid = PatchError("Неподдерживаемая или повреждённая таблица resources.arsc.")
    private static let maxBytes = 32 * 1024 * 1024

    private struct Chunk {
        let start: Int
        let header: Int
        let end: Int
        let kind: Int
    }
    private struct Reader {
        let bytes: Data
        func h(_ p: Int) -> Int { Int(bytes[p]) | (Int(bytes[p+1]) << 8) }
        func w(_ p: Int) -> Int { h(p) | (h(p+2) << 16) }
        func chunk(_ at: Int, limit: Int) throws -> Chunk {
            guard at >= 0, limit <= bytes.count, at <= limit - 8 else { throw invalid }
            let header = h(at+2), size = w(at+4)
            guard header >= 8, size >= header, size <= limit-at, size % 4 == 0 else { throw invalid }
            return Chunk(start: at, header: header, end: at+size, kind: h(at))
        }
        func children(_ chunk: Chunk) throws -> [Chunk] {
            var result: [Chunk] = [], at = chunk.start + chunk.header
            while at < chunk.end {
                let c = try self.chunk(at, limit: chunk.end)
                result.append(c); at = c.end
                guard result.count <= 10_000 else { throw invalid }
            }
            return result
        }
        func pool(_ c: Chunk) throws -> [String] {
            guard c.kind == 1, c.header >= 28 else { throw invalid }
            let p = c.start, count = w(p+8), styles = w(p+12), flags = w(p+16)
            let relative = w(p+20), styleStart = w(p+24)
            guard count <= 200_000, styles <= 200_000,
                  relative >= c.header + 4*(count+styles), relative <= c.end-p,
                  styleStart == 0 || (styleStart >= relative && styleStart <= c.end-p) else { throw invalid }
            let base = p+relative, limit = styleStart == 0 ? c.end : p+styleStart
            var strings: [String] = []
            strings.reserveCapacity(count)
            var budget = maxBytes
            for i in 0..<count {
                let offset = w(p+c.header+i*4)
                guard offset < limit-base else { throw invalid }
                var at = base+offset
                func length8() throws -> Int {
                    guard at < limit else { throw invalid }
                    let n = Int(bytes[at]); at += 1
                    if n & 128 == 0 { return n }
                    guard at < limit else { throw invalid }
                    let v = ((n & 127) << 8) | Int(bytes[at]); at += 1; return v
                }
                if flags & 256 != 0 {
                    _ = try length8()
                    let n = try length8()
                    guard n < limit-at, n <= budget, bytes[at+n] == 0 else { throw invalid }
                    budget -= n
                    // Android may use modified UTF-8 for display text. Names
                    // and paths of interest are ASCII; do not rewrite strings.
                    strings.append(String(decoding: bytes[at..<at+n], as: UTF8.self))
                } else {
                    guard at <= limit-2 else { throw invalid }
                    var n = h(at); at += 2
                    if n & 32768 != 0 {
                        guard at <= limit-2 else { throw invalid }
                        n = ((n & 32767) << 16) | h(at); at += 2
                    }
                    guard n <= (limit-at-2)/2, limit-at >= 2,
                          2*n <= budget, h(at+2*n) == 0 else { throw invalid }
                    budget -= 2*n
                    strings.append(String(decoding: (0..<n).map { UInt16(h(at+2*$0)) }, as: UTF16.self))
                }
            }
            return strings
        }
    }
    private struct Entry {
        let name: String
        let type: String
        var variants = 0
        var references = Set<UInt32>()
        var files = Set<String>()
    }

    static func inspect(_ data: Data, files: [String: UInt64], matches: (String) -> Bool = { $0.hasPrefix("zvuk_") }) throws -> GISResourceAudit {
        guard data.count >= 12, data.count <= maxBytes else { throw invalid }
        let r = Reader(bytes: data)
        let root = try r.chunk(0, limit: data.count)
        guard root.kind == 2, root.header >= 12, root.end == data.count else { throw invalid }
        let top = try r.children(root)
        let packages = top.filter { $0.kind == 0x200 }
        let pools = top.filter { $0.kind == 1 }
        guard packages.count == 1, r.w(8) == 1, pools.count == 1, top.count == 2,
              let package = packages.first, let global = pools.first, package.header == 288 else { throw invalid }
        let strings = try r.pool(global)
        let p = package.start, packageID = r.w(p+8)
        guard packageID == 0x7f, r.w(p+284) == 0 else { throw invalid }
        let chunks = try r.children(package)
        let typeOffset = r.w(p+268), keyOffset = r.w(p+276)
        guard let typeChunk = chunks.first(where: { $0.start-p == typeOffset }),
              let keyChunk = chunks.first(where: { $0.start-p == keyOffset }),
              typeOffset != keyOffset else { throw invalid }
        let types = try r.pool(typeChunk), keys = try r.pool(keyChunk)
        var entries: [UInt32: Entry] = [:]
        var variants = 0, complex = 0, valueBudget = 2_000_000, offsetBudget = 2_000_000
        for c in chunks {
            if c.kind == 1 || c.kind == 0x202 { continue }
            guard c.kind == 0x201, c.header >= 24 else { throw invalid }
            let q = c.start, type = Int(data[q+8]), encoding = Int(data[q+9])
            let count = r.w(q+12), start = r.w(q+16)
            let stride = encoding == 2 ? 2 : 4
            guard (0...2).contains(encoding), type > 0, type <= types.count, type <= 255,
                  count <= 65_536, count <= offsetBudget, start >= c.header+stride*count,
                  start <= c.end-q, r.w(q+20) >= 4, r.w(q+20) <= c.header-20 else { throw invalid }
            offsetBudget -= count
            let base = q+start
            var previous = -1, occupied: [(Int,Int)] = []
            for i in 0..<count {
                let pos = q+c.header+stride*i
                let index: Int, offset: Int
                if encoding == 1 {
                    index = r.h(pos); offset = r.h(pos+2)*4
                    guard index > previous else { throw invalid }
                    previous = index
                } else if encoding == 2 {
                    let v = r.h(pos)
                    if v == 0xffff { continue }
                    index = i; offset = v*4
                } else {
                    let v = r.w(pos)
                    if v == 0xffffffff { continue }
                    index = i; offset = v
                }
                guard offset % 4 == 0, offset <= c.end-base-8 else { throw invalid }
                let e = base+offset, size = r.h(e), flags = r.h(e+2)
                let compact = flags & 8 != 0
                let key = compact ? size : r.w(e+4)
                guard key < keys.count else { throw invalid }
                if compact {
                    guard flags & 0x00f1 == 0 else { throw invalid }
                } else {
                    guard flags & ~7 == 0, size == (flags & 1 == 0 ? 8 : 16),
                          size <= c.end-e else { throw invalid }
                }
                let id = UInt32(packageID << 24 | type << 16 | index)
                var entry = entries[id] ?? Entry(name: keys[key], type: types[type-1])
                guard entry.name == keys[key], entry.type == types[type-1] else { throw invalid }
                func payloadValue(_ kind: UInt8,_ payload: Int) throws {
                    guard valueBudget > 0 else { throw invalid }
                    valueBudget -= 1
                    if kind == 3 {
                        guard payload < strings.count else { throw invalid }
                        let s = strings[payload]
                        if s.hasPrefix("res/") { entry.files.insert(s) }
                    } else if [UInt8(1),2,7,8].contains(kind), payload != 0 {
                        entry.references.insert(UInt32(payload))
                    }
                }
                func value(_ v: Int) throws {
                    guard v <= c.end-8, r.h(v) == 8, data[v+2] == 0 else { throw invalid }
                    try payloadValue(data[v+3],r.w(v+4))
                }
                if compact {
                    try payloadValue(UInt8(flags>>8),r.w(e+4))
                    occupied.append((e,e+8))
                } else if flags & 1 != 0 {
                    let parent = r.w(e+8), n = r.w(e+12)
                    if parent != 0 { entry.references.insert(UInt32(parent)) }
                    guard n <= (c.end-e-size)/12, n <= valueBudget else { throw invalid }
                    for j in 0..<n {
                        let map = e+size+12*j
                        entry.references.insert(UInt32(r.w(map)))
                        try value(map+4)
                    }
                    complex += 1
                    occupied.append((e,e+size+12*n))
                } else {
                    try value(e+size)
                    occupied.append((e,e+size+8))
                }
                entry.variants += 1; variants += 1
                guard variants <= 500_000 else { throw invalid }
                entries[id] = entry
            }
            let sorted = occupied.sorted { $0.0 < $1.0 }
            guard zip(sorted,sorted.dropFirst()).allSatisfy({ $0.0.1 <= $0.1.0 }) else { throw invalid }
        }
        guard !entries.isEmpty else { throw invalid }
        let sdk = Set(entries.filter { matches($0.value.name) }.keys)
        var owners: [String: Set<UInt32>] = [:], roots = Set<UInt32>()
        for (id,entry) in entries {
            for path in entry.files { owners[path,default: []].insert(id) }
            if !sdk.contains(id) { roots.formUnion(entry.references.intersection(sdk)) }
        }
        var protected = roots, queue = Array(roots), index = 0
        while index < queue.count {
            let id = queue[index]; index += 1
            for target in entries[id]?.references ?? [] where sdk.contains(target) {
                if protected.insert(target).inserted { queue.append(target) }
            }
        }
        let registered = Set(owners.keys), existing = Set(files.keys)
        let missing = registered.subtracting(existing).sorted()
        let unregistered = existing.subtracting(registered).sorted()
        let only = owners.filter { !$0.value.isEmpty && $0.value.isSubset(of: sdk) }
        let shared = owners.filter { !$0.value.isDisjoint(with: sdk) && !$0.value.isSubset(of: sdk) }
        let records = sdk.sorted().compactMap { id -> GISResourceAudit.Resource? in
            guard let e = entries[id] else { return nil }
            return .init(id: id, name: e.name, type: e.type, variants: e.variants,
                         tableProtected: protected.contains(id), files: e.files.sorted(), references: e.references.sorted())
        }
        let kinds = Dictionary(grouping: records, by: \.type).map {
            GISResourceAudit.Kind(name: $0.key, count: $0.value.count)
        }.sorted { $0.name < $1.name }
        return .init(resourceCount: entries.count, variantCount: variants, complexVariants: complex,
            sdkResources: records, kinds: kinds, directExternalRoots: roots.count, protectedByTable: protected.count,
            resourceFiles: existing.count, referencedFiles: registered.intersection(existing).count,
            missingFiles: missing, unregisteredFiles: unregistered, sdkOnlyFiles: only.count,
            sdkOnlyBytes: only.keys.reduce(UInt64(0)) { $0 + (files[$1] ?? 0) },
            sharedFiles: shared.count,
            reviewFiles: missing.isEmpty ? only.filter { $0.value.isDisjoint(with: protected) }.keys.sorted() : [],
            error: missing.isEmpty ? nil : "В APK отсутствуют зарегистрированные файлы ресурсов.")
    }

    static func audit(apk: URL, archive: APKArchive) -> GISResourceAudit {
        let files = archive.entries.filter { $0.key.hasPrefix("res/") }.mapValues(\.size)
        do {
            let data = try APKInspector.readEntry(apk, name: "resources.arsc", maxBytes: maxBytes)
            return try inspect(data, files: files)
        } catch {
            return .init(resourceCount: 0, variantCount: 0, complexVariants: 0, sdkResources: [],
                kinds: [], directExternalRoots: 0, protectedByTable: 0, resourceFiles: files.count,
                referencedFiles: 0, missingFiles: [], unregisteredFiles: [], sdkOnlyFiles: 0,
                sdkOnlyBytes: 0, sharedFiles: 0, reviewFiles: [], error: error.localizedDescription)
        }
    }
}


// General read-only icon lookup. Unlike the SDK audit, this supports dense,
// sparse and offset16 tables and does not require the 2GIS resource namespace.
extension GISResourceTable {
    static func iconValues(_ data: Data) throws -> [UInt32: [APKIconLookup.Variant]] {
        guard data.count >= 12, data.count <= maxBytes else { throw invalid }
        let r = Reader(bytes: data)
        let root = try r.chunk(0, limit: data.count)
        guard root.kind == 2, root.header >= 12, root.end == data.count else { throw invalid }
        let top = try r.children(root)
        guard let global = top.first(where: { $0.kind == 1 }) else { throw invalid }
        let strings = try r.pool(global)
        var result: [UInt32: [APKIconLookup.Variant]] = [:]
        var budget = 500_000
        for pkg in top where pkg.kind == 0x200 {
            guard pkg.header >= 284 else { throw invalid }
            let packageID = r.w(pkg.start+8)
            let typeOffset = pkg.header >= 288 ? r.w(pkg.start+284) : 0
            guard (1...255).contains(packageID), typeOffset <= 254 else { throw invalid }
            for c in try r.children(pkg) where c.kind == 0x201 {
                guard c.header >= 24 else { throw invalid }
                let q = c.start, kind = Int(data[q+8]) + typeOffset, flags = Int(data[q+9])
                let count = r.w(q+12), start = r.w(q+16), config = r.w(q+20)
                guard (1...255).contains(kind), count <= 65_536,
                      config >= 4, config <= c.header-20, flags & ~3 == 0,
                      flags != 3 else { throw invalid }
                let stride = flags & 2 != 0 ? 2 : 4
                guard start >= c.header+stride*count, start <= c.end-q,
                      count <= budget else { throw invalid }
                budget -= count
                let density = config >= 16 ? r.h(q+34) : 0
                let base = q+start
                for i in 0..<count {
                    let pos = q+c.header+i*stride
                    let index: Int, offset: Int
                    if flags & 1 != 0 {
                        index = r.h(pos); offset = r.h(pos+2)*4
                    } else if flags & 2 != 0 {
                        let value = r.h(pos)
                        if value == 0xffff { continue }
                        index = i; offset = value*4
                    } else {
                        let value = r.w(pos)
                        if value == 0xffffffff { continue }
                        index = i; offset = value
                    }
                    guard offset % 4 == 0, offset <= c.end-base-8 else { throw invalid }
                    let e = base+offset, size = r.h(e), entryFlags = r.h(e+2)
                    if entryFlags & 1 != 0 { continue }
                    let valueType: UInt8, payload: Int
                    if entryFlags & 8 != 0 {
                        // AOSP ResTable_entry::Compact: key u16, flags/type
                        // u16, inline u32 value; no trailing Res_value.
                        valueType = UInt8(entryFlags >> 8)
                        payload = r.w(e+4)
                    } else {
                        guard size == 8, e <= c.end-16, r.h(e+8) == 8, data[e+10] == 0 else { throw invalid }
                        valueType = data[e+11]; payload = r.w(e+12)
                    }
                    let value: APKIconLookup.Value
                    switch valueType {
                    case 1,7:
                        guard payload != 0 else { continue }
                        value = .reference(UInt32(payload))
                    case 3:
                        guard payload < strings.count else { throw invalid }
                        let path = strings[payload]
                        guard path.hasPrefix("res/") else { continue }
                        value = .file(path)
                    case 0x1c:
                        value = .color(UInt32(payload))
                    case 0x1d:
                        value = .color(UInt32(payload) | 0xff000000)
                    case 0x1e:
                        let v = UInt32(payload)
                        value = .color(((v>>12)&15)*17<<24 | ((v>>8)&15)*17<<16 | ((v>>4)&15)*17<<8 | (v&15)*17)
                    case 0x1f:
                        let v = UInt32(payload)
                        value = .color(0xff000000 | ((v>>8)&15)*17<<16 | ((v>>4)&15)*17<<8 | (v&15)*17)
                    default: continue
                    }
                    let id = UInt32(packageID << 24 | kind << 16 | index)
                    let variant = APKIconLookup.Variant(density: density, value: value)
                    if !(result[id] ?? []).contains(variant) {
                        result[id,default: []].append(variant)
                    }
                }
            }
        }
        return result
    }

    /// Bounded typed binary XML for the icon renderer. Never expands XML
    /// entities or executes resources. Rejects mismatched nesting and attributes.
    static func drawableNodes(_ data: Data) throws -> [APKVectorDrawable.Node] {
        guard data.count >= 8, data.count <= 512*1024 else { throw invalid }
        let r = Reader(bytes:data)
        let root = try r.chunk(0,limit:data.count)
        guard root.kind == 3, root.header == 8, root.end == data.count else { throw invalid }
        let chunks = try r.children(root)
        guard let pool = chunks.first(where:{$0.kind == 1}) else { throw invalid }
        let strings = try r.pool(pool)
        var nodes: [APKVectorDrawable.Node] = [], stack: [String] = []
        var roots = 0
        for c in chunks {
            if c.kind == 0x103 {
                let e = c.start+c.header
                guard c.header == 16, e <= c.end-8, r.w(e+4) < strings.count,
                      stack.last == strings[r.w(e+4)] else { throw invalid }
                stack.removeLast()
                nodes.append(.init(name:strings[r.w(e+4)],attributes:[:],end:true))
                continue
            }
            guard c.kind == 0x102 else { continue }
            let e = c.start+c.header
            guard c.header == 16, e <= c.end-20, r.w(e+4) < strings.count else { throw invalid }
            let name = strings[r.w(e+4)]
            if stack.isEmpty { roots += 1; guard roots == 1 else { throw invalid } }
            let start = r.h(e+8), stride = r.h(e+10), count = r.h(e+12)
            guard start >= 20, stride >= 20, start <= c.end-e, count <= 64,
                  count <= (c.end-e-start)/stride, stack.count < 32, nodes.count < 2048 else { throw invalid }
            var attrs: [String:APKVectorDrawable.Attribute] = [:]
            for i in 0..<count {
                let a = e+start+i*stride, ns = r.w(a), key = r.w(a+4)
                guard key < strings.count, r.h(a+12) == 8, data[a+14] == 0 else { throw invalid }
                // Android namespace only; unknown custom attributes cannot
                // override standard drawing parameters.
                if ns != 0xffffffff {
                    guard ns < strings.count else { throw invalid }
                    if strings[ns] != "http://schemas.android.com/apk/res/android" { continue }
                } else { continue }
                let type = data[a+15], value = UInt32(r.w(a+16))
                let text: String?
                if type == 3 {
                    guard Int(value) < strings.count else { throw invalid }
                    text = strings[Int(value)]
                } else { text = nil }
                guard attrs[strings[key]] == nil else { throw invalid }
                attrs[strings[key]] = .init(type:type,value:value,text:text)
            }
            nodes.append(.init(name:name,attributes:attrs,end:false))
            stack.append(name)
        }
        guard stack.isEmpty, roots == 1 else { throw invalid }
        return nodes
    }

    /// Extract drawable references from binary adaptive-icon/bitmap wrappers.
    /// No vector/path execution or arbitrary XML expansion.
    static func iconXML(_ data: Data) throws -> [String: APKIconLookup.Value] {
        guard data.count >= 8, data.count <= 512*1024 else { throw invalid }
        let r = Reader(bytes: data)
        let root = try r.chunk(0, limit: data.count)
        guard root.kind == 3, root.header == 8, root.end == data.count else { throw invalid }
        let chunks = try r.children(root)
        guard let pool = chunks.first(where: { $0.kind == 1 }) else { throw invalid }
        let strings = try r.pool(pool)
        var depth = 0, rootName = "", result: [String: APKIconLookup.Value] = [:]
        for c in chunks {
            if c.kind == 0x103 { depth -= 1; guard depth >= 0 else { throw invalid }; continue }
            guard c.kind == 0x102 else { continue }
            let e = c.start+c.header
            guard c.header == 16, e <= c.end-20 else { throw invalid }
            let nodeIndex = r.w(e+4)
            guard nodeIndex < strings.count else { throw invalid }
            let node = strings[nodeIndex]
            if depth == 0 { rootName = node }
            let start = r.h(e+8), stride = r.h(e+10), count = r.h(e+12)
            guard start >= 20, stride >= 20, start <= c.end-e, count <= (c.end-e-start)/stride else { throw invalid }
            if (rootName == "adaptive-icon" && depth == 1 && ["foreground","background"].contains(node)) ||
                (rootName == "bitmap" && depth == 0) {
                for i in 0..<count {
                    let a = e+start+i*stride, name = r.w(a+4)
                    guard name < strings.count, r.h(a+12) == 8 else { throw invalid }
                    guard strings[name] == (rootName == "bitmap" ? "src" : "drawable") else { continue }
                    let type = data[a+15], payload = UInt32(r.w(a+16))
                    let key = rootName == "bitmap" ? "bitmap" : node
                    if type == 1 || type == 7 { result[key] = .reference(payload) }
                    else if (0x1c...0x1f).contains(type) { result[key] = .color(payload) }
                }
            }
            depth += 1
            guard depth <= 64 else { throw invalid }
        }
        guard depth == 0 else { throw invalid }
        return result
    }
}
