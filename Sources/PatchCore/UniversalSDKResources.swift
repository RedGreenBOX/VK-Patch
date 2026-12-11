import Foundation

/// Namespace/name attribution is a hint, not proof of SDK ownership.
/// The report never authorizes deletion.
public struct UniversalSDKResourceAudit: Codable, Sendable {
    public struct Family: Codable, Sendable {
        public let name: String
        public let ids: Int
        public let protectedIDs: Int
    }
    public var tableIDs = 0
    public var variants = 0
    public var complexVariants = 0
    public var namedIDs = 0
    public var sharedFiles = 0
    public var tableProtected = 0
    public var dexRoots = 0
    public var payloadRoots = 0
    public var protectedIDs = 0
    public var dexExpected = 0
    public var dexScanned = 0
    public var payloadExpected = 0
    public var payloadScanned = 0
    public var bytesScanned: UInt64 = 0
    public var reviewFiles: Int? = nil
    public var reviewBytes: UInt64? = nil
    public var examples: [String] = []
    public var families: [Family] = []
    public var error: String? = nil
    public var lines: [String] {
        var lines = ["SDK resources.arsc: \(tableIDs) ID, \(variants) вариантов, \(complexVariants) bags; \(namedIDs) ID по известным префиксам.",
                     "Защита: таблица \(tableProtected), исходный DEX \(dexRoots), манифест/файлы \(payloadRoots); всего \(protectedIDs) ID, совместных файлов \(sharedFiles).",
                     "Покрытие: DEX \(dexScanned)/\(dexExpected), остальные файлы \(payloadScanned)/\(payloadExpected), прочитано \(bytesScanned) байт."]
        if let n = reviewFiles,let bytes = reviewBytes { lines.append("Для ручной проверки: \(n) файлов, \(bytes) байт распакованных; не прогноз экономии APK.") }
        if let error { lines.append("Неполный анализ ресурсов SDK: " + error) }
        lines.append("Префикс не доказывает принадлежность SDK. Ссылки из исходного DEX сохраняются даже после отключения вызовов. Динамические ID, вложенные архивы и runtime-ресурсы не доказаны; удаление запрещено.")
        lines += families.prefix(32).map { "  " + $0.name + ": \($0.ids) ID, защищено \($0.protectedIDs)" }
        return lines
    }
}

enum UniversalSDKResources {
    static let maxFile: UInt64 = 128*1024*1024
    static let maxTotal: UInt64 = 512*1024*1024
    static let maxNamedIDs = 20_000
    static let maxTokens = 4_000_000
    private static let invalid = PatchError("Неподдерживаемый формат, отсутствующий файл или превышение бюджета.")
    // Omit generic ad_, banner_, analytics_ and shared Google resources.
    static let prefixes: [(String,String)] = [
        ("applovin_","AppLovin"),("mbridge_","Mintegral"),("pangle_","Pangle"),
        ("ironsource_","ironSource"),("unityads_","Unity Ads"),("vungle_","Vungle"),
        ("inmobi_","InMobi"),("mytarget_","myTarget"),("yandex_mobileads_","Yandex Ads"),
        ("appmetrica_","AppMetrica"),("mixpanel_","Mixpanel"),("appsflyer_","AppsFlyer"),
        ("firebase_crashlytics_","Crashlytics"),("firebase_performance_","Firebase Performance"),
        ("sentry_","Sentry"),("bugsnag_","Bugsnag"),("amplitude_","Amplitude"),
        ("flurry_","Flurry"),("datadog_","Datadog")
    ]
    static func family(_ name: String) -> String? {
        prefixes.first { name.hasPrefix($0.0) }?.1
    }
    static func names(_ data: Data,index: [String:Set<UInt32>],budget: inout Int) -> Set<UInt32>? {
        guard !index.isEmpty else { return [] }
        var result = Set<UInt32>()
        func allowed(_ b: UInt8) -> Bool {
            (65...90).contains(b) || (97...122).contains(b) || (48...57).contains(b) || b == 95
        }
        return data.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) -> Set<UInt32>? in
            for (step,alignment) in [(1,0),(2,0),(2,1)] {
                var i = alignment
                while i <= bytes.count-step {
                    let start = i
                    var underscore = false
                    while i <= bytes.count-step,allowed(bytes[i]),step == 1 || bytes[i+1] == 0 {
                        if bytes[i] == 95 { underscore = true }
                        i += step
                    }
                    let length = (i-start)/step
                    if underscore && length >= 6 {
                        guard budget > 0,length <= 4096 else { return nil }
                        budget -= 1
                        let token = String(decoding:stride(from:start,to:i,by:step).map { bytes[$0] },as:UTF8.self)
                        if let ids = index[token] { result.formUnion(ids) }
                    }
                    if i <= bytes.count-step { i += step }
                }
            }
            return result
        }
    }

    static func scan(apk: URL,archive: APKArchive,root: URL,manifest: Data,
                     observeDEX: ((String,Data)->Void)? = nil,
                     progress: (Int,Int)->Void) -> UniversalSDKResourceAudit {
        var report = UniversalSDKResourceAudit()
        guard archive.entries["resources.arsc"] != nil else {
            report.error = "Таблица ресурсов отсутствует."; return report
        }
        let paths = archive.entries.keys.filter {
            $0 != "AndroidManifest.xml" && $0 != "resources.arsc" &&
            !APKArchive.isDex($0) && !APKArchive.isSignature($0)
        }.sorted()
        let dexNames = archive.dex.sorted()
        let source = APKEntryStream.Reader(apk, names: dexNames + ["resources.arsc"])
        report.dexExpected = dexNames.count
        report.payloadExpected = paths.count+1
        var tokenBudget = maxTokens
        var dexRoots = Set<UInt32>(), payloadRoots = Set<UInt32>()
        var table: GISResourceAudit?
        do {
            let data = try APKInspector.readEntry(source, name: "resources.arsc", maxBytes: 32*1024*1024)
            guard UInt64(data.count) == archive.entries["resources.arsc"]?.size else { throw invalid }
            let parsed = try GISResourceTable.inspect(data,files:archive.entries.filter{$0.key.hasPrefix("res/")}.mapValues(\.size),
                                                      matches:{ family($0) != nil })
            table = parsed
            report.tableIDs = parsed.resourceCount; report.variants = parsed.variantCount
            report.complexVariants = parsed.complexVariants; report.namedIDs = parsed.sdkResources.count
            report.sharedFiles = parsed.sharedFiles; report.tableProtected = parsed.protectedByTable
            guard parsed.error == nil, parsed.sdkResources.count <= maxNamedIDs else { throw invalid }
            let candidates = Set(parsed.sdkResources.map(\.id))
            if candidates.isEmpty {
                report.reviewFiles = 0; report.reviewBytes = 0
                return report
            }
            var nameIndex: [String:Set<UInt32>] = [:]
            for item in parsed.sdkResources { nameIndex[item.name,default:[]].insert(item.id) }
            func inspect(_ bytes: Data) throws -> Set<UInt32> {
                guard UInt64(bytes.count) <= maxTotal-report.bytesScanned else { throw invalid }
                report.bytesScanned += UInt64(bytes.count)
                guard let named = names(bytes,index:nameIndex,budget:&tokenBudget) else { throw invalid }
                return named.union(GISResourceReferences.numericMatches(bytes,candidates:candidates))
            }
            for path in dexNames {
                guard let size = archive.entries[path]?.size,size <= maxFile,
                      size <= maxTotal-report.bytesScanned else { throw invalid }
                let dex = try APKInspector.readDEX(source, name: path, maxBytes: Int(maxFile), expectedSize: size)
                guard UInt64(dex.count) == size,dex.count >= 112,
                      dex.prefix(4).elementsEqual([0x64,0x65,0x78,0x0a]) else { throw invalid }
                observeDEX?(path,dex)
                dexRoots.formUnion(try inspect(dex))
                report.dexScanned += 1
            }
            payloadRoots.formUnion(try inspect(manifest))
            payloadRoots.formUnion(try GISResourceReferences.binaryXML(manifest,candidates:candidates))
            report.payloadScanned += 1
            let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
            for path in paths {
                guard let size = archive.entries[path]?.size,size <= maxFile,
                      size <= maxTotal-report.bytesScanned else { throw invalid }
                let url = root.appendingPathComponent(path)
                let info = try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                guard info.isRegularFile == true,info.isSymbolicLink != true,info.fileSize == Int(size),
                      Engine.scanPath(url.resolvingSymlinksInPath().path) == rootPath+"/"+path else { throw invalid }
                let bytes = try Data(contentsOf:url,options:.mappedIfSafe)
                guard UInt64(bytes.count) == size else { throw invalid }
                payloadRoots.formUnion(try inspect(bytes))
                if bytes.prefix(4).elementsEqual([3,0,8,0]) {
                    payloadRoots.formUnion(try GISResourceReferences.binaryXML(bytes,candidates:candidates))
                }
                report.payloadScanned += 1
                if report.payloadScanned%128 == 0 || report.payloadScanned == report.payloadExpected {
                    progress(report.payloadScanned,report.payloadExpected)
                }
            }
        } catch { report.error = error.localizedDescription }
        report.dexRoots = dexRoots.count; report.payloadRoots = payloadRoots.count
        if let table {
            let protected = GISResourceReferences.resolve(table:table,roots:dexRoots.union(payloadRoots))
            report.protectedIDs = protected.count
            let groups = Dictionary(grouping:table.sdkResources,by:{family($0.name) ?? "Unknown"})
            report.families = groups.keys.sorted().map { key in
                let entries = groups[key] ?? []
                return .init(name:key,ids:entries.count,protectedIDs:entries.filter{protected.contains($0.id)}.count)
            }
            if report.error == nil,report.dexScanned == report.dexExpected,report.payloadScanned == report.payloadExpected {
                let blocked = Set(table.sdkResources.filter{protected.contains($0.id)}.flatMap(\.files))
                let files = table.reviewFiles.filter{!blocked.contains($0)}
                report.reviewFiles = files.count
                report.reviewBytes = files.reduce(UInt64(0)) { $0+(archive.entries[$1]?.size ?? 0) }
                report.examples = Array(files.prefix(128))
            }
        }
        return report
    }
}
