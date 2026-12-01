import Foundation

public struct UniversalDEXBodyPlan: Codable, Sendable {
    public var changed: [String] = []
    public var complete = true
}

public struct UniversalDEXBodyAudit: Codable, Sendable {
    public var unchangedMethods = 0
    public var compared = 0
    public var equal = 0
    public var different = 0
    public var unavailable = 0
    public var excluded = 0
    public var limited = false
    public var examples: [String] = []
    public var lines: [String] {
        ["Неизменённые тела DEX: совпало \(equal)/\(compared), отличаются \(different), нет сопоставления \(unavailable); исключено по плану \(excluded).",
         "Покрытие: \(compared)/\(unchangedMethods) методов с кодом; " + (limited ? "лимит или неполный план" : "лимит хранения не достигнут") + ".",
         "Диагностика коротких поддерживаемых тел. Различия могут возникать при ассемблировании; аргументы в изменённых методах и исполнение на Android не проверены. Публикацию этот отчёт не блокирует."] +
        examples.prefix(24).map { "  Отличается: " + $0 }
    }
}

enum UniversalDEXBodyReview {
    static let maxSourceBytes = 64*1024*1024
    static let maxChanged = 100_000
    static let maxBodies = 80_000
    static let maxBytes = 32*1024*1024
    static let maxExamples = 64

    /// Capture method text only for the already edited classes. This
    /// conservatively excludes even comment-only changes in a method.
    static func methods(_ source:String) -> [String:String]? {
        guard source.utf8.count <= maxSourceBytes else { return nil }
        var owner:String?, current:String?, start:String.Index?
        var result:[String:String] = [:]
        var cursor = source.startIndex
        while cursor < source.endIndex {
            let end = source[cursor...].firstIndex(of:"\n") ?? source.endIndex
            let raw = source[cursor..<end]
            let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            let tokens = line.split(whereSeparator:\.isWhitespace)
            if tokens.first == ".class" {
                guard owner == nil,current == nil,let last = tokens.last,
                      last.hasPrefix("L"),last.hasSuffix(";") else { return nil }
                owner = String(last)
            } else if tokens.first == ".method" {
                guard let owner,current == nil,let last = tokens.last,
                      last.contains("("),last.contains(")") else { return nil }
                current = owner+"->"+last; start = cursor
            } else if line == ".end method" {
                guard let key = current,let begin = start,result[key] == nil,
                      result.count < maxChanged else { return nil }
                result[key] = String(source[begin..<end])
                current = nil; start = nil
            }
            cursor = end == source.endIndex ? end : source.index(after:end)
        }
        guard owner != nil,current == nil else { return nil }
        return result
    }

    struct Planner {
        private var changed = Set<String>()
        private var bytes = 0
        private var complete = true
        mutating func add(before:String,after:String) {
            guard complete else { return }
            let cost = before.utf8.count+after.utf8.count
            guard cost <= maxSourceBytes-bytes,
                  let a = methods(before),let b = methods(after) else {
                complete = false; changed.removeAll(); return
            }
            bytes += cost
            for key in Set(a.keys).intersection(b.keys) where a[key] != b[key] {
                changed.insert(key)
                if changed.count > maxChanged { complete = false; changed.removeAll(); return }
            }
        }
        func finish() -> UniversalDEXBodyPlan {
            .init(changed:changed.sorted(),complete:complete)
        }
    }

    struct Inventory {
        private(set) var bodies:[String:Data] = [:]
        private(set) var limited = false
        private var bytes = 0
        mutating func add(_ key:String,_ body:MAXShortBody.Body) {
            guard !limited else { return }
            let encoded = MAXShortBody.encode(body)
            let cost = key.utf8.count+encoded.count
            guard bodies[key] == nil,bodies.count < maxBodies,cost <= maxBytes-bytes else {
                limited = true; return
            }
            bytes += cost
            bodies[key] = encoded
        }
    }

    static func compare(original:Inventory,rebuilt:Inventory,commonCode:Set<String>,
                        plan:UniversalDEXBodyPlan?) -> UniversalDEXBodyAudit {
        var result = UniversalDEXBodyAudit()
        guard let plan,plan.complete,plan.changed.count <= maxChanged,
              Set(plan.changed).count == plan.changed.count else {
            result.limited = true; result.unavailable = commonCode.count
            result.unchangedMethods = commonCode.count
            return result
        }
        let excluded = commonCode.intersection(plan.changed)
        let candidates = commonCode.subtracting(excluded)
        result.excluded = excluded.count
        result.unchangedMethods = candidates.count
        result.limited = original.limited || rebuilt.limited
        for key in candidates.sorted() {
            guard let a = original.bodies[key],let b = rebuilt.bodies[key] else {
                result.unavailable += 1; continue
            }
            result.compared += 1
            if a == b { result.equal += 1 }
            else {
                result.different += 1
                if result.examples.count < maxExamples { result.examples.append(key) }
            }
        }
        return result
    }
}
