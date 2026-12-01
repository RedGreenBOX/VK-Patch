import Foundation

public struct UniversalSDKMarkerAudit: Codable, Sendable {
    public var candidates = 0
    public var available = 0
    public var protected = 0
    public var removed: [String] = []
    public var examples: [String] = []
    public var blocker: String? = nil
    public var utilityCandidates: Int? = nil
    public var utilityRemoved: Int? = nil
    public var lines: [String] {
        var result = ["Изолированные интерфейсы и простые классы SDK: кандидатов \(candidates), доступно \(available), защищено \(protected), удалено \(removed.count)."]
        if let utilityCandidates { result.append("Простых классов: кандидатов \(utilityCandidates), удалено \(utilityRemoved ?? 0).") }
        if let blocker { result.append("Очистка SDK заблокирована: " + blocker) }
        result += examples.prefix(16).map { "  " + $0 }
        result.append("Эксперимент: APK без дополнительных файлов и обнаруженной динамической загрузки. Работа на Android не подтверждена.")
        return result
    }
}

/// Opt-in deletion of empty interfaces and strictly inert utility classes. Original
/// DEX cross-check and a complete reviewed group are necessary but not
/// sufficient: recheck original Smali and manifest, fail closed on unknown
/// payloads, dynamic API indicators or any matching simple-name substring.
enum UniversalSDKMarkerPruning {
    static let maxCandidates = 32
    static let maxBytes = 64*1024*1024
    private static let invalid = PatchError("SDK: не подтверждено удаление пустых интерфейсов. APK не создан.")
    private static let dynamic = [
        "Ljava/lang/Class;->", "Ljava/lang/ClassLoader;", "Ljava/lang/reflect/", "Ljava/lang/invoke/",
        "Ldalvik/system/", "Ljava/lang/System;->load", "Ljava/lang/Runtime;", "Lkotlin/reflect/",
        "Ljava/util/ServiceLoader;", "Ljava/io/Serializable;", "Landroid/os/Parcelable;",
        "Ljava/io/ObjectInputStream;", "Lkotlinx/serialization/", "Lcom/google/gson/",
        "Lcom/squareup/moshi/", "Landroidx/annotation/Keep;", "invoke-custom", "invoke-polymorphic",
        "Ljavax/script/", "Landroid/webkit/WebView;->addJavascriptInterface("
    ]
    struct Plan {
        var audit = UniversalSDKMarkerAudit()
        var entries: [Entry] = []
    }
    struct Entry {
        let owner: String
        let file: URL
        let original: String
    }
    static func eligibleArchive(_ archive:APKArchive?) -> Bool {
        guard let archive else { return false }
        return !archive.dex.isEmpty && archive.entries.keys.allSatisfy {
            $0 == "AndroidManifest.xml" || APKArchive.isDex($0) || APKArchive.isSignature($0)
        }
    }
    static func allowedOwner(_ owner:String) -> Bool {
        guard UniversalPrivacy.dependencyFamily(owner) != nil,
              owner.hasPrefix("L"),owner.hasSuffix(";"),owner.utf8.count <= 512,
              !owner.contains("$"),let name = owner.dropLast().split(separator:"/").last,
              name.utf8.count >= 8,
              owner.dropFirst().dropLast().utf8.allSatisfy({
                  (65...90).contains($0) || (97...122).contains($0) ||
                  (48...57).contains($0) || $0 == 95 || $0 == 47
              }), !owner.contains("//") else { return false }
        return true
    }
    static func isMarker(_ source:String,owner:String) -> Bool {
        allowedOwner(owner) && GISMusicPruning.emptyMarker(source,owner:owner)
    }
    static func eligible(_ source:String,owner:String) -> Bool {
        isMarker(source,owner:owner) || (allowedOwner(owner) && UniversalSDKUtilityClass.inspect(source,owner:owner))
    }
    static func hasDynamic(_ source:String) -> Bool {
        dynamic.contains(where:{source.contains($0)}) ||
        source.split(whereSeparator:\.isNewline).contains {
            let words = $0.split(whereSeparator:\.isWhitespace)
            return words.first == ".method" && words.contains("native")
        }
    }
    static func mentions(_ source:String,owner:String) -> Bool {
        guard let name = owner.dropLast().split(separator:"/").last else { return true }
        return source.contains(String(name))
    }
    static func plan(root:URL,manifest:Data,files:[URL],markers:[String:URL],
                     expected:Int,dexAudit:UniversalSDKDEXAudit?) throws -> Plan {
        var result = Plan()
        result.audit.candidates = markers.count
        func blocked(_ reason:String) -> Plan {
            result.audit.blocker = reason; result.audit.protected = markers.count
            return result
        }
        guard markers.count <= maxCandidates,files.count == expected,
              let dexAudit,dexAudit.complete,dexAudit.scannedClasses == expected else {
            return blocked("Не подтверждён полный инвентарь DEX.")
        }
        let groups = dexAudit.groups.filter {
            $0.definitions == $0.members.count && !$0.members.isEmpty &&
            $0.crossDEXTypes == 0 && $0.crossDEXMethods == 0 && $0.crossDEXFields == 0 &&
            $0.members.allSatisfy { markers[$0] != nil }
        }.map(\.members)
        let candidates = Set(groups.flatMap { $0 })
        guard !candidates.isEmpty else { return blocked("Нет целых групп допустимых классов без внешних ID.") }
        guard groups.reduce(0,{$0+$1.count}) == candidates.count else { throw invalid }
        let manifestText = String(decoding:manifest,as:UTF8.self)
        func wide(_ alignment:Int) -> String {
            String(decoding:stride(from:alignment,to:max(alignment,manifest.count-1),by:2).map {
                UInt16(manifest[$0]) | UInt16(manifest[$0+1])<<8
            },as:UTF16.self)
        }
        let wide0 = wide(0),wide1 = wide(1)
        var referenced = Set(candidates.filter {
            mentions(manifestText,owner:$0) || mentions(wide0,owner:$0) || mentions(wide1,owner:$0)
        })
        let rootPath = Engine.scanPath(root.resolvingSymlinksInPath().path)
        var bytes = 0, entries:[String:Entry] = [:]
        let byPath = Dictionary(uniqueKeysWithValues:markers.filter{candidates.contains($0.key)}.map { ($0.value.path,$0.key) })
        for file in files {
            let info = try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile == true,info.isSymbolicLink != true,let size = info.fileSize,size > 0,
                  size <= maxBytes-bytes,
                  Engine.scanPath(file.resolvingSymlinksInPath().path) == Engine.scanPath(file.path),
                  Engine.scanPath(file.path).hasPrefix(rootPath+"/") else { return blocked("Лимит или изменённый Smali.") }
            bytes += size
            let source = try String(contentsOf:file,encoding:.utf8)
            guard !hasDynamic(source) else { return blocked("Обнаружены JNI, рефлексия или динамическая загрузка.") }
            let owner = byPath[file.path]
            if let owner {
                guard eligible(source,owner:owner) else { throw invalid }
                entries[owner] = .init(owner:owner,file:file,original:source)
            }
            // Even another candidate's reference protects its target.
            for candidate in candidates where candidate != owner && !referenced.contains(candidate) {
                if mentions(source,owner:candidate) { referenced.insert(candidate) }
            }
        }
        guard Set(entries.keys) == candidates else { throw invalid }
        let selected = groups.filter { Set($0).isDisjoint(with:referenced) }.flatMap { $0 }.sorted()
        result.entries = selected.compactMap { entries[$0] }
        result.audit.available = selected.count
        result.audit.protected = markers.count-selected.count
        result.audit.examples = selected
        result.audit.utilityCandidates = entries.values.filter { !isMarker($0.original,owner:$0.owner) }.count
        return result
    }
    static func apply(_ plan:Plan) throws -> [String] {
        guard plan.audit.available == plan.entries.count,!plan.entries.isEmpty,
              plan.entries.count <= maxCandidates else { throw invalid }
        for entry in plan.entries {
            let info = try entry.file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard info.isRegularFile == true,info.isSymbolicLink != true,
                  try String(contentsOf:entry.file,encoding:.utf8) == entry.original,
                  eligible(entry.original,owner:entry.owner) else { throw invalid }
        }
        for entry in plan.entries { try FileManager.default.removeItem(at:entry.file) }
        return plan.entries.map(\.owner).sorted()
    }
    static func verify(original:GISMusicPruning.Snapshot,rebuilt:GISMusicPruning.Snapshot,removed:Set<String>) throws {
        guard !removed.isEmpty,removed.count <= maxCandidates,
              removed.allSatisfy(allowedOwner),
              removed.isSubset(of:original.classes),
              rebuilt.classes == original.classes.subtracting(removed),
              rebuilt.types.isDisjoint(with:removed) else { throw invalid }
    }
}
