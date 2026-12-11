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
    public var sharedDEXReads: Int? = nil
    public var separateDEXReads: Int? = nil
    public var lines: [String] {
        var result = ["Сверка исходного DEX: \(scannedDEX)/\(expectedDEX) файлов, \(scannedClasses)/\(expectedClasses) классов, \(bytesScanned) байт.",
                      "Расхождения со Smali: отсутствующих \(missingClasses), дополнительных \(unexpectedClasses)."]
        if let sharedDEXReads { result.append("Чтение исходных DEX: совместно с ресурсами \(sharedDEXReads), отдельно \(separateDEXReads ?? 0).") }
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

    /// One sequential, run-local consumer. Resource analysis may supply
    /// already extracted bytes; no raw DEX buffer is retained here.
    /// A failed structural scan never aborts the independent resource scan.
    final class ScanSession {
        private let archive:APKArchive
        private let expected:Set<String>
        private let batches:[[String]]
        private let names:[String]
        private let targets:Set<String>
        private var audit = UniversalSDKDEXAudit()
        private var inventory:[String:FileInventory] = [:]
        private var allClasses = Set<String>()
        private var ids = 0, descriptorBytes = 0
        private var dispatch = UniversalSDKDispatchReview.Index()
        private var finished: UniversalSDKDEXAudit? = nil

        init(archive:APKArchive,expected:Set<String>,batches:[[String]]) {
            self.archive = archive
            self.expected = expected
            self.batches = batches
            names = archive.dex.sorted()
            targets = Set(batches.prefix(UniversalSDKCleanup.maxExamples).flatMap { $0 })
            audit.expectedDEX = names.count; audit.expectedClasses = expected.count
            audit.sharedDEXReads = 0; audit.separateDEXReads = 0
            dispatch.watch(targets)
            if names.isEmpty || names.count > maxDEX || expected.count > maxClasses {
                audit.error = "Превышен лимит DEX или отсутствует инвентарь."
            }
        }

        private func account(_ key:String) throws {
            guard ids < maxIDs,key.utf8.count <= maxDescriptorBytes-descriptorBytes else { throw invalid }
            ids += 1; descriptorBytes += key.utf8.count
        }

        private func size(_ name:String) throws -> UInt64 {
            guard let entry = archive.entries[name],entry.size <= UInt64(GISMusicDEX.maxDexBytes),
                  entry.size <= maxTotal-audit.bytesScanned else { throw invalid }
            return entry.size
        }

        private func fail() {
            audit.scannedClasses = allClasses.count
            audit.error = "Не удалось полностью разобрать исходные таблицы DEX."
        }

        func consume(_ name:String,_ data:Data,shared:Bool) {
            guard finished == nil,audit.error == nil else { return }
            do {
                guard audit.scannedDEX < names.count,names[audit.scannedDEX] == name,
                      UInt64(data.count) == (try size(name)) else { throw invalid }
                if shared { audit.sharedDEXReads = (audit.sharedDEXReads ?? 0)+1 }
                else { audit.separateDEXReads = (audit.separateDEXReads ?? 0)+1 }
                audit.bytesScanned += UInt64(data.count)
                var file = FileInventory(), duplicate = false
                _ = try GISMusicDEX.inspect(data,name:name,visitClass:{
                    if self.allClasses.count >= maxClasses || !self.allClasses.insert($0).inserted { duplicate = true }
                    if !duplicate { file.classes.insert($0) }
                },visitType:{
                    let cls = String($0.drop(while:{ $0 == "[" }))
                    if self.targets.contains(cls) { file.types.insert(cls) }
                },visitMethod:{ key,value in
                    self.dispatch.method(key,flags:value.flags)
                },visitField:{ key,value in
                    self.dispatch.field(key,value:value)
                },visitShape:{ key,value in
                    self.dispatch.shape(key,value)
                },visitMemberID:{ key,method in
                    guard let cls = owner(key),self.targets.contains(cls) else { return }
                    try self.account(key)
                    if method { file.methods.insert(key) } else { file.fields.insert(key) }
                },visitAllShapes:true,memberOwnerFilter:{ _ in true },memberIDOwnerFilter:targets.contains,
                   resolveAllCodeTargets:true,visitDependencyCode:{ caller,words,count,fieldCount,resolve,resolveField in
                    try withoutActuallyEscaping(resolveField) { fieldResolver in
                        try self.dispatch.body(words,methodCount:count,caller:caller,fieldCount:fieldCount,resolveField:fieldResolver,resolve:resolve)
                    }
                })
                guard !duplicate else { throw invalid }
                inventory[name] = file
                audit.scannedDEX += 1
            } catch { fail() }
        }

        /// Complete the exact original traversal if the resource consumer
        /// stopped early (including no named resource candidates).
        func finish(read:(String,Int)throws->Data,progress:(Int,Int)->Void) -> UniversalSDKDEXAudit {
            if let finished { return finished }
            if audit.scannedDEX > 0 { progress(audit.scannedDEX,names.count) }
            while audit.error == nil,audit.scannedDEX < names.count {
                let name = names[audit.scannedDEX]
                do {
                    _ = try size(name)
                    let data = try read(name,GISMusicDEX.maxDexBytes)
                    consume(name,data,shared:false)
                    if audit.error == nil { progress(audit.scannedDEX,names.count) }
                } catch { fail() }
            }
            if audit.error == nil {
                var result = summarize(inventory,expected:expected,batches:batches)
                result.bytesScanned = audit.bytesScanned
                result.sharedDEXReads = audit.sharedDEXReads
                result.separateDEXReads = audit.separateDEXReads
                result.dispatch = dispatch.finish(expected:expected.count,inventoryComplete:result.complete)
                return release(result)
            }
            audit.dispatch = dispatch.finish(expected:expected.count,inventoryComplete:false)
            return release(audit)
        }

        // Retain only the final report, not per-file inventories and the
        // working dispatch index. Repeated finish calls remain idempotent.
        private func release(_ result:UniversalSDKDEXAudit) -> UniversalSDKDEXAudit {
            finished = result
            inventory.removeAll(keepingCapacity:false)
            allClasses.removeAll(keepingCapacity:false)
            dispatch = .init()
            return result
        }
    }

    static func scan(apk:URL,archive:APKArchive,expected:Set<String>,batches:[[String]],
                     progress:(Int,Int)->Void) -> UniversalSDKDEXAudit {
        let session = ScanSession(archive:archive,expected:expected,batches:batches)
        let source = APKEntryStream.Reader(apk, names: archive.dex.sorted())
        return session.finish(read:{ name,limit in
            try APKInspector.readDEX(source, name: name, maxBytes: limit, expectedSize: archive.entries[name]?.size)
        },progress:progress)
    }
}
