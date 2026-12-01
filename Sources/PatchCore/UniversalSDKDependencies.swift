import Foundation

/// A lexical dependency graph over the original (or planned final) Smali.
/// Its complement is a review queue, not a deletion allowlist.
public struct UniversalSDKDependencyAudit: Codable, Sendable {
    public struct Family: Codable, Sendable {
        public let name: String
        public let classes: Int
        public let externalRoots: Int
        public let manifestRoots: Int
        public let nativeMethodRoots: Int
        public let dynamicRoots: Int
        public let reachable: Int
        public let reviewCandidates: Int?
    }
    public struct CrossFamily: Codable, Sendable {
        public let from: String
        public let to: String
        public let edges: Int
    }
    public let projected: Bool
    public let expectedClasses: Int
    public let scannedClasses: Int
    public let sdkClasses: Int
    public let lexicalEdges: Int
    public let externalRoots: Int
    public let manifestRoots: Int
    public let nativeMethodRoots: Int
    public let dynamicRoots: Int
    public let externalDynamicClasses: Int
    public let reachable: Int
    public let missingDefinitions: Int
    public let reviewCandidates: Int?
    public let families: [Family]
    public let crossFamily: [CrossFamily]
    public let externalExamples: [String]
    public let candidateExamples: [String]
    public let unscannedNativeFiles: Int?
    public let unscannedResourceFiles: Int?
    public let limited: Bool
    public var binary: UniversalSDKBinaryAudit? = nil
    public var reviewSmaliBytes: UInt64? = nil
    public var groups: UniversalSDKGroupAudit? = nil
    public var rootPaths: UniversalSDKRootPathAudit? = nil
    public var cleanup: UniversalSDKCleanupAudit? = nil
    public var nativeDependencies: UniversalSDKNativeDependencyAudit? = nil
    public var lines: [String] {
        var result = [
            "Зависимости SDK (\(projected ? "планируемый Smali" : "исходный Smali")): \(scannedClasses)/\(expectedClasses) классов, SDK \(sdkClasses), ссылок \(lexicalEdges).",
            "Корни SDK: внешние \(externalRoots), манифест \(manifestRoots), native-методы \(nativeMethodRoots), динамические API \(dynamicRoots); достижимые \(reachable).",
            "Неразрешённые имена \(missingDefinitions); классов вне SDK с динамическими API \(externalDynamicClasses)."
        ]
        if let n = reviewCandidates { result.append("Без найденного статического пути: \(n) классов, только для ручной проверки.") }
        if let bytes = reviewSmaliBytes { result.append("Объём Smali кандидатов: \(bytes) байт; это не оценка экономии APK.") }
        result.append(contentsOf:binary?.lines ?? [])
        result.append(contentsOf:nativeDependencies?.lines ?? [])
        result.append(contentsOf:groups?.lines ?? [])
        result.append(contentsOf:rootPaths?.lines ?? [])
        result.append(contentsOf:cleanup?.lines ?? [])
        if limited { result.append("Бюджет графа исчерпан или инвентарь неполный. Кандидаты не публикуются.") }
        if let n = unscannedNativeFiles,let r = unscannedResourceFiles {
            result.append("В этом графе не проверены ссылки из \(n) нативных файлов и \(r) ресурсов/assets.")
        } else { result.append("Нативные файлы и ресурсы не проверены этим графом.") }
        result.append("Динамически сформированные имена, JNI, ресурсы, обфускация и dispatch могут скрывать зависимости. Отсутствие ребра не означает, что класс можно удалить.")
        for family in families.prefix(64) {
            let count = family.reviewCandidates.map(String.init) ?? "не определено"
            result.append("  \(family.name): \(family.classes) классов; достижимо \(family.reachable); для проверки \(count).")
        }
        for relation in crossFamily.prefix(32) {
            result.append("  \(relation.from) → \(relation.to): \(relation.edges) связей.")
        }
        return result
    }
}

enum UniversalSDKDependencies {
    static let maxEdges = 1_000_000
    static let maxMatches = 5_000_000
    static let maxMatchesPerClass = 100_000
    static let maxSDKClasses = 100_000
    static let maxExamples = 128
    // Match known namespace prefixes, not every Android type. Retain string
    // and comment matches as conservative possible references. Separate
    // dotted names and descriptors; never run code to resolve a name.
    private static let expression: NSRegularExpression = {
        let prefixes = UniversalPrivacy.dependencyPrefixes.map { String($0.dropFirst()) }
        let slash = prefixes.map { NSRegularExpression.escapedPattern(for:$0) }.joined(separator:"|")
        let dot = prefixes.map { NSRegularExpression.escapedPattern(for:$0.replacingOccurrences(of:"/",with:".")) }.joined(separator:"|")
        let pattern = #"(?<![A-Za-z0-9_$/\.])(?:L?(?:"# + slash + #")[A-Za-z0-9_$/]+;?|(?:"# + dot + #")[A-Za-z0-9_$.]+)"#
        return try! NSRegularExpression(pattern:pattern)
    }()

    static func references(_ text: String,budget: inout Int) -> Set<String>? {
        var found = Set<String>(), matches = 0, exceeded = false
        var remainingBudget = budget
        let ns = text as NSString
        expression.enumerateMatches(in:text,range:NSRange(location:0,length:ns.length)) { match,_,stop in
            guard let match else { return }
            if remainingBudget <= 0 || matches >= maxMatchesPerClass || match.range.length > 1024 {
                exceeded = true; stop.pointee = true; return
            }
            remainingBudget -= 1; matches += 1
            var value = ns.substring(with:match.range)
            if value.hasPrefix("L") && value.contains("/") { value.removeFirst() }
            if value.hasSuffix(";") { value.removeLast() }
            value = value.replacingOccurrences(of:".",with:"/")
            guard !value.hasSuffix("/"),!value.contains("//") else { return }
            let owner = "L"+value+";"
            if UniversalPrivacy.dependencyFamily(owner) != nil { found.insert(owner) }
        }
        budget = remainingBudget
        return exceeded ? nil : found
    }

    private static let dynamicMarkers = [
        "Ljava/lang/Class;->forName(", "Ljava/lang/ClassLoader;->loadClass(",
        "Ljava/lang/reflect/Method;->invoke(", "Ljava/lang/reflect/Constructor;->newInstance(",
        "Ldalvik/system/DexClassLoader;", "Ldalvik/system/InMemoryDexClassLoader;",
        "Ljava/lang/System;->loadLibrary(", "Ljava/lang/System;->load(",
        "Ljava/lang/Runtime;->loadLibrary(", "Ljava/util/ServiceLoader;->load("
    ]
    private static func nativeDeclaration(_ source: String) -> Bool {
        guard source.contains("native") else { return false }
        return source.split(whereSeparator:\.isNewline).contains { raw in
            let line = raw.drop(while:\.isWhitespace)
            guard line.hasPrefix(".method ") || line.hasPrefix(".method\t") else { return false }
            return line.split(whereSeparator:\.isWhitespace).dropLast().contains("native")
        }
    }

    struct Index {
        private var graph: [String:Set<String>] = [:]
        private var sourceSizes: [String:UInt64] = [:]
        var definitions: Set<String> { Set(graph.keys) }
        private var familyByOwner: [String:String] = [:]
        private var external = Set<String>()
        private var native = Set<String>(), dynamic = Set<String>()
        private var examples: [String] = []
        private var budget = maxMatches
        private var edges = 0
        private(set) var scanned = 0
        private(set) var sdkCount = 0
        private(set) var limited = false
        private var externalDynamic = 0

        private mutating func limit() {
            limited = true
            graph.removeAll(); familyByOwner.removeAll(); external.removeAll(); sourceSizes.removeAll()
            native.removeAll(); dynamic.removeAll(); examples.removeAll()
        }
        mutating func add(owner: String,source: String) {
            scanned += 1
            let family = UniversalPrivacy.dependencyFamily(owner)
            if family != nil { sdkCount += 1 }
            guard !limited else { return }
            guard sdkCount <= maxSDKClasses,scanned <= 200_000 else { limit(); return }
            let hasDynamic = dynamicMarkers.contains { source.contains($0) }
            if family == nil && hasDynamic { externalDynamic += 1 }
            guard var refs = references(source,budget:&budget) else { limit(); return }
            refs.remove(owner)
            guard refs.count <= maxEdges-edges else { limit(); return }
            edges += refs.count
            if let family {
                guard familyByOwner[owner] == nil else { limit(); return }
                graph[owner] = refs; familyByOwner[owner] = family
                sourceSizes[owner] = UInt64(source.utf8.count)
                if nativeDeclaration(source) { native.insert(owner) }
                if hasDynamic { dynamic.insert(owner) }
            } else {
                external.formUnion(refs)
                if examples.count < maxExamples {
                    for ref in refs.sorted().prefix(maxExamples-examples.count) {
                        examples.append(owner+" → "+ref)
                    }
                }
            }
        }

        func finish(expected: Int,manifest: Data,package: String,archive: APKArchive?,projected: Bool,binary: UniversalSDKBinaryScan? = nil,nativeEvidence: UniversalSDKNativeDependencyAudit? = nil) -> UniversalSDKDependencyAudit {
            var manifestRefs = Set<String>(), manifestBudget = budget, failed = limited || scanned != expected || expected <= 0
            if !failed {
                do {
                    _ = try APKInspector.parse(manifest) { node in
                        for value in node.androidStrings.values {
                            guard let refs = references(value,budget:&manifestBudget) else { failed = true; return }
                            manifestRefs.formUnion(refs)
                        }
                        if let name = node.androidStrings["name"],name.hasPrefix(".") || !name.contains(".") {
                            let full = FeatureManifest.canonical(name,package:package)
                            let owner = "L"+full.replacingOccurrences(of:".",with:"/")+";"
                            if UniversalPrivacy.dependencyFamily(owner) != nil { manifestRefs.insert(owner) }
                        }
                    }
                } catch { failed = true }
            }
            let definitions = Set(graph.keys)
            let direct = external.intersection(definitions), declared = manifestRefs.intersection(definitions)
            let binaryRoots = (binary?.nativeRoots ?? []).union(binary?.resourceRoots ?? []).intersection(definitions)
            let exports = Set(nativeEvidence?.exportRoots ?? []).intersection(definitions)
            let registrations = Set(nativeEvidence?.registrationRoots ?? []).intersection(definitions)
            let nativeRoots = exports.union(registrations)
            if binary?.audit.complete == false { failed = true }
            if let nativeEvidence,nativeEvidence.expectedLibraries > 0 && !nativeEvidence.inventoryComplete { failed = true }
            var seen = direct.union(declared).union(native).union(dynamic).union(binaryRoots).union(nativeRoots)
            var queue = seen.sorted(), cursor = 0
            var missing = external.union(manifestRefs).subtracting(definitions)
            var cross: [String:[String:Int]] = [:]
            for (owner,refs) in graph {
                missing.formUnion(refs.subtracting(definitions))
                guard let from = familyByOwner[owner] else { continue }
                for ref in refs {
                    if let to = familyByOwner[ref],to != from { cross[from,default:[:]][to,default:0] += 1 }
                }
            }
            while cursor < queue.count {
                let owner = queue[cursor]; cursor += 1
                for target in graph[owner] ?? [] where definitions.contains(target) {
                    if seen.insert(target).inserted { queue.append(target) }
                }
            }
            let candidates = failed ? [] : definitions.subtracting(seen)
            let reviewBytes = failed ? nil : candidates.reduce(UInt64(0)) { $0 + (sourceSizes[$1] ?? 0) }
            var byFamily: [String:[String]] = [:]
            for (owner,family) in familyByOwner { byFamily[family,default:[]].append(owner) }
            let families = byFamily.keys.sorted().map { family -> UniversalSDKDependencyAudit.Family in
                let owners = byFamily[family] ?? []
                return .init(name:family,classes:owners.count,
                    externalRoots:owners.filter(direct.contains).count,
                    manifestRoots:owners.filter(declared.contains).count,
                    nativeMethodRoots:owners.filter(native.contains).count,
                    dynamicRoots:owners.filter(dynamic.contains).count,
                    reachable:owners.filter(seen.contains).count,
                    reviewCandidates:failed ? nil : owners.filter(candidates.contains).count)
            }
            var crossFamily: [UniversalSDKDependencyAudit.CrossFamily] = []
            for from in cross.keys.sorted() {
                for to in (cross[from] ?? [:]).keys.sorted() {
                    crossFamily.append(.init(from:from,to:to,edges:cross[from]?[to] ?? 0))
                }
            }
            let groupAudit = UniversalSDKGroups.analyze(graph:graph,families:familyByOwner,
                roots:["приложение":direct,"манифест":declared,"native":native,"динамические API":dynamic,
                       "файлы APK":binaryRoots,"JNI export":exports,"JNI table (кандидат)":registrations],reachable:seen,externalDynamic:externalDynamic,
                binaryComplete:binary?.audit.complete == true,graphComplete:!failed)
            let rootPaths = UniversalSDKRootPaths.analyze(graph:graph,
                roots:["приложение":direct,"манифест":declared,"native":native,"динамические API":dynamic,
                       "файлы APK":binaryRoots,"JNI export":exports,"JNI table (кандидат)":registrations],expected:seen,graphComplete:!failed)
            let cleanup = UniversalSDKCleanup.analyze(graph:graph,families:familyByOwner,sizes:sourceSizes,
                protected:seen,external:direct.union(declared).union(native).union(dynamic).union(binaryRoots).union(nativeRoots),
                graphComplete:!failed,binaryComplete:binary?.audit.complete == true,externalDynamic:externalDynamic)
            return .init(projected:projected,expectedClasses:expected,scannedClasses:scanned,
                sdkClasses:sdkCount,lexicalEdges:edges,externalRoots:direct.count,manifestRoots:declared.count,
                nativeMethodRoots:native.count,dynamicRoots:dynamic.count,externalDynamicClasses:externalDynamic,
                reachable:seen.count,missingDefinitions:missing.count,reviewCandidates:failed ? nil : candidates.count,
                families:families,crossFamily:crossFamily,externalExamples:examples.sorted(),
                candidateExamples:Array(candidates.sorted().prefix(maxExamples)),
                unscannedNativeFiles:binary.map { $0.audit.nativeExpected - $0.audit.nativeScanned } ?? archive.map { $0.entries.keys.filter { $0.hasPrefix("lib/") && $0.hasSuffix(".so") }.count },
                unscannedResourceFiles:binary.map { $0.audit.resourceExpected - $0.audit.resourceScanned } ?? archive.map { $0.entries.keys.filter { $0 == "resources.arsc" || $0.hasPrefix("res/") || $0.hasPrefix("assets/") }.count },
                limited:failed,binary:binary?.audit,reviewSmaliBytes:reviewBytes,groups:groupAudit,rootPaths:rootPaths,cleanup:cleanup,nativeDependencies:nativeEvidence)
        }
    }
}
