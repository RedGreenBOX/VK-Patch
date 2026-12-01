import Foundation

/// A grouping of the existing lexical SDK graph, not a deletion plan.
/// All components include only known definitions, and every edge is a
/// possible reference rather than a proven runtime dependency.
public struct UniversalSDKGroupAudit: Codable, Sendable {
    public struct Group: Codable, Sendable {
        public let classes: Int
        public let members: [String]
        public let families: [String]
        public let internalEdges: Int
        public let incomingEdges: Int
        public let outgoingEdges: Int
        public let unresolvedEdges: Int
        public let rootReasons: [String]
        public let reachable: Bool
        public let reviewOnly: Bool
    }
    public let components: Int
    public let cyclicGroups: Int
    public let cyclicClasses: Int
    public let reviewGroups: Int?
    public let reviewClasses: Int?
    public let externalDynamicClasses: Int
    public let incompleteBinaryCoverage: Bool
    public let limited: Bool
    public let examples: [Group]
    public var lines: [String] {
        var result = ["Группы SDK: компонент \(components), циклических групп \(cyclicGroups), классов в циклах \(cyclicClasses)."]
        if let n = reviewGroups,let c = reviewClasses {
            result.append("Циклические группы без найденного пути от корней: \(n) (\(c) классов), только для проверки.")
        }
        if limited { result.append("Группировка не завершена: лимит или неполный граф.") }
        if incompleteBinaryCoverage { result.append("Покрытие нативных файлов/ресурсов не подтверждено.") }
        if externalDynamicClasses > 0 { result.append("Внешние классы с динамическими API: \(externalDynamicClasses); возможны скрытые связи.") }
        for g in examples.prefix(24) {
            result.append("  \(g.classes) классов · \(g.families.joined(separator: ", ")) · внутри \(g.internalEdges), входящих \(g.incomingEdges), исходящих \(g.outgoingEdges), неразрешённых \(g.unresolvedEdges) · " +
                (g.reachable ? "достижима" : g.reviewOnly ? "для проверки" : "неполное покрытие") +
                (g.rootReasons.isEmpty ? "" : " · корни: "+g.rootReasons.joined(separator:", ")))
            result.append("    "+g.members.prefix(4).joined(separator:", "))
        }
        result.append("Сильно связанные компоненты — структурные группы. Группы не удаляются, отсутствие статических ссылок не исключает динамические зависимости.")
        return result
    }
}

enum UniversalSDKGroups {
    static let maxVertices = 100_000
    static let maxEdges = 1_000_000
    static let maxExamples = 64
    static let maxMembers = 16

    /// Iterative Kosaraju with a true postorder DFS (no recursive calls).
    /// Indices are assigned in sorted order for reproducible examples.
    static func analyze(graph:[String:Set<String>],families:[String:String],roots:[String:Set<String>],
                        reachable:Set<String>,externalDynamic:Int,binaryComplete:Bool,graphComplete:Bool,
                        vertexBudget:Int = maxVertices,edgeBudget:Int = maxEdges) -> UniversalSDKGroupAudit {
        func empty() -> UniversalSDKGroupAudit {
            .init(components:0,cyclicGroups:0,cyclicClasses:0,reviewGroups:nil,reviewClasses:nil,
                  externalDynamicClasses:externalDynamic,incompleteBinaryCoverage:!binaryComplete,limited:true,examples:[])
        }
        guard graphComplete,graph.count <= min(vertexBudget,maxVertices),edgeBudget >= 0 else { return empty() }
        let owners = graph.keys.sorted()
        let ids = Dictionary(uniqueKeysWithValues:owners.enumerated().map { ($0.element,$0.offset) })
        var forward = [[Int]](repeating:[],count:owners.count), reverse = forward
        var unresolved = [Int](repeating:0,count:owners.count), edges = 0
        for (i,owner) in owners.enumerated() {
            let refs = graph[owner] ?? []
            guard refs.count <= min(edgeBudget,maxEdges)-edges else { return empty() }
            edges += refs.count
            for ref in refs {
                if let j = ids[ref] { forward[i].append(j); reverse[j].append(i) }
                else { unresolved[i] += 1 }
            }
            forward[i].sort()
        }
        var visited = [Bool](repeating:false,count:owners.count), order:[Int] = []
        order.reserveCapacity(owners.count)
        for root in owners.indices where !visited[root] {
            visited[root] = true
            var stack:[(node:Int,next:Int)] = [(root,0)]
            while !stack.isEmpty {
                let k = stack.count-1, node = stack[k].node, next = stack[k].next
                if next < forward[node].count {
                    let child = forward[node][next]
                    stack[k].next += 1
                    if !visited[child] { visited[child] = true; stack.append((child,0)) }
                } else {
                    order.append(node); stack.removeLast()
                }
            }
        }
        var component = [Int](repeating:-1,count:owners.count), members:[[Int]] = []
        for root in order.reversed() where component[root] == -1 {
            let id = members.count
            var group:[Int] = [], stack = [root]
            component[root] = id
            while let node = stack.popLast() {
                group.append(node)
                for child in reverse[node] where component[child] == -1 {
                    component[child] = id; stack.append(child)
                }
            }
            members.append(group.sorted())
        }
        var incoming = [Int](repeating:0,count:members.count), outgoing = incoming, internalEdges = incoming
        for i in owners.indices {
            let a = component[i]
            for j in forward[i] {
                let b = component[j]
                if a == b { internalEdges[a] += 1 }
                else { outgoing[a] += 1; incoming[b] += 1 }
            }
        }
        let complete = binaryComplete && externalDynamic == 0
        var cyclic = 0, cyclicClasses = 0, review = 0, reviewClasses = 0
        var examples:[UniversalSDKGroupAudit.Group] = []
        for (id,group) in members.enumerated() {
            guard group.count > 1 || internalEdges[id] > 0 else { continue }
            cyclic += 1; cyclicClasses += group.count
            let names = group.map { owners[$0] }
            let isReachable = names.contains(where:reachable.contains)
            let reasons = roots.keys.sorted().filter { key in names.contains { roots[key]?.contains($0) == true } }
            let unknown = group.reduce(0) { $0 + unresolved[$1] }
            let reviewOnly = complete && !isReachable && unknown == 0 && reasons.isEmpty
            if reviewOnly { review += 1; reviewClasses += group.count }
            let summary = UniversalSDKGroupAudit.Group(classes:group.count,members:Array(names.prefix(maxMembers)),
                families:Set(names.compactMap { families[$0] }).sorted(),internalEdges:internalEdges[id],
                incomingEdges:incoming[id],outgoingEdges:outgoing[id],unresolvedEdges:unknown,
                rootReasons:reasons,reachable:isReachable,reviewOnly:reviewOnly)
            // Keep a deterministic bounded shortlist: review groups first,
            // then larger groups, then the first owner name.
            if examples.count < maxExamples { examples.append(summary) }
            else if let last = examples.last,preferred(summary,last) { examples[examples.count-1] = summary }
            else { continue }
            examples.sort(by:preferred)
        }
        return .init(components:members.count,cyclicGroups:cyclic,cyclicClasses:cyclicClasses,
                     reviewGroups:complete ? review : nil,reviewClasses:complete ? reviewClasses : nil,
                     externalDynamicClasses:externalDynamic,incompleteBinaryCoverage:!binaryComplete,limited:false,examples:examples)
    }
    private static func preferred(_ a:UniversalSDKGroupAudit.Group,_ b:UniversalSDKGroupAudit.Group) -> Bool {
        if a.reviewOnly != b.reviewOnly { return a.reviewOnly }
        if a.classes != b.classes { return a.classes > b.classes }
        return (a.members.first ?? "") < (b.members.first ?? "")
    }
}
