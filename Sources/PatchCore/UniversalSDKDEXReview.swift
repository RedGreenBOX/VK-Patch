import Foundation

/// Original DEX inventory cross-check, not an instruction-level call graph
/// or permission to remove any class. IDs may be present without a call.
public struct UniversalSDKDEXAudit: Codable, Sendable {
    public struct Group: Codable, Sendable {
        public let members: [String]
        public let definitions: Int
        public let typeIDs: Int
        public let methodIDs: Int
        public let fieldIDs: Int
        public let crossDEXTypes: Int
        public let crossDEXMethods: Int
        public let crossDEXFields: Int
        public let examples: [String]
    }
    public var expectedDEX = 0
    public var scannedDEX = 0
    public var expectedClasses = 0
    public var scannedClasses = 0
    public var missingClasses = 0
    public var unexpectedClasses = 0
    public var bytesScanned: UInt64 = 0
    public var complete = false
    public var error: String? = nil
    public var groups: [Group] = []
    public var dispatch: UniversalSDKDispatchAudit? = nil
    public var lines: [String] {
        var result = ["Сверка исходного DEX: \(scannedDEX)/\(expectedDEX) файлов, \(scannedClasses)/\(expectedClasses) классов, \(bytesScanned) байт.",
                      "Расхождения со Smali: отсутствующих \(missingClasses), дополнительных \(unexpectedClasses)."]
        if let error { result.append("DEX-анализ не завершён: "+error) }
        for g in groups.prefix(16) {
            result.append("  \(g.definitions)/\(g.members.count) определений · ID типов \(g.typeIDs), методов \(g.methodIDs), полей \(g.fieldIDs) · в других DEX: \(g.crossDEXTypes)/\(g.crossDEXMethods)/\(g.crossDEXFields).")
            result.append("    "+g.members.prefix(4).joined(separator:", "))
            result += g.examples.prefix(4).map { "    "+$0 }
        }
        result.append("Типы и имена членов учитываются отдельно для каждого DEX, без подсчёта перегрузок. Ссылки между DEX — записи в файлах без определения соответствующего класса. Это не доказательство вызова или отсутствия зависимости. Удаление не разрешается.")
        result += dispatch?.lines ?? []
        return result
    }
}

enum UniversalSDKDEXReview {
    static let maxDEX = 64
    static let maxTotal: UInt64 = 384*1024*1024
    static let maxClasses = 200_000
    static let maxIDs = 1_000_000
    static let maxDescriptorBytes = 64*1024*1024
    private static let invalid = PatchError("Некорректный DEX или превышен бюджет инвентаризации.")

    struct FileInventory {
        var classes = Set<String>()
        var types = Set<String>()
        var methods = Set<String>()
        var fields = Set<String>()
    }

    static func owner(_ key:String) -> String? {
        guard let arrow = key.range(of:"->") else { return nil }
        return String(key[..<arrow.lowerBound])
    }

    static func summarize(_ files:[String:FileInventory],expected:Set<String>,batches:[[String]]) -> UniversalSDKDEXAudit {
        var audit = UniversalSDKDEXAudit()
        audit.expectedDEX = files.count; audit.scannedDEX = files.count; audit.expectedClasses = expected.count
        var definitions:[String:String] = [:]
        for file in files.keys.sorted() {
            for cls in files[file]?.classes ?? [] {
                guard definitions.updateValue(file,forKey:cls) == nil else {
                    audit.error = "Повторное определение класса в нескольких DEX."; return audit
                }
            }
        }
        let actual = Set(definitions.keys)
        audit.scannedClasses = actual.count
        audit.missingClasses = expected.subtracting(actual).count
        audit.unexpectedClasses = actual.subtracting(expected).count
        guard actual == expected else { audit.error = "Инвентарь DEX не совпадает с исходным Smali."; return audit }
        // One traversal of the ID inventory, rather than one per batch.
        // Overlapping groups are rejected: each class has one batch.
        let listed = batches.prefix(UniversalSDKCleanup.maxExamples).map { $0.sorted() }
        var groupByClass:[String:Int] = [:]
        for (i,members) in listed.enumerated() {
            guard !members.isEmpty,members.count <= UniversalSDKCleanup.maxBatchClasses else {
                audit.error = "Некорректный состав диагностической группы."; return audit
            }
            for cls in members {
                guard actual.contains(cls),groupByClass.updateValue(i,forKey:cls) == nil else {
                    audit.error = "Неизвестный класс или пересечение диагностических групп."; return audit
                }
            }
        }
        struct Counts {
            var types = 0,methods = 0,fields = 0,crossT = 0,crossM = 0,crossF = 0
            var examples:[String] = []
        }
        var counts = Array(repeating:Counts(),count:listed.count)
        for name in files.keys.sorted() {
            guard let f = files[name] else { continue }
            for type in f.types.sorted() {
                guard let i = groupByClass[type] else { continue }
                counts[i].types += 1
                if definitions[type] != name {
                    counts[i].crossT += 1
                    if counts[i].examples.count < 16 { counts[i].examples.append(name+" · тип "+type) }
                }
            }
            for key in f.methods.sorted() {
                guard let cls = owner(key),let i = groupByClass[cls] else { continue }
                counts[i].methods += 1
                if definitions[cls] != name {
                    counts[i].crossM += 1
                    if counts[i].examples.count < 16 { counts[i].examples.append(name+" · метод "+key) }
                }
            }
            for key in f.fields.sorted() {
                guard let cls = owner(key),let i = groupByClass[cls] else { continue }
                counts[i].fields += 1
                if definitions[cls] != name {
                    counts[i].crossF += 1
                    if counts[i].examples.count < 16 { counts[i].examples.append(name+" · поле "+key) }
                }
            }
        }
        for (i,members) in listed.enumerated() {
            let c = counts[i]
            audit.groups.append(.init(members:members,definitions:members.count,typeIDs:c.types,
                methodIDs:c.methods,fieldIDs:c.fields,crossDEXTypes:c.crossT,crossDEXMethods:c.crossM,
                crossDEXFields:c.crossF,examples:c.examples))
        }
        audit.complete = true
        return audit
    }

    static func scan(apk:URL,archive:APKArchive,expected:Set<String>,batches:[[String]],
                     progress:(Int,Int)->Void) -> UniversalSDKDEXAudit {
        let names = archive.dex.sorted()
        var audit = UniversalSDKDEXAudit()
        audit.expectedDEX = names.count; audit.expectedClasses = expected.count
        guard !names.isEmpty,names.count <= maxDEX,expected.count <= maxClasses else {
            audit.error = "Превышен лимит DEX или отсутствует инвентарь."; return audit
        }
        let targets = Set(batches.prefix(UniversalSDKCleanup.maxExamples).flatMap { $0 })
        var inventory:[String:FileInventory] = [:], allClasses = Set<String>()
        var ids = 0, descriptorBytes = 0
        var dispatch = UniversalSDKDispatchReview.Index()
        dispatch.watch(targets)
        do {
            for name in names {
                guard let entry = archive.entries[name],entry.size <= UInt64(GISMusicDEX.maxDexBytes),
                      entry.size <= maxTotal-audit.bytesScanned else { throw invalid }
                let data = try APKInspector.readEntry(apk,name:name,maxBytes:GISMusicDEX.maxDexBytes)
                guard UInt64(data.count) == entry.size else { throw invalid }
                audit.bytesScanned += entry.size
                var file = FileInventory()
                func account(_ key:String) throws {
                    guard ids < maxIDs,key.utf8.count <= maxDescriptorBytes-descriptorBytes else { throw invalid }
                    ids += 1; descriptorBytes += key.utf8.count
                }
                var duplicate = false
                _ = try GISMusicDEX.inspect(data,name:name,visitClass:{
                    if allClasses.count >= maxClasses || !allClasses.insert($0).inserted { duplicate = true }
                    if !duplicate { file.classes.insert($0) }
                },visitType:{
                    let cls = String($0.drop(while:{ $0 == "[" }))
                    if targets.contains(cls) { file.types.insert(cls) }
                },visitMethod:{ key,value in
                    dispatch.method(key,flags:value.flags)
                },visitField:{ key,value in
                    dispatch.field(key,value:value)
                },visitShape:{ key,value in
                    dispatch.shape(key,value)
                },visitMemberID:{ key,method in
                    guard let cls = owner(key),targets.contains(cls) else { return }
                    try account(key)
                    if method { file.methods.insert(key) } else { file.fields.insert(key) }
                },visitAllShapes:true,memberOwnerFilter:{ _ in true },memberIDOwnerFilter:targets.contains,
                   resolveAllCodeTargets:true,visitDependencyCode:{ caller,words,count,fieldCount,resolve,resolveField in
                    try withoutActuallyEscaping(resolveField) { fieldResolver in
                        try dispatch.body(words,methodCount:count,caller:caller,fieldCount:fieldCount,resolveField:fieldResolver,resolve:resolve)
                    }
                })
                guard !duplicate else { throw invalid }
                inventory[name] = file
                audit.scannedDEX += 1; progress(audit.scannedDEX,names.count)
            }
            var result = summarize(inventory,expected:expected,batches:batches)
            result.bytesScanned = audit.bytesScanned
            result.dispatch = dispatch.finish(expected:expected.count,inventoryComplete:result.complete)
            return result
        } catch {
            audit.scannedClasses = allClasses.count
            audit.error = "Не удалось полностью разобрать исходные таблицы DEX."
            audit.dispatch = dispatch.finish(expected:expected.count,inventoryComplete:false)
            return audit
        }
    }
}
