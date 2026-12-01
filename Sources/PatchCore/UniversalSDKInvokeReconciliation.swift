import Foundation

/// A read-only reconciliation of catalogued optional SDK call counts.
/// Never treats a matching symbolic edge as proof of runtime behaviour.
public struct UniversalSDKInvokeDelta: Codable, Sendable {
    public struct Key: Hashable, Codable, Sendable {
        public let caller: String
        public let target: String
        public let opcode: String
    }
    public struct Change: Codable, Sendable {
        public let key: Key
        public let count: Int
    }
    public var changes: [Change] = []
    public var complete = true
}

public struct UniversalSDKInvokeComparison: Codable, Sendable {
    public struct Difference: Codable, Sendable {
        public let key: UniversalSDKInvokeDelta.Key
        public let expected: Int
        public let actual: Int
    }
    public var confirmed = false
    public var plannedEdges = 0
    public var actualEdges = 0
    public var differences = 0
    public var examples: [Difference] = []
    public var limitation: String? = nil
    public var lines: [String] {
        ["Сверка вызовов SDK: " + (confirmed ? "совпадает с планом" : limitation == nil ? "выявлены расхождения" : "не подтверждена") +
         "; запланировано изменённых рёбер \(plannedEdges), фактически \(actualEdges), расхождений \(differences)."] +
        (limitation.map { [$0] } ?? []) +
        examples.prefix(16).map { "  \($0.key.caller) → \($0.key.target) · \($0.key.opcode): ожидаемая дельта \($0.expected), фактическая \($0.actual)" } +
        ["Сверка диагностическая: не проверяет аргументы, реальный dispatch, исполнение или семантику остальных инструкций."]
    }
}

enum UniversalSDKInvokeReconciliation {
    typealias Key = UniversalSDKInvokeDelta.Key
    static let maxEdges = 100_000
    static let maxKeyBytes = 32*1024*1024
    static let maxChanges = 20_000
    static let maxExamples = 64
    static let maxSourceBytes = 64*1024*1024
    static let opcodes: Set<String> = ["invoke-virtual","invoke-super","invoke-direct","invoke-static","invoke-interface"]

    static func key(caller:String,target:String,opcode:String) -> Key? {
        let base = opcode.hasSuffix("/range") ? String(opcode.dropLast(6)) : opcode
        guard opcodes.contains(base),UniversalModificationRules.rule(target) != nil else { return nil }
        return .init(caller:caller,target:target,opcode:base)
    }
    static func less(_ a:Key,_ b:Key) -> Bool {
        if a.caller != b.caller { return a.caller < b.caller }
        if a.target != b.target { return a.target < b.target }
        return a.opcode < b.opcode
    }

    struct Inventory {
        private(set) var counts: [Key:Int]? = [:]
        private var bytes = 0
        mutating func add(_ key:Key) {
            guard counts != nil else { return }
            let count = counts?[key] ?? 0
            if count == 0 {
                let size = key.caller.utf8.count+key.target.utf8.count+key.opcode.utf8.count
                guard (counts?.count ?? 0) < maxEdges,size <= maxKeyBytes-bytes else {
                    counts = nil; return
                }
                bytes += size
            }
            counts?[key] = count+1
        }
    }

    static func smali(_ source:String) -> [Key:Int]? {
        guard source.utf8.count <= maxSourceBytes else { return nil }
        var owner:String?,caller:String?,index = Inventory()
        for raw in source.split(whereSeparator:\.isNewline) {
            let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if line.hasPrefix(".class ") || line.hasPrefix(".class\t") {
                guard owner == nil,let last = line.split(whereSeparator:\.isWhitespace).last else { return nil }
                owner = String(last)
            } else if line.hasPrefix(".method ") || line.hasPrefix(".method\t") {
                guard caller == nil,let owner,let last = line.split(whereSeparator:\.isWhitespace).last else { return nil }
                caller = owner+"->"+last
            } else if line == ".end method" {
                guard caller != nil else { return nil }; caller = nil
            } else if let caller,let call = UniversalForwarding.parseCall(line),
                      let k = key(caller:caller,target:call.target,opcode:call.opcode) {
                index.add(k)
            }
        }
        guard owner != nil,caller == nil else { return nil }
        return index.counts
    }

    struct Planner {
        private var changes:[Key:Int] = [:]
        private var bytes = 0
        private var complete = true
        mutating func add(before:String,after:String?) {
            guard complete else { return }
            let size = before.utf8.count+(after?.utf8.count ?? 0)
            let updated: [Key:Int]?
            if let after { updated = smali(after) } else { updated = [:] }
            guard size <= maxSourceBytes-bytes,let a = smali(before),let b = updated else {
                complete = false; changes.removeAll(); return
            }
            bytes += size
            for key in Set(a.keys).union(b.keys) {
                let count = (b[key] ?? 0)-(a[key] ?? 0)
                guard count != 0 else { continue }
                let total = (changes[key] ?? 0)+count
                if total == 0 { changes.removeValue(forKey:key) }
                else { changes[key] = total }
                guard changes.count <= maxChanges else {
                    complete = false; changes.removeAll(); return
                }
            }
        }
        func finish() -> UniversalSDKInvokeDelta {
            .init(changes:changes.keys.sorted(by:less).map { .init(key:$0,count:changes[$0] ?? 0) },complete:complete)
        }
    }

    static func compare(original:[Key:Int]?,rebuilt:[Key:Int]?,plan:UniversalSDKInvokeDelta?,
                        originalComplete:Bool,rebuiltComplete:Bool) -> UniversalSDKInvokeComparison {
        var result = UniversalSDKInvokeComparison()
        result.plannedEdges = plan?.changes.count ?? 0
        guard originalComplete,rebuiltComplete,let original,let rebuilt,let plan,plan.complete else {
            result.limitation = "Неполное покрытие DEX, план или превышен лимит точного индекса."; return result
        }
        var expected:[Key:Int] = [:]
        guard plan.changes.count <= maxChanges else { result.limitation = "Превышен лимит плана."; return result }
        for item in plan.changes {
            guard item.count != 0,expected.updateValue(item.count,forKey:item.key) == nil else {
                result.limitation = "Некорректный план дельт."; return result
            }
        }
        let keys = Set(original.keys).union(rebuilt.keys).union(expected.keys)
        for key in keys.sorted(by:less) {
            let actual = (rebuilt[key] ?? 0)-(original[key] ?? 0), desired = expected[key] ?? 0
            if actual != 0 { result.actualEdges += 1 }
            if actual != desired {
                result.differences += 1
                if result.examples.count < maxExamples {
                    result.examples.append(.init(key:key,expected:desired,actual:actual))
                }
            }
        }
        result.confirmed = result.differences == 0
        return result
    }
}
