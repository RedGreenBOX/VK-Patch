import Foundation

/// Edit only the catalogued manifest policies in compiled Android XML. Existing
/// resource IDs, string indexes, other XML nodes and attributes stay unchanged.
/// Unrecognized structures fail closed; never fall back to AAPT2 silently.
enum BinaryManifestPrivacy {
    private static let none = 0xffffffff
    private static func h(_ n: Int) -> [UInt8] { [UInt8(truncatingIfNeeded: n), UInt8(truncatingIfNeeded: n >> 8)] }
    private static func w(_ n: Int) -> [UInt8] { h(n) + h(n >> 16) }
    private static func chunk(_ kind: Int, _ header: Int, _ payload: [UInt8]) -> [UInt8] {
        h(kind) + h(header) + w(payload.count + 8) + payload
    }
    static func plan(_ original: Data, verify: Bool = true, selected: Set<Patch> = [.manifestPrivacy], metadataOverrides: [String:String]? = nil) throws -> (updated: Data?, hits: [Hit]) {
        let independent = selected.contains(.videoIndependentInstall)
            ? try VKVideoIndependentInstall.plan(original) : (updated: nil, hits: [])
        let input = independent.updated ?? original
        let identity = try APKInspector.parse(input)
        let applyPrivacy = selected.contains(.manifestPrivacy)
        let values = metadataOverrides ?? (applyPrivacy ? ManifestPrivacy.values : [:])
        guard metadataOverrides == nil || selected.isEmpty else { throw PatchError("Несовместимые политики манифеста.") }
        let featureRules = FeatureManifest.rules.filter { selected.contains($0.patch) }
        guard applyPrivacy || !values.isEmpty || !featureRules.isEmpty else { return independent }
        let invalid = PatchError("Бинарный манифест имеет неподдерживаемую структуру для точечного изменения. Снимите категорию приватности манифеста; ресурсы не будут перекомпилированы.")
        let bytes = [UInt8](input)
        func u16(_ i: Int) -> Int { Int(bytes[i]) | Int(bytes[i+1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i+2) << 16 }
        var chunks: [[UInt8]] = [], ranges: [Int] = [], pos = 8
        var strings: [String] = [], offsets: [UInt8] = [], stringData: [UInt8] = []
        var poolIndex: Int?, map: [Int] = [], flags = 0
        while pos < bytes.count {
            guard bytes.count - pos >= 8 else { throw invalid }
            let kind = u16(pos), header = u16(pos+2), size = u32(pos+4)
            guard header >= 8, size >= header, size <= bytes.count-pos, size % 4 == 0 else { throw invalid }
            let end = pos+size
            if kind == 1 {
                guard poolIndex == nil, header == 28, u32(pos+12) == 0, u32(pos+24) == 0 else { throw invalid }
                let count = u32(pos+8), start = u32(pos+20)
                flags = u32(pos+16)
                guard flags & ~0x101 == 0, count <= 100_000, start == 28 + count*4, start <= size else { throw invalid }
                poolIndex = chunks.count
                offsets = Array(bytes[(pos+28)..<(pos+start)])
                stringData = Array(bytes[(pos+start)..<end])
                for i in 0..<count {
                    var at = pos+start+u32(pos+28+i*4)
                    guard at < end else { throw invalid }
                    if flags & 0x100 != 0 {
                        func length() throws -> Int {
                            guard at < end else { throw invalid }
                            let a = Int(bytes[at]); at += 1
                            if a & 128 == 0 { return a }
                            guard at < end else { throw invalid }
                            let n = (a & 127)*256+Int(bytes[at]); at += 1; return n
                        }
                        _ = try length(); let n = try length()
                        guard n < end-at, bytes[at+n] == 0, let text = String(bytes: bytes[at..<(at+n)], encoding: .utf8) else { throw invalid }
                        strings.append(text)
                    } else {
                        guard end-at >= 2 else { throw invalid }
                        var n = u16(at); at += 2
                        if n & 0x8000 != 0 {
                            guard end-at >= 2 else { throw invalid }
                            n = (n & 0x7fff)*65536+u16(at); at += 2
                        }
                        guard end-at >= 2, n <= (end-at-2)/2, u16(at+n*2) == 0,
                              let text = String(bytes: bytes[at..<(at+n*2)], encoding: .utf16LittleEndian) else { throw invalid }
                        strings.append(text)
                    }
                }
            } else if kind == 0x180 {
                guard map.isEmpty, header == 8, poolIndex != nil, (size-8)/4 <= strings.count else { throw invalid }
                map = stride(from: pos+8, to: end, by: 4).map { u32($0) }
            } else if ![0x100,0x101,0x102,0x103,0x104].contains(kind) { throw invalid }
            ranges.append(pos); chunks.append(Array(bytes[pos..<end])); pos = end
        }
        guard let poolIndex, !map.isEmpty,
              let nameIndex = map.firstIndex(of: 0x01010003), strings[nameIndex] == "name",
              let namespace = strings.firstIndex(of: ManifestPrivacy.uri) else { throw invalid }
        let valueIndex = map.firstIndex(of: 0x01010024) ?? 0
        let meta = strings.firstIndex(of: "meta-data") ?? 0
        if !values.isEmpty && (strings[valueIndex] != "value" || strings[meta] != "meta-data" || !map.contains(0x01010024) || !strings.contains("meta-data")) { throw invalid }
        let originalStringCount = strings.count
        func text(_ index: Int) throws -> String {
            guard index < strings.count else { throw invalid }; return strings[index]
        }
        func appendString(_ value: String) throws -> Int {
            if let index = strings.firstIndex(of: value) { return index }
            guard value.utf8.count < 128, value.utf16.count < 128 else { throw invalid }
            offsets += w(stringData.count)
            if flags & 0x100 != 0 {
                stringData += [UInt8(value.utf16.count), UInt8(value.utf8.count)] + Array(value.utf8) + [0]
            } else {
                stringData += h(value.utf16.count)
                for unit in value.utf16 { stringData += h(Int(unit)) }
                stringData += [0,0]
            }
            strings.append(value); return strings.count-1
        }
        func attribute(_ key: Int, _ raw: Int, _ type: Int, _ value: Int) -> [UInt8] {
            w(namespace) + w(key) + w(raw) + h(8) + [0, UInt8(type)] + w(value)
        }
        func metadata(_ key: String, _ value: String) throws -> [[UInt8]] {
            let index = try appendString(key)
            var start = w(0) + w(none) + w(none) + w(meta)
            start += h(20) + h(20) + h(2) + h(0) + h(0) + h(0)
            start += attribute(nameIndex, index, 3, index)
            start += attribute(valueIndex, none, 0x12, value == "true" ? none : 0)
            return [chunk(0x102,16,start), chunk(0x103,16,w(0)+w(none)+w(none)+w(meta))]
        }
        var stack: [String] = [], appCount = 0, appEnd: Int?
        var removals = Set<Int>(), replacements: [Int:[[UInt8]]] = [:], found = Set<String>()
        var targeted: (index: Int, depth: Int, key: String?, compliant: Bool)?
        var componentStart: Int?
        var activeAndroid = 0
        for (i, start) in ranges.enumerated() {
            let kind = u16(start), header = u16(start+2), size = u32(start+4)
            if kind == 0x100 || kind == 0x101 {
                guard header == 16, size == 24, targeted == nil else { throw invalid }
                if u32(start+20) == namespace { activeAndroid += kind == 0x100 ? 1 : -1 }
                guard activeAndroid >= 0 else { throw invalid }
            } else if kind == 0x102 {
                guard targeted == nil, header == 16, size >= 36 else { throw invalid }
                let ext = start+16, node = try text(u32(ext+4))
                let count = u16(ext+12)
                guard u16(ext+8) == 20, u16(ext+10) == 20, size == 36+count*20 else { throw invalid }
                let inRoot = stack == ["manifest"], inApp = stack == ["manifest","application"]
                if inRoot && node == "application" { appCount += 1; guard activeAndroid > 0 else { throw invalid } }
                let permission = applyPrivacy && inRoot && ["uses-permission","uses-permission-sdk-23","uses-permission-sdk-m"].contains(node)
                let metadata = !values.isEmpty && inApp && node == "meta-data"
                let component = inApp && featureRules.contains { $0.element == node }
                if permission || metadata || component {
                    var attrs: [String:(type: Int, value: Int, raw: Int)] = [:]
                    var foreign = false
                    for a in 0..<count {
                        let at = ext+20+a*20
                        guard u16(at+12) == 8 else { throw invalid }
                        if u32(at) != namespace { foreign = true; continue }
                        let key = try text(u32(at+4))
                        guard attrs[key] == nil else { throw invalid }
                        attrs[key] = (Int(bytes[at+15]), u32(at+16), u32(at+8))
                    }
                    if let named = attrs["name"], named.type == 3 {
                        let key = try text(named.value)
                        if permission && ManifestPrivacy.removedPermissions.contains(key) {
                            targeted = (i,stack.count+1,nil,false)
                        } else if component, let rule = featureRules.first(where: {
                            $0.element == node && $0.component == FeatureManifest.canonical(key, package: identity.package)
                        }) {
                            if let exactValue = rule.exactValue {
                                guard !foreign, Set(attrs.keys) == ["name", "value"],
                                      let value = attrs["value"], value.type == 3,
                                      try text(value.value) == exactValue,
                                      named.raw == none || named.raw == named.value,
                                      value.raw == none || value.raw == value.value else { throw invalid }
                                // Only the exact leaf metadata, never an arbitrary subtree.
                                targeted = (i,stack.count+1,nil,false)
                            } else { componentStart = i }
                        } else if metadata, let desired = values[key] {
                            guard !foreign, found.insert(key).inserted, Set(attrs.keys).isSubset(of: ["name","value","resource"]) else { throw invalid }
                            let value = attrs["value"]
                            let compliant = attrs["resource"] == nil && value?.type == 0x12 && value.map { ($0.value != 0) == (desired == "true") } == true && value?.raw == none
                            targeted = (i,stack.count+1,key,compliant)
                        }
                    }
                }
                stack.append(node)
            } else if kind == 0x103 {
                guard header == 16, size == 24, stack.last == (try text(u32(start+20))) else { throw invalid }
                if let target = targeted {
                    guard stack.count == target.depth, i == target.index+1 else { throw invalid }
                    if !target.compliant {
                        removals.insert(target.index); removals.insert(i)
                        if let key = target.key, let value = values[key] { replacements[target.index] = try metadata(key,value) }
                    }
                    targeted = nil
                }
                if stack.count == 3, let begin = componentStart {
                    removals.formUnion(begin...i)
                    componentStart = nil
                }
                if stack == ["manifest","application"] { appEnd = i; guard activeAndroid > 0 else { throw invalid } }
                stack.removeLast()
            } else if kind == 0x104 && targeted != nil { throw invalid }
        }
        guard appCount == 1, let appEnd, stack.isEmpty, activeAndroid == 0 else { throw invalid }
        for key in values.keys.sorted() where !found.contains(key) {
            guard let value = values[key] else { throw invalid }
            replacements[appEnd, default: []] += try metadata(key,value)
        }
        let privacyHits = applyPrivacy ? ManifestPrivacy.ruleIDs.sorted().map {
            Hit(patch: .manifestPrivacy, file: "AndroidManifest.xml", target: $0, ruleID: $0)
        } : []
        let hits = privacyHits + featureRules.map(\.hit) + independent.hits
        guard !removals.isEmpty || !replacements.isEmpty else { return (independent.updated, hits) }
        if strings.count != originalStringCount {
            while stringData.count % 4 != 0 { stringData.append(0) }
            var pool = w(strings.count)+w(0)+w(flags & ~1)+w(28+offsets.count)+w(0)
            pool += offsets; pool += stringData
            chunks[poolIndex] = chunk(1,28,pool)
        }
        var payload: [UInt8] = []
        for i in chunks.indices {
            if let added = replacements[i] { for part in added { payload += part } }
            if !removals.contains(i) { payload += chunks[i] }
        }
        let result = Data(chunk(3,8,payload))
        guard try APKInspector.parse(result) == identity else { throw invalid }
        if verify { guard try plan(result, verify: false, selected: selected, metadataOverrides:metadataOverrides).updated == nil else { throw invalid } }
        return (result,hits)
    }
}
