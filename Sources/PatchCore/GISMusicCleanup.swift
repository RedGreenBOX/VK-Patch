import Foundation

public struct GISMusicInventory: Codable, Sendable {
    public struct Dex: Codable, Sendable, Identifiable {
        public var id: String { name }
        public let name: String
        public let classCount: Int
        public let sdkClasses: Int
        public let integrationClasses: Int
        public let externalEdges: Int
        public let externalOwners: Int
        public let examples: [String]
        public let memberReferences: MemberReferences?
    }
    public struct MemberReferences: Codable, Sendable {
        public let sdkTypeIDs: Int
        public let sdkMethodIDs: Int
        public let sdkFieldIDs: Int
        public let externalMethodSignatures: Int
        public let externalFieldSignatures: Int
    }
    public let dex: [Dex]
    public let initializerPresent: Bool?
    public let manifestComponents: [String]
    public let error: String?
    public var sdkClasses: Int { dex.reduce(0) { $0 + $1.sdkClasses } }
    public var integrationClasses: Int { dex.reduce(0) { $0 + $1.integrationClasses } }
    public var externalEdges: Int { dex.reduce(0) { $0 + $1.externalEdges } }
    public var lines: [String] {
        var result = ["Звук · классы SDK: \(sdkClasses) · классы интеграции: \(integrationClasses) · внешние связи наследования/интерфейсов: \(externalEdges)"]
        result += dex.map { "  \($0.name): \($0.sdkClasses)/\($0.classCount) классов SDK, \($0.externalEdges) внешних связей" }
        for file in dex {
            if let refs = file.memberReferences {
                result.append("  \(file.name): SDK method_id \(refs.sdkMethodIDs), field_id \(refs.sdkFieldIDs); внешние сигнатуры методов \(refs.externalMethodSignatures), полей \(refs.externalFieldSignatures)")
            }
        }
        result += manifestComponents.map { "  Манифест: " + $0 }
        if let error { result.append("Инвентаризация неполная: " + error) }
        result.append("Не полный граф зависимостей: вызовы, JNI, рефлексия и ресурсы могут содержать дополнительные связи. Удаление классов не разрешено.")
        return result
    }
}

public struct GISMusicCleanupResult: Codable, Sendable {
    public let initializerRemoved: Bool
    public let manifestBytesRemoved: Int
    public let sdkFiles: Int
    public let filesChanged: Int
    public let debugLinesRemoved: Int
}

enum GISMusicManifest {
    static let initializer = "com.zvuk.playersdk.initializers.ZvukPlayerSDKInitializer"
    static let provider = "androidx.startup.InitializationProvider"
    static let service = "com.zvuk.playersdk.player.service.ZvukSDKPlayerService"
    static let receiver = "com.zvuk.player.receivers.MediaButtonReceiver"
    private static let invalid = PatchError("2ГИС: не подтверждена структура автозапуска SDK «Звук».")

    struct Inspection {
        let identity: APKIdentity
        let components: [String]
        let providerCount: Int
        let initializerRange: Range<Int>?
    }

    static func inspect(_ data: Data) throws -> Inspection {
        var stack: [APKInspector.ManifestNode] = []
        var components: [String] = []
        var providers = 0
        var target: Range<Int>?
        let identity = try APKInspector.parse(data) { node in
            guard node.depth <= stack.count else { throw invalid }
            if node.depth < stack.count { stack.removeLast(stack.count - node.depth) }
            let name = node.androidStrings["name"]
            let parents = stack.map(\.name)
            if parents == ["manifest", "application"], node.name == "provider", name == provider { providers += 1 }
            if let name, [initializer, service, receiver].contains(name) {
                components.append(node.name + ": " + name)
            }
            if name == initializer {
                guard target == nil, node.name == "meta-data",
                      parents == ["manifest", "application", "provider"],
                      stack.last?.androidStrings["name"] == provider,
                      node.attributeCount == 2, node.androidStrings["value"] == "androidx.startup",
                      node.namespaceIndex == 0xffffffff,
                      node.size == 76 else { throw invalid }
                let end = node.offset + node.size
                guard end <= data.count - 24 else { throw invalid }
                func u32(_ i: Int) -> UInt32 {
                    data.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
                        UInt32(littleEndian: b.loadUnaligned(fromByteOffset: i, as: UInt32.self))
                    }
                }
                // A leaf must have the immediately adjacent, matching end tag.
                guard u32(end) == 0x00100103, u32(end+4) == 24,
                      u32(end+16) == UInt32(node.namespaceIndex),
                      u32(end+20) == UInt32(node.nameIndex) else { throw invalid }
                target = node.offset..<(end+24)
            }
            stack.append(node)
        }
        guard identity.profile == .gis else { throw invalid }
        return Inspection(identity: identity, components: components,
                          providerCount: providers, initializerRange: target)
    }

    static func removeInitializer(_ data: Data) throws -> Data? {
        let original = try inspect(data)
        guard original.providerCount == 1 else { throw invalid }
        guard let range = original.initializerRange else { return nil }
        var result = data
        result.removeSubrange(range)
        var size = UInt32(result.count).littleEndian
        withUnsafeBytes(of: &size) { result.replaceSubrange(4..<8, with: $0) }
        let checked = try inspect(result)
        guard checked.identity == original.identity, checked.providerCount == 1,
              checked.initializerRange == nil,
              checked.components == original.components.filter({ $0 != "meta-data: " + initializer }) else { throw invalid }
        return result
    }
}

enum GISMusicDEX {
    static let maxDexBytes = 64 * 1024 * 1024
    private static let invalid = PatchError("2ГИС: некорректная или неподдерживаемая структура DEX для инвентаризации SDK.")
    static let sdkPrefix = "Lcom/zvuk/"
    static let integrationPrefix = "Lru/dublgis/zvuk/"

    // Class definitions, inheritance/interface links and member ID tables.
    // IDs are not runtime calls, and may refer to other DEX files.
    static func inspect(_ data: Data, name: String, visitClass: ((String) -> Void)? = nil,
                        visitType: ((String) -> Void)? = nil,
                        visitMethod: ((String, GISMusicCompaction.Method) throws -> Void)? = nil,
                        visitField: ((String, GISMusicMembers.Field) throws -> Void)? = nil,
                        visitShape: ((String, GISMusicMembers.Shape) throws -> Void)? = nil,
                        visitMemberID: ((String, Bool) throws -> Void)? = nil,
                        visitMAXSetter: ((String, MAXSetterDEX.State) throws -> Void)? = nil,
                        visitMAXPartial: ((String, MAXPartialDEX.Body) throws -> Void)? = nil,
                        visitMAXShortBody: ((String, MAXShortBody.Body) throws -> Void)? = nil,
                        visitAllShapes: Bool = false,
                        memberOwnerFilter: ((String) -> Bool)? = nil,
                        memberIDOwnerFilter: ((String) -> Bool)? = nil,
                        visitSDKCode: ((String, [UInt16]?, Int, (Int) throws -> String?) throws -> Void)? = nil,
                        resolveAllCodeTargets: Bool = false,
                        visitDependencyCode: ((String, [UInt16]?, Int, Int, (Int) throws -> String?, (Int) throws -> String) throws -> Void)? = nil,
                        visitPrivacyHelper: ((String, Bool) throws -> Void)? = nil,
                        shortBodyFilter: ((String) -> Bool)? = nil,
                        shortBodyMaxUnits: Int = MAXShortBody.maxUnits,
                        shortBodyBudget: ((Int) -> Bool)? = nil,
                        dependencyCodeFilter: ((String) -> Bool)? = nil,
                        visitRuleCode: ((String, BinaryRuleBody.Header, [UInt16], (Int) throws -> String, (Int) throws -> String, (MAXPartialDEX.Body) throws -> [MAXExceptionDEX.Region]) throws -> Void)? = nil) throws -> GISMusicInventory.Dex {
        guard data.count >= 112, data.count <= maxDexBytes else { throw invalid }
        return try data.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            func u32(_ i: Int) -> Int { Int(UInt32(littleEndian: b.loadUnaligned(fromByteOffset: i, as: UInt32.self))) }
            func u16(_ i: Int) -> Int { Int(UInt16(littleEndian: b.loadUnaligned(fromByteOffset: i, as: UInt16.self))) }
            guard b[0] == 0x64, b[1] == 0x65, b[2] == 0x78, b[3] == 0x0a,
                  ["035","037","038","039","040"].contains(String(decoding: b[4..<7], as: UTF8.self)),
                  b[7] == 0, u32(32) == data.count, u32(36) == 112, u32(40) == 0x12345678 else { throw invalid }
            func table(_ header: Int, stride: Int, max: Int) throws -> (Int, Int) {
                let count = u32(header), offset = u32(header+4)
                guard count <= max, offset <= data.count,
                      count <= (data.count-offset)/stride,
                      count == 0 || (offset >= 112 && offset % 4 == 0) else { throw invalid }
                return (count,offset)
            }
            let (stringCount,stringOffset) = try table(56, stride: 4, max: 1_000_000)
            let (typeCount,typeOffset) = try table(64, stride: 4, max: 65_536)
            let (classCount,classOffset) = try table(96, stride: 32, max: 65_536)
            let (protoCount,protoOffset) = try table(72, stride: 12, max: 65_536)
            let (fieldCount,fieldOffset) = try table(80, stride: 8, max: 65_536)
            let (methodCount,methodOffset) = try table(88, stride: 8, max: 65_536)
            var types: [String] = []
            types.reserveCapacity(typeCount)
            for i in 0..<typeCount {
                let index = u32(typeOffset+i*4)
                guard index < stringCount else { throw invalid }
                var pos = u32(stringOffset+index*4)
                guard pos >= 112, pos < data.count else { throw invalid }
                // Skip the length ULEB128; only descriptor text is needed.
                var done = false
                for _ in 0..<5 {
                    guard pos < data.count else { throw invalid }
                    let value = b[pos]; pos += 1
                    if value & 128 == 0 { done = true; break }
                }
                guard done else { throw invalid }
                let start = pos, limit = min(data.count, start+4096)
                while pos < limit && b[pos] != 0 { pos += 1 }
                guard pos < limit else { throw invalid }
                let descriptor = String(decoding: b[start..<pos], as: UTF8.self)
                types.append(descriptor)
                visitType?(descriptor)
            }
            // Classify each type once, rather than repeatedly parsing its
            // descriptor for every field, method and prototype reference.
            let sdkTypes = types.map { $0.drop(while: { $0 == "[" }).hasPrefix(sdkPrefix) }
            let sdkTypeCount = sdkTypes.reduce(0) { $0 + ($1 ? 1 : 0) }
            func isSDKType(_ index: Int) -> Bool { sdkTypes[index] }
            var sdkPrototypes: [Bool] = []
            sdkPrototypes.reserveCapacity(protoCount)
            var cachedParameters: [Int: Bool] = [:]
            var parameterBudget = 2_000_000
            for i in 0..<protoCount {
                let p = protoOffset+i*12
                let shorty = u32(p), ret = u32(p+4), params = u32(p+8)
                guard shorty < stringCount, ret < typeCount else { throw invalid }
                var usesSDK = false
                if params != 0 {
                    if let cached = cachedParameters[params] { usesSDK = cached }
                    else {
                        guard params >= 112, params % 4 == 0, params <= data.count-4 else { throw invalid }
                        let count = u32(params)
                        guard count <= 65_536, count <= (data.count-params-4)/2,
                              count <= parameterBudget else { throw invalid }
                        parameterBudget -= count
                        for j in 0..<count {
                            let t = u16(params+4+j*2)
                            guard t < typeCount else { throw invalid }
                            if isSDKType(t) { usesSDK = true }
                        }
                        cachedParameters[params] = usesSDK
                    }
                }
                sdkPrototypes.append(usesSDK || isSDKType(ret))
            }
            var sdkMethods = 0, sdkFields = 0, externalMethods = 0, externalFields = 0
            for i in 0..<methodCount {
                let p = methodOffset+i*8, owner = u16(p), proto = u16(p+2)
                guard owner < typeCount, proto < protoCount, u32(p+4) < stringCount else { throw invalid }
                if isSDKType(owner) { sdkMethods += 1 }
                else if sdkPrototypes[proto] { externalMethods += 1 }
            }
            for i in 0..<fieldCount {
                let p = fieldOffset+i*8, owner = u16(p), type = u16(p+2)
                guard owner < typeCount, type < typeCount, u32(p+4) < stringCount else { throw invalid }
                if isSDKType(owner) { sdkFields += 1 }
                else if isSDKType(type) { externalFields += 1 }
            }
            let members = GISMusicInventory.MemberReferences(sdkTypeIDs: sdkTypeCount,
                sdkMethodIDs: sdkMethods, sdkFieldIDs: sdkFields, externalMethodSignatures: externalMethods,
                externalFieldSignatures: externalFields)
            // The optional declaration pass decodes class_data_item, not the
            // reference table. Only used for exact-APK compaction verification.
            func leb(_ pos: inout Int) throws -> Int {
                var value = 0
                for shift in stride(from: 0, through: 28, by: 7) {
                    guard pos < data.count else { throw invalid }
                    let n = Int(b[pos]); pos += 1
                    guard shift != 28 || n <= 15 else { throw invalid }
                    value |= (n & 127) << shift
                    if n & 128 == 0 { return value }
                }
                throw invalid
            }
            func memberName(_ index: Int, allowEmpty: Bool = false) throws -> String {
                guard index < stringCount else { throw invalid }
                var pos = u32(stringOffset+4*index)
                guard pos >= 112, pos < data.count else { throw invalid }
                _ = try leb(&pos)
                let start = pos, limit = min(data.count,pos+4096)
                while pos < limit && b[pos] != 0 { pos += 1 }
                guard pos < limit, allowEmpty || pos > start else { throw invalid }
                return String(decoding: b[start..<pos], as: UTF8.self)
            }
            // Exact MUTF-8 code units, including Java NUL and surrogates.
            // The token is ASCII; malformed or oversized strings are excluded
            // from non-target diagnostics, never compared lossily.
            func shortExactString(_ index: Int) throws -> String {
                guard index >= 0, index < stringCount else { throw invalid }
                var pos = u32(stringOffset + 4 * index)
                guard pos >= 112, pos < data.count else { throw invalid }
                let length = try leb(&pos)
                guard length <= MAXDEXString.maxUnits, pos < data.count else { return "\u{fffd}" }
                let end = min(data.count, pos + 3 * length + 1)
                return MAXDEXString.canonical(b[pos..<end], utf16Length: length) ?? "\u{fffd}"
            }
            // IDs include both declarations and references in every DEX.
            // Compare owner/name (overloads conservatively protected).
            if let visitMemberID {
                for i in 0..<fieldCount {
                    let p = fieldOffset + 8*i, owner = u16(p)
                    if memberIDOwnerFilter?(types[owner]) ?? GISMusicGroupPruning.allowed(types[owner]) {
                        try visitMemberID(types[owner] + "->" + memberName(u32(p+4)), false)
                    }
                }
                for i in 0..<methodCount {
                    let p = methodOffset + 8*i, owner = u16(p)
                    if memberIDOwnerFilter?(types[owner]) ?? GISMusicGroupPruning.allowed(types[owner]) {
                        try visitMemberID(types[owner] + "->" + memberName(u32(p+4)), true)
                    }
                }
            }
            var prototypeCache = DEXPrototypeCache()
            func prototypeSuffix(_ index:Int) throws -> String {
                guard index >= 0,index < protoCount else { throw invalid }
                return try prototypeCache.suffix(index) {
                    let proto = protoOffset+12*index,params = u32(proto+8)
                    var signature = "("
                    if params != 0 {
                        let n = u32(params)
                        guard n <= 255 else { throw invalid }
                        for j in 0..<n { signature += types[u16(params+4+j*2)] }
                    }
                    return signature + ")" + types[u32(proto+4)]
                }
            }
            func methodReference(_ index: Int) throws -> String {
                guard index >= 0, index < methodCount else { throw invalid }
                let m = methodOffset+8*index
                let name = try memberName(u32(m+4))
                return types[u16(m)] + "->" + name + (try prototypeSuffix(u16(m+2)))
            }
            // Restrict resolution to exact catalogued optional SDK calls.
            // Cache positive and negative results per DEX.
            let optionalOwners: Set<String> = visitSDKCode == nil ? [] : Set((Array(UniversalModificationRules.additional.keys)+Array(UniversalAds.bannerCalls.keys)).compactMap(UniversalSDKDEXReview.owner))
            var sdkCallTargets: [Int:String] = [:]
            var otherCallTargets = Set<Int>()
            var codeTargetBytes = 0
            func optionalSDKTarget(_ index:Int) throws -> String? {
                guard index >= 0,index < methodCount else { throw invalid }
                if let known = sdkCallTargets[index] { return known }
                if otherCallTargets.contains(index) { return nil }
                let m = methodOffset+8*index
                let cls = types[u16(m)]
                guard resolveAllCodeTargets || optionalOwners.contains(cls) else {
                    otherCallTargets.insert(index); return nil
                }
                let target = try methodReference(index)
                guard resolveAllCodeTargets || UniversalModificationRules.rule(target) != nil else { otherCallTargets.insert(index); return nil }
                guard target.utf8.count <= 4096,target.utf8.count <= 32*1024*1024-codeTargetBytes else { throw invalid }
                codeTargetBytes += target.utf8.count
                sdkCallTargets[index] = target
                return target
            }
            var fieldTargets: [Int:String] = [:]
            var fieldTargetBytes = 0
            func dependencyField(_ index:Int) throws -> String {
                guard index >= 0,index < fieldCount else { throw invalid }
                if let known = fieldTargets[index] { return known }
                let f = fieldOffset+8*index
                let key = types[u16(f)]+"->"+(try memberName(u32(f+4)))+":"+types[u16(f+2)]
                guard key.utf8.count <= 4096,key.utf8.count <= 32*1024*1024-fieldTargetBytes else { throw invalid }
                fieldTargetBytes += key.utf8.count
                fieldTargets[index] = key
                return key
            }
            func declaredMethods(_ owner: Int, at start: Int, annotations: Int,
                                 visit: ((String, GISMusicCompaction.Method) throws -> Void)?,
                                 fieldVisitor: ((String, GISMusicMembers.Field) throws -> Void)?) throws {
                if start == 0 { return }
                guard start >= 112, start < data.count else { throw invalid }
                var p = start
                let sf = try leb(&p), inf = try leb(&p), dm = try leb(&p), vm = try leb(&p)
                guard sf + inf <= fieldCount, dm + vm <= methodCount else { throw invalid }
                var seenFields = Set<Int>()
                for (group,count) in [sf,inf].enumerated() {
                    var index = 0
                    for _ in 0..<count {
                        index += try leb(&p)
                        let flags = try leb(&p)
                        guard index < fieldCount, seenFields.insert(index).inserted else { throw invalid }
                        let f = fieldOffset + 8*index
                        guard u16(f) == owner, (flags & 8 != 0) == (group == 0) else { throw invalid }
                        if let fieldVisitor {
                            let name = try memberName(u32(f+4))
                            try fieldVisitor(types[owner] + "->" + name + ":" + types[u16(f+2)],
                                .init(flags: flags, isStatic: group == 0))
                        }
                    }
                }
                var seen = Set<Int>()
                for count in [dm,vm] {
                    var index = 0
                    for _ in 0..<count {
                        index += try leb(&p)
                        let flags = try leb(&p), code = try leb(&p)
                        guard index < methodCount, seen.insert(index).inserted else { throw invalid }
                        let m = methodOffset+8*index
                        guard u16(m) == owner else { throw invalid }
                        let signature = try memberName(u32(m+4)) + prototypeSuffix(u16(m+2))
                        var units = 0, stub = false
                        if code != 0 {
                            guard code >= 112, code % 4 == 0, code <= data.count-16 else { throw invalid }
                            units = u32(code+12)
                            guard units > 0, units <= (data.count-code-16)/2 else { throw invalid }
                            stub = units == 1 && u16(code+6) == 0 && u16(code+16) == 0x000e
                        } else { guard flags & 0x500 != 0 else { throw invalid } }
                        let key = types[owner] + "->" + signature
                        // All visitors see the same immutable code words.
                        // Allocate lazily, after their original size checks.
                        var cachedCodeWords:[UInt16]?
                        func codeWords() -> [UInt16] {
                            if let cachedCodeWords { return cachedCodeWords }
                            let words = (0..<units).map { UInt16(u16(code+16+2*$0)) }
                            cachedCodeWords = words
                            return words
                        }
                        try visit?(key, .init(flags: flags, codeUnits: units, returnVoidOnly: stub))
                        if let visitPrivacyHelper,
                           signature.hasPrefix(UniversalModificationRules.helperPrefix) {
                            var verified = false
                            if code != 0, units == 5 {
                                verified = try UniversalSDKHelperDEX.verify(key:key,flags:flags,
                                    registers:u16(code),incoming:u16(code+2),outgoing:u16(code+4),
                                    tries:u16(code+6),words:codeWords(),
                                    resolve:methodReference)
                            }
                            try visitPrivacyHelper(key,verified)
                        }
                        if let visitRuleCode, code != 0, units <= BinaryRuleBody.maxUnits,
                           dependencyCodeFilter?(key) ?? true {
                            try visitRuleCode(key, .init(flags: flags, registers: u16(code), incoming: u16(code+2),
                                outgoing: u16(code+4), tries: u16(code+6), debugInfo: u32(code+8),
                                annotations: annotations), codeWords(), methodReference, dependencyField, { body in
                                    let end = code+16+2*units
                                    let start = end+(units % 2 == 0 ? 0 : 2)
                                    guard start <= data.count, start % 4 == 0,
                                          units % 2 == 0 || u16(end) == 0 else { throw invalid }
                                    let limit = min(data.count,start+4096)
                                    return try MAXExceptionDEX.parse(Array(b[start..<limit]),body:body) { index in
                                        guard index >= 0,index < types.count else { throw invalid }
                                        return types[index]
                                    }
                                })
                        }
                        if let visitDependencyCode,code != 0, dependencyCodeFilter?(key) ?? true {
                            let words = units <= UniversalSDKInvokeReview.maxBodyWords ?
                                codeWords() : nil
                            try visitDependencyCode(key,words,methodCount,fieldCount,optionalSDKTarget,dependencyField)
                        }
                        if let visitSDKCode,code != 0 {
                            let words = units <= UniversalSDKInvokeReview.maxBodyWords ?
                                codeWords() : nil
                            try visitSDKCode(key,words,methodCount,optionalSDKTarget)
                        }
                        if let visitMAXSetter, MAXSetterDEX.specs[key] != nil {
                            // Only read the five/six words of the exact setter.
                            // The code_item extent was validated above.
                            let state: MAXSetterDEX.State
                            if code != 0, [5,6].contains(units) {
                                let words = codeWords()
                                state = try MAXSetterDEX.classify(id: key, registers: u16(code),
                                    incoming: u16(code+2), outgoing: u16(code+4), tries: u16(code+6),
                                    words: words) { fieldIndex in
                                        guard fieldIndex >= 0, fieldIndex < fieldCount else { throw invalid }
                                        let f = fieldOffset + 8*fieldIndex
                                        return types[u16(f)] + "->" + (try memberName(u32(f+4))) + ":" + types[u16(f+2)]
                                    }
                            } else { state = .unsupported }
                            try visitMAXSetter(key, state)
                        }
                        if let visitMAXShortBody, (shortBodyFilter?(key) ?? !MAXDEXVerification.targetIDs.contains(key)),
                           code != 0, units <= min(shortBodyMaxUnits,2048), u16(code+6) <= 8,
                           shortBodyBudget?(units) ?? true {
                            let words = codeWords()
                            if let body = try MAXShortBody.decode(registers: u16(code), incoming: u16(code+2),
                                tries: u16(code+6), words: words, readExceptions: { body in
                                    let end = code + 16 + 2 * units
                                    let start = end + (units % 2 == 0 ? 0 : 2)
                                    guard start <= data.count, start % 4 == 0,
                                          units % 2 == 0 || u16(end) == 0 else { throw invalid }
                                    let limit = min(data.count, start + 4096)
                                    return try MAXExceptionDEX.parse(Array(b[start..<limit]), body: body) { index in
                                        guard index >= 0, index < types.count else { throw invalid }
                                        return types[index]
                                    }
                                }, maxUnits:shortBodyMaxUnits, resolve: { kind, index in
                                    switch kind {
                                    case .string: return try shortExactString(index)
                                    case .type:
                                        guard index >= 0, index < types.count else { throw invalid }
                                        return types[index]
                                    case .method: return try methodReference(index)
                                    case .field:
                                        guard index >= 0, index < fieldCount else { throw invalid }
                                        let f = fieldOffset + 8*index
                                        return types[u16(f)] + "->" + (try memberName(u32(f+4))) + ":" + types[u16(f+2)]
                                    }
                                }) {
                                try visitMAXShortBody(key, body)
                            }
                        }
                        if let visitMAXPartial, MAXPartialDEX.specs[key] != nil, code != 0, units <= 1024 {
                            let words = codeWords()
                            if var body = try MAXPartialDEX.decode(registers:u16(code),incoming:u16(code+2),
                                tries:u16(code+6),words:words,resolve:{ kind, index in
                                    switch kind {
                                    case .string: return try memberName(index,allowEmpty:true)
                                    case .type:
                                        guard index >= 0, index < typeCount else { throw invalid }
                                        return types[index]
                                    case .method: return try methodReference(index)
                                    case .field:
                                        guard index >= 0, index < fieldCount else { throw invalid }
                                        let f = fieldOffset+8*index
                                        return types[u16(f)] + "->" + (try memberName(u32(f+4))) + ":" + types[u16(f+2)]
                                    }
                                }) {
                                if body.tries > 0 {
                                    let end = code + 16 + 2 * units
                                    let start = end + (units % 2 == 0 ? 0 : 2)
                                    guard start <= data.count, start % 4 == 0,
                                          units % 2 == 0 || u16(end) == 0 else { throw invalid }
                                    let limit = min(data.count, start + 4096)
                                    body.exceptionRegions = try MAXExceptionDEX.parse(Array(b[start..<limit]), body: body) { index in
                                        guard index >= 0, index < types.count else { throw invalid }
                                        return types[index]
                                    }
                                }
                                try visitMAXPartial(key,body)
                            }
                        }
                    }
                }
            }
            var sdk = 0, integration = 0, edges = 0, owners = 0
            var seen = Set<Int>(), examples: [String] = []
            for i in 0..<classCount {
                let p = classOffset+i*32
                let index = u32(p), superclass = u32(p+8), interfaces = u32(p+12)
                guard index < types.count, seen.insert(index).inserted else { throw invalid }
                let owner = types[index]
                visitClass?(owner)
                if (memberOwnerFilter?(owner) ?? GISMusicGroupPruning.allowed(owner)), visitMethod != nil || visitField != nil || visitMAXSetter != nil || visitMAXPartial != nil || visitDependencyCode != nil || visitSDKCode != nil || visitPrivacyHelper != nil || visitRuleCode != nil {
                    try declaredMethods(index, at: u32(p+24), annotations: u32(p+20), visit: visitMethod, fieldVisitor: visitField)
                }
                guard owner.hasPrefix("L"), owner.hasSuffix(";") else { throw invalid }
                let isSDK = owner.hasPrefix(sdkPrefix)
                if isSDK { sdk += 1 }
                if owner.hasPrefix(integrationPrefix) { integration += 1 }
                var links = Set<Int>()
                var interfaceNames: [String] = []
                if superclass != 0xffffffff {
                    guard superclass < types.count else { throw invalid }
                    links.insert(superclass)
                }
                if interfaces != 0 {
                    guard interfaces >= 112, interfaces % 4 == 0, interfaces <= data.count-4 else { throw invalid }
                    let count = u32(interfaces)
                    guard count <= 65_536, count <= (data.count-interfaces-4)/2 else { throw invalid }
                    for j in 0..<count {
                        let t = u16(interfaces+4+j*2)
                        guard t < types.count else { throw invalid }
                        links.insert(t)
                        if visitShape != nil { interfaceNames.append(types[t]) }
                    }
                }
                if let visitShape, visitAllShapes || GISMusicGroupPruning.allowed(owner) {
                    try visitShape(owner, .init(flags: u32(p+4),
                        superclass: superclass == 0xffffffff ? nil : types[superclass],
                        interfaces: interfaceNames))
                }
                if !isSDK {
                    let external = links.filter { types[$0].hasPrefix(sdkPrefix) }
                    if !external.isEmpty { owners += 1 }
                    edges += external.count
                    if examples.count < 64 {
                        for t in external.sorted().prefix(64 - examples.count) {
                            examples.append(owner + " → " + types[t])
                        }
                    }
                }
            }
            return .init(name: name, classCount: classCount, sdkClasses: sdk,
                         integrationClasses: integration, externalEdges: edges, externalOwners: owners, examples: examples, memberReferences: members)
        }
    }

    static func inventory(apk: URL, archive: APKArchive) -> GISMusicInventory {
        var dex: [GISMusicInventory.Dex] = []
        var manifest: GISMusicManifest.Inspection?
        do {
            manifest = try GISMusicManifest.inspect(APKInspector.readManifest(apk))
            let names = archive.dex.sorted()
            guard !names.isEmpty, names.count <= 32,
                  names.reduce(UInt64(0), { $0 + (archive.entries[$1]?.size ?? 0) }) <= 256 * 1024 * 1024 else { throw invalid }
            let source = APKEntryStream.Reader(apk, names: names)
            for name in names {
                guard let entry = archive.entries[name], entry.size <= UInt64(maxDexBytes) else { throw invalid }
                let data = try APKInspector.readDEX(source, name: name, maxBytes: maxDexBytes, expectedSize: entry.size)
                guard UInt64(data.count) == entry.size else { throw invalid }
                dex.append(try inspect(data, name: name))
            }
            return .init(dex: dex, initializerPresent: manifest?.initializerRange != nil,
                         manifestComponents: manifest?.components ?? [], error: nil)
        } catch {
            return .init(dex: dex, initializerPresent: manifest.map { $0.initializerRange != nil },
                         manifestComponents: manifest?.components ?? [], error: error.localizedDescription)
        }
    }
}

enum GISMusicCleanup {
    private static let invalid = PatchError("2ГИС: не удалось безопасно очистить отладочные данные SDK.")
    // Only numeric .line directives, not method bodies, annotations, .param
    // names or local-variable metadata. Preserve all other bytes and line ends.
    private static let linePattern = try! NSRegularExpression(pattern: #"(?m)^[ \t]*\.line[ \t]+[0-9]+[ \t]*(?:#[^\r\n]*)?\r?(?:\n|$)"#)

    static func stripLines(_ source: String) -> (String, Int) {
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        let count = linePattern.numberOfMatches(in: source, range: range)
        return (count == 0 ? source : linePattern.stringByReplacingMatches(in: source, range: range, withTemplate: ""), count)
    }

    static func apply(root: URL) throws -> GISMusicCleanupResult {
        let fm = FileManager.default
        let manifestURL = root.appendingPathComponent("AndroidManifest.xml")
        let original = try Data(contentsOf: manifestURL)
        let updated = try GISMusicManifest.removeInitializer(original)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        let dirs = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys)
        var files = 0, changed = 0, lines = 0
        let rootPath = root.resolvingSymlinksInPath().path
        for dir in dirs {
            let name = dir.lastPathComponent
            guard name == "smali" || (name.hasPrefix("smali_classes") && Int(name.dropFirst("smali_classes".count)).map { $0 >= 2 && String($0) == String(name.dropFirst("smali_classes".count)) } == true) else { continue }
            let sdk = dir.appendingPathComponent("com/zvuk")
            guard fm.fileExists(atPath: sdk.path) else { continue }
            guard sdk.resolvingSymlinksInPath().path == rootPath + "/" + name + "/com/zvuk" else { throw invalid }
            var scanError = false
            guard let enumerator = fm.enumerator(at: sdk, includingPropertiesForKeys: keys,
                options: [], errorHandler: { _, _ in scanError = true; return false }) else { throw invalid }
            for case let file as URL in enumerator {
                let info = try file.resourceValues(forKeys: Set(keys))
                guard info.isSymbolicLink != true else { throw invalid }
                if info.isDirectory == true { continue }
                guard info.isRegularFile == true, file.pathExtension == "smali",
                      let size = info.fileSize, size > 0, size <= 8 * 1024 * 1024,
                      file.resolvingSymlinksInPath().path.hasPrefix(rootPath + "/" + name + "/com/zvuk/") else { throw invalid }
                files += 1
                guard files <= 100_000 else { throw invalid }
                let source = try String(contentsOf: file, encoding: .utf8)
                let path = file.resolvingSymlinksInPath().path
                let expected = "L" + String(path.dropFirst((rootPath + "/" + name + "/").count).dropLast(".smali".count)) + ";"
                let declarations = source.split(separator: "\n").filter { $0.split(whereSeparator: \.isWhitespace).first == ".class" }
                guard declarations.count == 1, declarations[0].split(whereSeparator: \.isWhitespace).last == Substring(expected) else { throw invalid }
                let (new, count) = stripLines(source)
                if count > 0 {
                    try new.write(to: file, atomically: true, encoding: .utf8)
                    changed += 1; lines += count
                }
            }
            guard !scanError else { throw invalid }
        }
        guard files > 0 else { throw invalid }
        if let updated { try updated.write(to: manifestURL, options: .atomic) }
        return .init(initializerRemoved: updated != nil,
                     manifestBytesRemoved: original.count - (updated?.count ?? original.count),
                     sdkFiles: files, filesChanged: changed, debugLinesRemoved: lines)
    }
}
