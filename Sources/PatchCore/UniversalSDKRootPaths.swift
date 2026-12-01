import Foundation

/// Explanations for retaining SDK classes in the existing lexical graph.
/// Paths are possible static references, never claims of runtime execution.
public struct UniversalSDKRootPathAudit: Codable, Sendable {
    public struct Example: Codable, Sendable {
        public let target: String
        public let root: String
        public let reasons: [String]
        public let hops: Int
        public let path: [String]
        public let truncated: Bool
    }
    public let roots: Int
    public let direct: Int
    public let indirect: Int
    public let maxHops: Int
    public let limited: Bool
    public let examples: [Example]
    public var lines: [String] {
        var result = ["Цепочки сохранения SDK: корней \(roots), напрямую защищено \(direct), по зависимостям \(indirect), максимальная длина \(maxHops)."]
        if limited { result.append("Цепочки не подтверждены: неполный граф, несогласованная достижимость или превышение лимита.") }
        for item in examples.prefix(24) {
            result.append("  \(item.reasons.joined(separator:", ")) · \(item.hops) переходов · " +
                          item.path.joined(separator:" → ") + (item.truncated ? " → … → "+item.target : ""))
        }
        result.append("Цепочки отражают найденные статические ссылки и объясняют сохранение классов, но не подтверждают фактическое исполнение.")
        return result
    }
}

enum UniversalSDKRootPaths {
    static let maxVertices = 100_000
    static let maxEdges = 1_000_000
    static let maxExamples = 64
    static let maxPath = 24

    static func analyze(graph:[String:Set<String>],roots:[String:Set<String>],expected:Set<String>,
                        graphComplete:Bool,vertexBudget:Int = maxVertices,edgeBudget:Int = maxEdges) -> UniversalSDKRootPathAudit {
        func limited() -> UniversalSDKRootPathAudit {
            .init(roots:0,direct:0,indirect:0,maxHops:0,limited:true,examples:[])
        }
        guard graphComplete,graph.count <= min(vertexBudget,maxVertices),edgeBudget >= 0 else { return limited() }
        var rootReasons:[String:[String]] = [:]
        for reason in roots.keys.sorted() {
            for owner in roots[reason] ?? [] where graph[owner] != nil {
                rootReasons[owner,default:[]].append(reason)
            }
        }
        let direct = rootReasons.keys.sorted()
        var queue = direct, cursor = 0, edges = 0
        var distance = Dictionary(uniqueKeysWithValues:direct.map { ($0,0) })
        var predecessor:[String:String] = [:]
        var origin = Dictionary(uniqueKeysWithValues:direct.map { ($0,$0) })
        while cursor < queue.count {
            let node = queue[cursor]; cursor += 1
            let refs = graph[node] ?? []
            guard refs.count <= min(edgeBudget,maxEdges)-edges else { return limited() }
            edges += refs.count
            for target in refs.sorted() where graph[target] != nil && distance[target] == nil {
                distance[target] = (distance[node] ?? 0)+1
                predecessor[target] = node
                origin[target] = origin[node]
                queue.append(target)
            }
        }
        // Independent consistency check against the primary reachability pass.
        guard Set(distance.keys) == expected else { return limited() }
        let maxHops = distance.values.max() ?? 0
        // Prefer indirect paths, longest first, with stable ties. Keep the
        // root and a bounded prefix rather than walking every long chain.
        let targets = queue.sorted {
            let a = distance[$0] ?? 0,b = distance[$1] ?? 0
            return a == b ? $0 < $1 : a > b
        }
        var examples:[UniversalSDKRootPathAudit.Example] = []
        for target in targets.prefix(maxExamples) {
            guard let hops = distance[target],let root = origin[target],let reasons = rootReasons[root] else { return limited() }
            // Reconstruct only a bounded suffix. Keep the root separately
            // when the full path would exceed the display budget.
            var tail = [target], current = target
            while tail.count < maxPath,let previous = predecessor[current] {
                tail.append(previous); current = previous
            }
            let truncated = current != root
            let path = truncated ? [root] : Array(tail.reversed())
            examples.append(.init(target:target,root:root,reasons:reasons,hops:hops,path:path,truncated:truncated))
        }
        return .init(roots:direct.count,direct:direct.count,indirect:queue.count-direct.count,
                     maxHops:maxHops,limited:false,examples:examples)
    }
}
