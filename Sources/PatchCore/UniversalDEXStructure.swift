import Foundation

/// Exact declaration changes planned in the workspace, not a permission to
/// modify additional methods. The final DEX must match this delta.
public struct UniversalDEXDeclarationDelta: Codable, Sendable {
    public var added: [String] = []
    public var removed: [String] = []
}

public struct UniversalDEXStructureAudit: Codable, Sendable {
    public let classes: Int
    public let fields: Int
    public let methods: Int
    public let addedMethods: Int
    public let removedMethods: Int
    public let removedClasses: Int
    public var originalInvokes: UniversalSDKInvokeAudit? = nil
    public var rebuiltInvokes: UniversalSDKInvokeAudit? = nil
    public var invokeComparison: UniversalSDKInvokeComparison? = nil
    public var verifiedPrivacyHelpers: Int? = nil
    public var bodyAudit: UniversalDEXBodyAudit? = nil
    public var lines: [String] {
        var result = ["Итоговый DEX: проверено \(classes) классов, \(fields) полей, \(methods) методов.",
         "Подтверждён только запланированный состав объявлений: добавлено методов \(addedMethods), удалено методов \(removedMethods), удалено классов \(removedClasses). Флаги сохранённых методов, поля и наследование сверены.",
         "Структурная проверка не доказывает эквивалентность тел методов, исполнение на Android или работоспособность авторизации."]
        if let originalInvokes { result.append("Исходный APK · вызовы SDK"); result += originalInvokes.lines }
        if let rebuiltInvokes { result.append("Подписанный APK · вызовы SDK"); result += rebuiltInvokes.lines }
        result += invokeComparison?.lines ?? []
        if let verifiedPrivacyHelpers { result.append("Проверено точных тел переключателей SDK: \(verifiedPrivacyHelpers).") }
        result += bodyAudit?.lines ?? []
        return result
    }
}

enum UniversalDEXStructure {
    static let maxClasses = 200_000
    static let maxMembers = 1_000_000
    static let maxDescriptorBytes = 128*1024*1024
    static let maxTotal: UInt64 = 384*1024*1024
    static let maxDelta = 10_000
    private static let invalid = PatchError("Универсальный режим: не подтверждён состав объявлений итогового DEX. APK не опубликован.")

    struct Method: Equatable {
        let flags: Int
        let hasCode: Bool
    }
    struct Snapshot {
        var classes = Set<String>()
        var types = Set<String>()
        var fields:[String:GISMusicMembers.Field] = [:]
        var shapes:[String:GISMusicMembers.Shape] = [:]
        var methods:[String:Method] = [:]
        var invokes: UniversalSDKInvokeAudit? = nil
        var invokeCounts: [UniversalSDKInvokeDelta.Key:Int]? = nil
        var verifiedHelpers = Set<String>()
        var shortBodies = UniversalDEXBodyReview.Inventory()
    }
    static func owner(_ key:String) -> String? {
        UniversalSDKDEXReview.owner(key)
    }

    /// The inputs are original and final Smali of already validated edits.
    /// Full declaration keys, including signatures, avoid overload confusion.
    static func declarations(_ source:String) throws -> Set<String> {
        var cls:String?, keys = Set<String>()
        try SmaliDirectiveScan.forEach(source) { raw in
            let text = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            let words = text.split(whereSeparator:\.isWhitespace)
            guard let first = words.first else { return }
            if first == ".class" {
                guard cls == nil,let last = words.last,last.hasPrefix("L"),last.hasSuffix(";") else { throw invalid }
                cls = String(last)
            } else if first == ".method" {
                guard let cls,let signature = words.last,signature.contains("("),signature.contains(")"),
                      keys.insert(cls+"->"+signature).inserted else { throw invalid }
            }
        }
        guard cls != nil else { throw invalid }
        return keys
    }
    static func delta(before:String,after:String) throws -> UniversalDEXDeclarationDelta {
        let old = try declarations(before),new = try declarations(after)
        return .init(added:new.subtracting(old).sorted(),removed:old.subtracting(new).sorted())
    }

    static func snapshot(apk:URL,archive:APKArchive,bodyPlan:UniversalDEXBodyPlan? = nil,
                         projectLocalEdits:Bool = false) throws -> Snapshot {
        var result = Snapshot()
        let names = archive.dex.sorted()
        guard !names.isEmpty,names.count <= UniversalSDKDEXReview.maxDEX else { throw invalid }
        var bytes:UInt64 = 0, descriptorBytes = 0
        var invokeIndex = UniversalSDKInvokeReview.Index()
        let localEdits = UniversalDEXLocalEditReview.index(bodyPlan)
        let excludedBodies = UniversalDEXBodyReview.excludedFromCapture(bodyPlan,localKeys:Set(localEdits.keys))
        func account(_ key:String) throws {
            guard key.utf8.count <= maxDescriptorBytes-descriptorBytes else { throw invalid }
            descriptorBytes += key.utf8.count
        }
        let source = APKEntryStream.Reader(apk, names: names)
        for name in names {
            guard let entry = archive.entries[name],entry.size <= UInt64(GISMusicDEX.maxDexBytes),
                  entry.size <= maxTotal-bytes else { throw invalid }
            let data = try APKInspector.readDEX(source, name: name, maxBytes: GISMusicDEX.maxDexBytes, expectedSize: entry.size)
            guard UInt64(data.count) == entry.size else { throw invalid }
            bytes += entry.size
            var duplicate = false, overflow = false
            _ = try GISMusicDEX.inspect(data,name:name,visitClass:{
                if result.classes.count >= maxClasses || !result.classes.insert($0).inserted { duplicate = true }
            },visitType:{
                let type = String($0.drop(while:{ $0 == "[" }))
                if result.types.count >= maxMembers { overflow = true }
                else if !result.types.contains(type) {
                    if type.utf8.count > maxDescriptorBytes-descriptorBytes { overflow = true }
                    else { descriptorBytes += type.utf8.count; result.types.insert(type) }
                }
            },visitMethod:{ key,value in
                guard result.methods.count+result.fields.count < maxMembers,result.methods[key] == nil else { throw invalid }
                try account(key)
                result.methods[key] = .init(flags:value.flags,hasCode:value.codeUnits > 0)
            },visitField:{ key,value in
                guard result.methods.count+result.fields.count < maxMembers,result.fields[key] == nil else { throw invalid }
                try account(key); result.fields[key] = value
            },visitShape:{ key,value in
                guard result.shapes.count < maxClasses,result.shapes[key] == nil else { throw invalid }
                try account(key)
                if let superclass = value.superclass { try account(superclass) }
                for name in value.interfaces { try account(name) }
                result.shapes[key] = value
            },visitMAXShortBody:{ key,body in
                if let edit = localEdits[key] {
                    let normalized = projectLocalEdits ? UniversalDEXLocalEditReview.project(body,edit:edit) :
                        UniversalDEXPayloadReview.align(body,edit:edit)
                    if let normalized { result.shortBodies.add(key,normalized) }
                } else { result.shortBodies.add(key,body) }
            },visitAllShapes:true,memberOwnerFilter:{ _ in true },visitSDKCode:{ caller,words,count,resolve in
                try invokeIndex.add(caller:caller,words:words,methodCount:count,resolve:resolve)
            },visitPrivacyHelper:{ key,verified in
                if verified {
                    guard result.verifiedHelpers.count < maxDelta,result.verifiedHelpers.insert(key).inserted else { throw invalid }
                }
            },shortBodyFilter:{ !excludedBodies.contains($0) },shortBodyMaxUnits:UniversalDEXBodyReview.maxUnits,
                shortBodyBudget:{ units in result.shortBodies.reserve(units) })
            guard !duplicate,!overflow else { throw invalid }
        }
        guard !result.classes.isEmpty,Set(result.shapes.keys) == result.classes else { throw invalid }
        result.invokes = invokeIndex.audit
        result.invokeCounts = invokeIndex.inventory.counts
        return result
    }

    static func verify(original:Snapshot,rebuilt:Snapshot,removedClasses:Set<String>,
                       delta:UniversalDEXDeclarationDelta,invokePlan:UniversalSDKInvokeDelta? = nil,bodyPlan:UniversalDEXBodyPlan? = nil) throws -> UniversalDEXStructureAudit {
        let added = Set(delta.added),removed = Set(delta.removed)
        guard delta.added.count == added.count,delta.removed.count == removed.count,
              added.count+removed.count <= maxDelta,added.isDisjoint(with:removed),
              removedClasses.isSubset(of:original.classes),
              rebuilt.classes.count == original.classes.count-removedClasses.count,
              rebuilt.classes.allSatisfy({ original.classes.contains($0) && !removedClasses.contains($0) }),
              rebuilt.types.isDisjoint(with:removedClasses),
              rebuilt.shapes.count == original.shapes.count-removedClasses.count,
              rebuilt.shapes.allSatisfy({ !removedClasses.contains($0.key) && original.shapes[$0.key] == $0.value }),
              rebuilt.fields == original.fields,
              removed.allSatisfy({ original.methods[$0] != nil }),
              added.allSatisfy({ original.methods[$0] == nil }),
              rebuilt.methods.count == original.methods.count-removed.count+added.count else { throw invalid }
        // Empty marker classes must actually be empty in the original DEX.
        guard original.methods.keys.allSatisfy({ owner($0).map{ !removedClasses.contains($0) } ?? false }),
              original.fields.keys.allSatisfy({ owner($0).map{ !removedClasses.contains($0) } ?? false }) else { throw invalid }
        var commonCode = Set<String>()
        for (key,value) in original.methods {
            if removed.contains(key) {
                guard value.flags == 10,value.hasCode,key.hasSuffix(")V"),
                      rebuilt.methods[key] == nil else { throw invalid }
            } else {
                guard rebuilt.methods[key] == value else { throw invalid }
                if value.hasCode { commonCode.insert(key) }
            }
        }
        for key in added {
            guard let split = key.range(of:"->"),key[split.upperBound...].hasPrefix(UniversalModificationRules.helperPrefix),
                  rebuilt.methods[key] == Method(flags:10,hasCode:true),key.hasSuffix(")V"),
                  rebuilt.verifiedHelpers.contains(key) else {
                throw PatchError("Универсальный режим: не подтверждено тело нового переключателя SDK. APK не опубликован.")
            }
        }
        let comparison = UniversalSDKInvokeReconciliation.compare(original:original.invokeCounts,rebuilt:rebuilt.invokeCounts,
            plan:invokePlan,originalComplete:original.invokes?.complete == true,rebuiltComplete:rebuilt.invokes?.complete == true)
        // Reject proven discrepancies. Incomplete diagnostics do not imply
        // a discrepancy and retain their explicitly unconfirmed status.
        if comparison.limitation == nil, comparison.differences > 0 {
            throw PatchError("Универсальный режим: обнаружены незапланированные изменения вызовов SDK. APK не опубликован.")
        }
        var bodyAudit = UniversalDEXBodyReview.compare(original:original.shortBodies,rebuilt:rebuilt.shortBodies,
            commonCode:commonCode,plan:bodyPlan)
        bodyAudit.localAudit = UniversalDEXLocalEditReview.compare(original:original.shortBodies,rebuilt:rebuilt.shortBodies,
            commonCode:commonCode,plan:bodyPlan)
        return .init(classes:rebuilt.classes.count,fields:rebuilt.fields.count,methods:rebuilt.methods.count,
                     addedMethods:added.count,removedMethods:removed.count,removedClasses:removedClasses.count,
                     originalInvokes:original.invokes,rebuiltInvokes:rebuilt.invokes,
                     invokeComparison:comparison,verifiedPrivacyHelpers:added.count,bodyAudit:bodyAudit)
    }
}
