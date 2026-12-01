import Foundation

/// A bounded batch review, never a deletion authorization. Weakly connected
/// components of unprotected SDK definitions include acyclic chains and
/// singletons as well as SCCs. Keeping all inbound candidate dependencies
/// together prevents a partial batch from breaking a retained class.
public struct UniversalSDKCleanupAudit: Codable, Sendable {
    public struct Batch: Codable, Sendable {
        public let members: [String]
        public let families: [String]
        public let smaliBytes: UInt64
        public let internalEdges: Int
        public let outgoingToRetained: Int
    }
    public var consideredClasses = 0
    public var groups = 0
    public var eligibleGroups = 0
    public var eligibleClasses = 0
    public var eligibleSmaliBytes: UInt64 = 0
    public var blockedIncoming = 0
    public var blockedUnknown = 0
    public var blockedSize = 0
    public var blockedCoverage = 0
    public var reasons: [String] = []
    public var batches: [Batch] = []
    public var limited = false
    public var lines: [String] {
        var result = [
            "План очистки SDK (только просмотр): \(consideredClasses) классов, \(groups) связанных групп.",
            "Групп для проверки \(eligibleGroups), классов \(eligibleClasses), Smali \(eligibleSmaliBytes) байт; физически удалено 0.",
            "Заблокировано групп: входящие ссылки \(blockedIncoming), неизвестные цели \(blockedUnknown), размер \(blockedSize), покрытие \(blockedCoverage)."
        ]
        result += reasons
        if limited { result.append("План неполный: превышен лимит или отсутствуют данные.") }
        if eligibleGroups > batches.count { result.append("Показано \(batches.count)/\(eligibleGroups) групп; скрытые группы не являются частью списка.") }
        for batch in batches.prefix(16) {
            result.append("  \(batch.members.count) классов · \(batch.smaliBytes) байт · \(batch.families.joined(separator:", ")) · исходящих к сохранённым \(batch.outgoingToRetained).")
            result.append("    "+batch.members.prefix(4).joined(separator:", "))
        }
        result.append("Не является разрешением на удаление. JNI, resource ID, рефлексия и исполняемые зависимости требуют отдельной проверки. Размер Smali не равен экономии APK.")
        return result
    }
}

enum UniversalSDKCleanup {
    static let maxVertices = 100_000
    static let maxEdges = 1_000_000
    static let maxBatchClasses = 128
    static let maxBatchBytes: UInt64 = 4*1024*1024
    static let maxExamples = 32

    struct Union {
        var parent: [Int]
        var size: [Int]
        init(_ count:Int) {
            parent = Array(0..<count); size = Array(repeating:1,count:count)
        }
        mutating func find(_ n:Int) -> Int {
            var i = n
            while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }
            return i
        }
        mutating func merge(_ a:Int,_ b:Int) {
            var x = find(a),y = find(b)
            if x == y { return }
            if size[x] < size[y] { swap(&x,&y) }
            parent[y] = x; size[x] += size[y]
        }
    }

    static func analyze(graph:[String:Set<String>],families:[String:String],sizes:[String:UInt64],
                        protected:Set<String>,external:Set<String>,graphComplete:Bool,
                        binaryComplete:Bool,externalDynamic:Int) -> UniversalSDKCleanupAudit {
        var report = UniversalSDKCleanupAudit()
        guard graphComplete,graph.count <= maxVertices,
              graph.keys.allSatisfy({ families[$0] != nil && sizes[$0] != nil }) else {
            report.limited = true
            report.reasons.append("Не подтверждён полный инвентарь классов и размеров.")
            return report
        }
        let retained = protected.union(external)
        let candidates = graph.keys.filter { !retained.contains($0) }.sorted()
        report.consideredClasses = candidates.count
        let index = Dictionary(uniqueKeysWithValues:candidates.enumerated().map { ($0.element,$0.offset) })
        var union = Union(candidates.count)
        var incoming = Set<Int>(), unresolved = Set<Int>(), edgeCount = 0
        for (owner,refs) in graph {
            guard refs.count <= maxEdges-edgeCount else {
                report.limited = true
                report.reasons.append("Превышен бюджет рёбер.")
                return report
            }
            edgeCount += refs.count
            let a = index[owner]
            for ref in refs {
                if let b = index[ref] {
                    if let a { union.merge(a,b) } else { incoming.insert(b) }
                } else if let a, graph[ref] == nil { unresolved.insert(a) }
            }
        }
        var groups: [Int:[Int]] = [:]
        for i in candidates.indices { groups[union.find(i),default:[]].append(i) }
        report.groups = groups.count
        let complete = binaryComplete && externalDynamic == 0
        if !binaryComplete { report.reasons.append("Строковое покрытие бинарных файлов неполное.") }
        if externalDynamic > 0 { report.reasons.append("Внешних классов с динамическими API: \(externalDynamic).") }
        // Keep only small *complete* batches, in deterministic order.
        for members in groups.values.sorted(by:{ ($0.first ?? 0) < ($1.first ?? 0) }) {
            if members.contains(where:incoming.contains) { report.blockedIncoming += 1; continue }
            if members.contains(where:unresolved.contains) { report.blockedUnknown += 1; continue }
            if !complete { report.blockedCoverage += 1; continue }
            guard members.count <= maxBatchClasses else { report.blockedSize += 1; continue }
            let names = members.map { candidates[$0] }
            var bytes: UInt64 = 0, tooLarge = false
            for name in names {
                guard let size = sizes[name],size <= maxBatchBytes-bytes else { tooLarge = true; break }
                bytes += size
            }
            if tooLarge { report.blockedSize += 1; continue }
            let set = Set(names)
            var inside = 0,outgoing = 0
            for name in names {
                for ref in graph[name] ?? [] {
                    if set.contains(ref) { inside += 1 } else { outgoing += 1 }
                }
            }
            report.eligibleGroups += 1; report.eligibleClasses += names.count
            report.eligibleSmaliBytes += bytes
            let batch = UniversalSDKCleanupAudit.Batch(members:names,
                families:Set(names.compactMap{families[$0]}).sorted(),smaliBytes:bytes,
                internalEdges:inside,outgoingToRetained:outgoing)
            if report.batches.count < maxExamples { report.batches.append(batch) }
            else if let last = report.batches.last,preferred(batch,last) {
                report.batches[report.batches.count-1] = batch
            } else { continue }
            report.batches.sort(by:preferred)
        }
        return report
    }

    private static func preferred(_ a:UniversalSDKCleanupAudit.Batch,_ b:UniversalSDKCleanupAudit.Batch) -> Bool {
        if a.smaliBytes != b.smaliBytes { return a.smaliBytes > b.smaliBytes }
        return (a.members.first ?? "") < (b.members.first ?? "")
    }
}
