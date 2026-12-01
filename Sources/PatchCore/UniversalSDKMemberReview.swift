import Foundation

/// Source-only member reference inventory. Exact descriptor matches and
/// conservative name-only matches are distinct evidence, not call counts.
public struct UniversalSDKMemberAudit: Codable, Sendable {
    public struct Member: Codable, Sendable {
        public let signature: String
        public let kind: String
        public let sameClass: Int
        public let otherClass: Int
        public let nameOnly: Int
        public let protected: Bool
    }
    public var expectedClasses = 0
    public var scannedClasses = 0
    public var declaredMethods = 0
    public var declaredFields = 0
    public var privateMembers = 0
    public var protectedMembers = 0
    public var exactReferenced = 0
    public var nameReferenced = 0
    public var unresolvedSignatures = 0
    public var dynamicClasses = 0
    public var annotationClasses = 0
    public var unreferencedPrivate: Int? = nil
    public var examples: [Member] = []
    public var reasons: [String] = []
    public var limited = false
    public var lines: [String] {
        var out = ["Члены SDK: \(scannedClasses)/\(expectedClasses) классов, \(declaredMethods) методов, \(declaredFields) полей.",
                   "Приватных \(privateMembers), защищено \(protectedMembers), точных ссылок на объявления \(exactReferenced), только по имени \(nameReferenced), неизвестных сигнатур \(unresolvedSignatures).",
                   "Классов с динамическими API \(dynamicClasses), с аннотациями \(annotationClasses)."]
        if let n = unreferencedPrivate { out.append("Без обнаруженных лексических ссылок: \(n) приватных членов; только ручная проверка.") }
        out += reasons
        if limited { out.append("Инвентарь неполный, кандидаты скрыты.") }
        for item in examples.prefix(24) {
            out.append("  \(item.signature) · внутри \(item.sameClass), извне \(item.otherClass), по имени \(item.nameOnly) · \(item.protected ? "защищён" : "для проверки")")
        }
        out.append("Это исходный Smali, включая строки и комментарии; не доказательство отсутствия вызова. DEX-таблицы, виртуальные методы, ресурсы, JNI и рефлексия не разрешены на уровне членов. Удаление не выполняется.")
        return out
    }
}

enum UniversalSDKMemberReview {
    static let maxMembers = 100_000
    static let maxReferences = 200_000
    static let maxMatches = 2_000_000
    static let maxBytes = 512*1024*1024
    static let maxExamples = 128
    // ASCII canonical descriptors; unsupported names are not guessed.
    private static let type = #"(?:\[*[ZBSCIJFD]|\[*L[A-Za-z0-9_$/]+;)"#
    private static let methodPattern = #"[A-Za-z0-9_$<>]+\((?:"# + type + #")*\)(?:V|"# + type + #")"#
    private static let fieldPattern = #"[A-Za-z0-9_$]+:"# + type
    private static let method = try! NSRegularExpression(pattern:"^"+methodPattern+"$")
    private static let field = try! NSRegularExpression(pattern:"^"+fieldPattern+"$")
    private static let refs = try! NSRegularExpression(pattern:
        #"(L[A-Za-z0-9_$/]+;)->([A-Za-z0-9_$<>]+)(?:(\((?:"# + type + #")*\)(?:V|"# + type + #"))|(:"# + type + #"))?"#)
    struct Counts {
        var inside = 0
        var outside = 0
    }
    struct Declaration {
        let owner: String
        let key: String
        let nameKey: String
        let isMethod: Bool
        let isPrivate: Bool
        let guarded: Bool
    }
    static func fullMatch(_ regex:NSRegularExpression,_ text:String) -> Bool {
        guard text.utf8.count <= 1024 else { return false }
        let range = NSRange(text.startIndex..<text.endIndex,in:text)
        return regex.firstMatch(in:text,range:range)?.range == range
    }
    static func nameKey(_ key:String) -> String {
        guard let arrow = key.range(of:"->"),
              let end = key[arrow.upperBound...].firstIndex(where:{$0 == "(" || $0 == ":"}) else { return key }
        return String(key[..<end])
    }

    struct Index {
        private var declarations:[String:Declaration] = [:]
        private var references:[String:Counts] = [:]
        private var names:[String:Int] = [:]
        private var bytes = 0, matches = 0
        private var scanned = 0,dynamicClasses = 0,annotationClasses = 0
        private var limited = false

        private mutating func stop() {
            limited = true
            declarations.removeAll(); references.removeAll(); names.removeAll()
        }
        mutating func add(owner:String,source:String) {
            scanned += 1
            guard !limited else { return }
            let size = source.utf8.count
            guard size <= maxBytes-bytes else { stop(); return }
            bytes += size
            let dynamic = UniversalSDKMarkerPruning.hasDynamic(source)
            let annotated = source.contains(".annotation") || source.contains(".subannotation")
            if dynamic { dynamicClasses += 1 }
            if annotated { annotationClasses += 1 }
            if UniversalPrivacy.dependencyFamily(owner) != nil {
                for raw in source.split(whereSeparator:\.isNewline) {
                    guard SmaliDirectiveScan.mayBeDirective(raw) else { continue }
                    let text = raw.split(separator:"#",maxSplits:1,omittingEmptySubsequences:false).first ?? raw
                    let words = text.split(whereSeparator:\.isWhitespace)
                    guard let first = words.first,first == ".method" || first == ".field" else { continue }
                    let isMethod = first == ".method"
                    let declaration = isMethod ? words : Array(words.prefix(while:{$0 != "="}))
                    guard declaration.count >= 2,let token = declaration.last else { stop(); return }
                    let signature = String(token)
                    guard fullMatch(isMethod ? method : field,signature) else { stop(); return }
                    let modifiers = Set(declaration.dropFirst().dropLast().map(String.init))
                    let key = owner+"->"+signature
                    let priv = modifiers.contains("private")
                    let allowed: Set<String> = isMethod ? ["private","static","final"] : ["private","static","final","volatile","transient"]
                    let guarded = !priv || dynamic || annotated || signature.hasPrefix("<") ||
                        !modifiers.isSubset(of:allowed)
                    guard declarations.count < maxMembers,declarations[key] == nil else { stop(); return }
                    declarations[key] = .init(owner:owner,key:key,nameKey:nameKey(key),isMethod:isMethod,isPrivate:priv,guarded:guarded)
                }
            }
            guard source.contains(";->") else { return }
            let ns = source as NSString
            // Collect only known SDK owners; retain name-only matches from
            // incomplete descriptors and noncanonical tokens as protection.
            var overflow = false
            var localMatches = matches
            var localReferences: [String:Counts] = [:]
            var localNames: [String:Int] = [:]
            swap(&localReferences, &references)
            swap(&localNames, &names)
            refs.enumerateMatches(in:source,range:NSRange(location:0,length:ns.length)) { match,_,halt in
                guard let match else { return }
                if localMatches >= maxMatches || match.range.length > 2048 { overflow = true; halt.pointee = true; return }
                localMatches += 1
                let target = ns.substring(with:match.range(at:1))
                guard UniversalPrivacy.dependencyFamily(target) != nil else { return }
                let base = target+"->"+ns.substring(with:match.range(at:2))
                let suffixRange = match.range(at:3).location != NSNotFound ? match.range(at:3) : match.range(at:4)
                if suffixRange.location == NSNotFound {
                    if localNames[base] == nil && localReferences.count+localNames.count >= maxReferences {
                        overflow = true; halt.pointee = true; return
                    }
                    localNames[base,default:0] += 1
                } else {
                    let key = base+ns.substring(with:suffixRange)
                    if localReferences[key] == nil && localReferences.count+localNames.count >= maxReferences {
                        overflow = true; halt.pointee = true; return
                    }
                    if target == owner { localReferences[key,default:Counts()].inside += 1 }
                    else { localReferences[key,default:Counts()].outside += 1 }
                }
            }
            matches = localMatches
            swap(&localReferences, &references)
            swap(&localNames, &names)
            if overflow { stop() }
        }

        func finish(expected:Int,archive:APKArchive?) -> UniversalSDKMemberAudit {
            var audit = UniversalSDKMemberAudit()
            audit.expectedClasses = expected; audit.scannedClasses = scanned
            audit.dynamicClasses = dynamicClasses; audit.annotationClasses = annotationClasses
            audit.limited = limited || scanned != expected || expected <= 0
            guard !audit.limited else { return audit }
            var ambiguous = names
            for (key,value) in references where declarations[key] == nil {
                audit.unresolvedSignatures += 1
                ambiguous[nameKey(key),default:0] += value.inside+value.outside
            }
            let payloads = !UniversalSDKMarkerPruning.eligibleArchive(archive)
            if payloads { audit.reasons.append("Ресурсы, native или другие файлы не проверены на уровне членов; кандидаты скрыты.") }
            if dynamicClasses > 0 { audit.reasons.append("Обнаружены динамические API; кандидаты скрыты.") }
            var candidates = 0
            for key in declarations.keys.sorted() {
                guard let d = declarations[key] else { continue }
                if d.isMethod { audit.declaredMethods += 1 } else { audit.declaredFields += 1 }
                if d.isPrivate { audit.privateMembers += 1 }
                if d.guarded { audit.protectedMembers += 1 }
                let count = references[key] ?? Counts()
                let possible = ambiguous[d.nameKey] ?? 0
                if count.inside+count.outside > 0 { audit.exactReferenced += 1 }
                else if possible > 0 { audit.nameReferenced += 1 }
                let protected = d.guarded || count.inside+count.outside > 0 || possible > 0
                if !protected { candidates += 1 }
                if audit.examples.count < maxExamples && (count.inside+count.outside > 0 || possible > 0 || (!protected && !payloads && dynamicClasses == 0)) {
                    audit.examples.append(.init(signature:key,kind:d.isMethod ? "method":"field",
                        sameClass:count.inside,otherClass:count.outside,nameOnly:possible,protected:protected))
                }
            }
            if !payloads && dynamicClasses == 0 { audit.unreferencedPrivate = candidates }
            return audit
        }
    }
}
