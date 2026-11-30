import Foundation

public struct UniversalNativeAudit: Codable, Sendable {
    public struct Import: Codable, Sendable {
        public let name: String
        public let category: PrivacyCategory
        public let symbolOffset: Int
        public let relocationSlots: [UInt64]
        public let relocationCount: Int
    }
    public struct ExportSymbol: Codable, Sendable {
        public let name: String
        public let functionVA: UInt64
    }
    public struct Library: Codable, Sendable {
        public let path: String
        public let dynamicSymbols: Int
        public let importedFunctions: Int
        public let jniExports: Int
        public let jniExamples: [String]
        public let exportSymbols: [ExportSymbol]?
        public let exportSymbolsLimited: Bool?
        public let imports: [Import]
        public let xrefCandidates: Int
        public let xrefFeatures: [GISNativeAudit.Feature]?
        public let xrefScanned: Bool
        public let xrefTruncated: Bool
        public let links: UniversalNativeLinks?
        public var callGraph: UniversalNativeGraphAudit? = nil
        public let error: String?
    }
    public var expectedARM64 = 0
    public var libraries: [Library] = []
    public var skipped: [String] = []
    public var bridge: UniversalJNIBridgeAudit?
    public var lines: [String] {
        let parsed = libraries.filter { $0.error == nil }
        var result = ["ELF ARM64: разобрано \(parsed.count)/\(expectedARM64) библиотек, ошибок \(libraries.count-parsed.count), пропущено \(skipped.count).",
                      "Импорты: \(parsed.reduce(0) { $0 + $1.importedFunctions }); экспорт JNI: \(parsed.reduce(0) { $0 + $1.jniExports }); кандидаты ссылок на строки: \(parsed.reduce(0) { $0 + $1.xrefCandidates }).",
                      "Импорт, релокация и адресная ссылка не доказывают вызов или поток данных. Таблицы JNI и прямые BL — кандидаты; динамический класс Java и реальное исполнение не установлены."]
        for item in libraries {
            if let error = item.error { result.append(item.path + ": " + error); continue }
            result.append(item.path + ": dynsym \(item.dynamicSymbols), JNI \(item.jniExports), профильные импорты \(item.imports.count), ссылки \(item.xrefScanned ? String(item.xrefCandidates) : "не проверены")" + (item.xrefTruncated ? " (лимит)" : ""))
            result.append(contentsOf:item.links?.lines ?? [])
            result.append(contentsOf:item.callGraph?.lines ?? [])
            for name in item.jniExamples.prefix(8) { result.append("  JNI: " + name) }
            for feature in item.xrefFeatures ?? [] {
                result.append("  " + feature.key + ": " + String(feature.references.count) + " кандидатов ADRP/ADD" + (feature.truncated ? " (лимит)" : ""))
            }
        }
        result.append(contentsOf:bridge?.lines ?? [])
        for path in skipped.prefix(32) { result.append("  ELF пропущен: " + path) }
        return result
    }
}

/// Read-only ELF64/AArch64 diagnostics. Never author native patches.
/// Section-based dynsym and RELA are deliberately distinguished from a
/// complete dynamic loader inventory. No claim is made for absent sections.
enum UniversalNativeELF {
    static let maxBytes = 384 * 1024 * 1024
    static let totalBytes = 768 * 1024 * 1024
    static let maxXrefBytes = 32 * 1024 * 1024
    static let totalXrefBytes = 64 * 1024 * 1024
    static let maxLibraries = 256
    static let maxExports = 4096
    private static let invalid = PatchError("ELF64: отсутствует или повреждена поддерживаемая таблица секций/dynsym/RELA.")
    static let functions: [String:PrivacyCategory] = [
        "AAudio_createStreamBuilder":.microphone, "AAudioStreamBuilder_setDirection":.microphone,
        "AAudioStream_read":.microphone, "AAudioStream_requestStart":.microphone,
        "SL_IID_RECORD":.microphone,
        "ACameraManager_openCamera":.camera, "ACameraManager_getCameraIdList":.camera,
        "ASensorManager_getSensorList":.sensors, "ASensorManager_getDefaultSensor":.sensors,
        "ASensorEventQueue_enableSensor":.sensors, "ASensorEventQueue_getEvents":.sensors,
        "__system_property_get":.identifiers,
        "__system_property_read_callback":.identifiers, "getifaddrs":.vpn, "if_nametoindex":.vpn,
        "if_indextoname":.vpn, "getnameinfo":.networkTransfer, "getaddrinfo":.networkTransfer,
        "connect":.networkTransfer, "send":.networkTransfer, "sendto":.networkTransfer,
        "sendmsg":.networkTransfer, "SSL_write":.networkTransfer, "SSL_write_ex":.networkTransfer,
        "curl_easy_perform":.networkTransfer, "curl_multi_perform":.networkTransfer,
        "AAssetManager_open":.filesMedia, "opendir":.filesMedia, "readdir":.filesMedia,
        "open":.filesMedia, "openat":.filesMedia
    ]
    private struct Section {
        let type: UInt32
        let flags: UInt64
        let address: UInt64
        let offset: Int
        let size: Int
        let link: Int
        let entry: Int
    }
    private struct Symbol {
        let index: Int
        let name: String
        let offset: Int
        let category: PrivacyCategory
    }

    static func inspect(_ data: Data, path: String, xrefKeys: [String], scanXrefs: Bool) throws -> UniversalNativeAudit.Library {
        guard data.count >= 64, data.count <= maxBytes else { throw invalid }
        let loads = try GISNativeScanner.segments(data)
        let parsed = try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> (Int,Int,Int,[String],[UniversalNativeAudit.Import],UniversalNativeJNI.RelativeIndex,Set<UInt64>,[UniversalNativeAudit.ExportSymbol]) in
            func u16(_ i: Int) -> UInt16 { UInt16(littleEndian:bytes.loadUnaligned(fromByteOffset:i,as:UInt16.self)) }
            func u32(_ i: Int) -> UInt32 { UInt32(littleEndian:bytes.loadUnaligned(fromByteOffset:i,as:UInt32.self)) }
            func u64(_ i: Int) -> UInt64 { UInt64(littleEndian:bytes.loadUnaligned(fromByteOffset:i,as:UInt64.self)) }
            guard u16(16) == 3, u32(20) == 1, u16(52) == 64, u16(58) == 64 else { throw invalid }
            let start = u64(40), count = Int(u16(60))
            guard count > 0, count <= 4096, start >= 64, start <= UInt64(data.count),
                  UInt64(count*64) <= UInt64(data.count)-start else { throw invalid }
            var sections: [Section] = []
            for i in 0..<count {
                let p = Int(start)+i*64, type = u32(p+4), off = u64(p+24), size = u64(p+32), entry = u64(p+56)
                guard off <= UInt64(data.count), size <= UInt64(Int.max), entry <= UInt64(Int.max),
                      type == 8 || size <= UInt64(data.count)-off else { throw invalid }
                sections.append(.init(type:type,flags:u64(p+8),address:u64(p+16),offset:Int(off),
                                      size:Int(size),link:Int(u32(p+40)),entry:Int(entry)))
            }
            func mapped(_ section: Section) -> Bool {
                guard section.flags & 2 != 0, section.size > 0 else { return false }
                return loads.contains { segment in
                    let delta = section.offset - segment.offset
                    return delta >= 0 && delta <= segment.length && section.size <= segment.length-delta &&
                        section.address == segment.va+UInt64(delta) && segment.flags & 4 != 0
                }
            }
            let indices = sections.indices.filter { sections[$0].type == 11 }
            guard indices.count == 1, let idx = indices.first else { throw invalid }
            let symbols = sections[idx]
            guard symbols.entry == 24, symbols.size % 24 == 0, mapped(symbols),
                  symbols.link < sections.count, symbols.link != idx else { throw invalid }
            let strings = sections[symbols.link], n = symbols.size/24
            guard strings.type == 3, mapped(strings), n > 0, n <= 500_000,
                  bytes[strings.offset] == 0 else { throw invalid }
            var nameBudget = 32 * 1024 * 1024
            var jniTargets = Set<UInt64>()
            var exportSymbols: [UniversalNativeAudit.ExportSymbol] = []
            var imports: [Int:Symbol] = [:], allImports = 0, jniCount = 0, jniExamples: [String] = []
            for i in 0..<n {
                let at = symbols.offset+i*24
                let nameOff = Int(u32(at)), info = bytes[at+4], visibility = bytes[at+5]&3, shndx = Int(u16(at+6))
                guard nameOff < strings.size else { throw invalid }
                // Only global/weak dynamic symbols are candidates; JNI export
                // names must resolve to an executable file-backed address.
                guard info>>4 == 1 || info>>4 == 2 else { continue }
                let kind = info&15
                guard kind == 2 || kind == 0 || kind == 1 else { continue }
                let pos = strings.offset+nameOff
                var end = pos
                while end < strings.offset+strings.size && bytes[end] != 0 {
                    guard end-pos < 8192, nameBudget > 0 else { throw invalid }
                    end += 1; nameBudget -= 1
                }
                guard end < strings.offset+strings.size else { throw invalid }
                guard end > pos, end-pos <= 512,
                      let name = String(bytes:bytes[pos..<end],encoding:.utf8) else { continue }
                if shndx == 0 && (kind == 2 || kind == 0) { allImports += 1 }
                if shndx == 0, let category = functions[name], kind == 2 || kind == 0 || (kind == 1 && name == "SL_IID_RECORD") {
                    imports[i] = .init(index:i,name:name,offset:at,category:category)
                    guard imports.count <= 256 else { throw invalid }
                }
                if kind == 2, shndx > 0, shndx < sections.count, visibility == 0 || visibility == 3,
                   name == "JNI_OnLoad" || name == "JNI_OnUnload" || name.hasPrefix("Java_") {
                    let va = u64(at+8)
                    let section = sections[shndx]
                    guard section.flags & 4 != 0, mapped(section), va >= section.address,
                          va-section.address < UInt64(section.size),
                          loads.contains(where:{ $0.flags&1 != 0 && va >= $0.va && va-$0.va < UInt64($0.length) }) else { continue }
                    jniCount += 1
                    jniTargets.insert(va)
                    if exportSymbols.count < maxExports { exportSymbols.append(.init(name:name,functionVA:va)) }
                    if jniExamples.count < 64 { jniExamples.append(name) }
                }
            }
            var counts: [Int:Int] = [:], slots: [Int:[UInt64]] = [:], relocationBudget = 1_000_000
            var relative = UniversalNativeJNI.RelativeIndex()
            // AArch64 GLOB_DAT (1025) / JUMP_SLOT (1026). These are linker
            // references, not callsites. RELR and Android packed relocations
            // are not decoded by this pass.
            for section in sections where section.type == 4 && section.link == idx && section.flags&2 != 0 {
                guard section.entry == 24, section.size % 24 == 0, mapped(section),
                      section.size/24 <= relocationBudget else { throw invalid }
                relocationBudget -= section.size/24
                for j in 0..<(section.size/24) {
                    let at = section.offset+j*24, info = u64(at+8), symbol = Int(info>>32), kind = UInt32(truncatingIfNeeded:info)
                    guard symbol < n else { throw invalid }
                    let va = u64(at)
                    if kind == 1027, symbol == 0 {
                        let addend = u64(at+16)
                        if va <= UInt64(Int64.max), addend <= UInt64(Int64.max) { relative.insert(va,target:addend) }
                        else { relative.invalidate(va) }
                    } else { relative.invalidate(va) }
                    guard kind == 1025 || kind == 1026, imports[symbol] != nil else { continue }
                    guard loads.contains(where:{ s in
                        s.flags&2 != 0 && va >= s.va && va-s.va <= UInt64(s.length) && UInt64(s.length)-(va-s.va) >= 8
                    }) else { continue }
                    counts[symbol,default:0] += 1
                    if (slots[symbol]?.count ?? 0) < 16 { slots[symbol,default:[]].append(va) }
                }
            }
            let result = imports.values.sorted { $0.index < $1.index }.map { item in
                UniversalNativeAudit.Import(name:item.name,category:item.category,symbolOffset:item.offset,
                    relocationSlots:slots[item.index] ?? [],relocationCount:counts[item.index] ?? 0)
            }
            return (n,allImports,jniCount,jniExamples,result,relative,jniTargets,exportSymbols)
        }
        var references = 0, scanned = false, truncated = false
        var xrefFeatures: [GISNativeAudit.Feature]?
        if scanXrefs, data.count <= maxXrefBytes, !xrefKeys.isEmpty,
           GISNativeScanner.sectionRanges(data,loads:loads) != nil {
            let features = try GISNativeScanner.scan(data,keys:xrefKeys)
            references = features.reduce(0) { $0+$1.references.count }
            truncated = features.contains { $0.truncated }
            xrefFeatures = features.filter { !$0.references.isEmpty || $0.truncated }
            scanned = true
        }
        let links = UniversalNativeJNI.inspect(data,loads:loads,relative:parsed.5,exports:parsed.6,scanCode:scanXrefs && data.count <= maxXrefBytes)
        let roots = parsed.6.union(links.registrations.map(\.functionVA))
        let graph = UniversalNativeCallGraph.inspect(data,loads:loads,imports:parsed.4,roots:roots,scan:scanXrefs,relative:parsed.5)
        return .init(path:path,dynamicSymbols:parsed.0,importedFunctions:parsed.1,jniExports:parsed.2,
            jniExamples:parsed.3,exportSymbols:parsed.7,exportSymbolsLimited:parsed.2 > parsed.7.count,imports:parsed.4,xrefCandidates:references,xrefFeatures:xrefFeatures,xrefScanned:scanned,
            xrefTruncated:truncated,links:links,callGraph:graph,error:nil)
    }

    static func failure(_ path: String,_ error: Error) -> UniversalNativeAudit.Library {
        .init(path:path,dynamicSymbols:0,importedFunctions:0,jniExports:0,jniExamples:[],exportSymbols:nil,exportSymbolsLimited:nil,imports:[],
              xrefCandidates:0,xrefFeatures:nil,xrefScanned:false,xrefTruncated:false,links:nil,error:error.localizedDescription)
    }
}
