import Foundation

public struct UniversalDEXBodyPlan: Codable, Sendable {
    public var changed: [String] = []
    public var complete = true
    public var localEdits: [UniversalDEXLocalEdit]? = nil
    public var localLimited: Bool? = nil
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
    public var originalStoredBytes: Int? = nil
    public var rebuiltStoredBytes: Int? = nil
    public var originalAttemptedWords: Int? = nil
    public var rebuiltAttemptedWords: Int? = nil
    public var localAudit: UniversalDEXLocalEditAudit? = nil
    public var lines: [String] {
        ["Неизменённые тела DEX: совпало \(equal)/\(compared), отличаются \(different), нет сопоставления \(unavailable); исключено по плану \(excluded).",
         "Покрытие: \(compared)/\(unchangedMethods) методов с кодом; " + (limited ? "лимит или неполный план" : "лимит хранения не достигнут") + ".",
         "Диагностика поддерживаемых тел до 2048 кодовых слов. Различия могут возникать при ассемблировании; аргументы в изменённых методах и исполнение на Android не проверены. Публикацию этот отчёт не блокирует."] +
        (originalStoredBytes.map { ["Компактные записи: исходник \($0) байт, результат \(rebuiltStoredBytes ?? 0) байт; обработано кодовых слов \(originalAttemptedWords ?? 0)/\(rebuiltAttemptedWords ?? 0)."] } ?? []) +
        examples.prefix(24).map { "  Отличается: " + $0 } + (localAudit?.lines ?? [])
    }
}

enum UniversalDEXBodyReview {
    static let maxSourceBytes = 64*1024*1024
    static let maxChanged = 100_000
    static let maxBodies = 120_000
    static let maxUnits = 2048
    static let maxAttemptedWords = 12_000_000
    static let maxRecordBytes = 2*1024*1024
    static let maxBytes = 32*1024*1024
    static let maxExamples = 64

    /// Capture method text only for the already edited classes. This
    /// conservatively excludes even comment-only changes in a method.
    static func methods(_ source:String) -> [String:Substring]? {
        guard source.utf8.count <= maxSourceBytes else { return nil }
        var owner:String?, current:String?, start:String.Index?
        var result:[String:Substring] = [:]
        var cursor = source.startIndex
        while cursor < source.endIndex {
            let end = source[cursor...].firstIndex(where:\.isNewline) ?? source.endIndex
            let raw = source[cursor..<end]
            defer { cursor = end == source.endIndex ? end : source.index(after:end) }
            guard SmaliDirectiveScan.mayBeDirective(raw) else { continue }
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
                result[key] = source[begin..<end]
                current = nil; start = nil
            }
        }
        guard owner != nil,current == nil else { return nil }
        return result
    }

    struct Planner {
        private var changed = Set<String>()
        private var bytes = 0
        private var complete = true
        private var localEdits:[UniversalDEXLocalEdit] = []
        private var localSites = 0
        private var localFlow = 0
        private var localLimited = false
        mutating func add(before:String,after:String) {
            guard complete else { return }
            let cost = before.utf8.count+after.utf8.count
            guard cost <= maxSourceBytes-bytes,
                  let a = methods(before),let b = methods(after) else {
                complete = false; changed.removeAll(); return
            }
            bytes += cost
            let changedKeys = a.keys.filter { key in
                guard let updated = b[key] else { return false }
                return a[key] != updated
            }.sorted()
            for key in changedKeys {
                changed.insert(key)
                if !localLimited,let old = a[key],let new = b[key],
                   let edit = UniversalDEXLocalEditReview.plan(method:key,before:String(old),after:String(new)) {
                    let flow = (edit.branches?.count ?? 0)+(edit.regions ?? []).reduce(0) { $0+1+$1.handlers.count }
                    let payload = UniversalDEXPayloadReview.cost(edit.tables ?? []) ?? UniversalDEXLocalEditReview.maxFlowEntries+1
                    if localEdits.count < UniversalDEXLocalEditReview.maxMethods,
                       edit.sites.count <= UniversalDEXLocalEditReview.maxSites-localSites,
                       flow+payload <= UniversalDEXLocalEditReview.maxFlowEntries-localFlow {
                        localEdits.append(edit); localSites += edit.sites.count; localFlow += flow+payload
                    } else { localLimited = true }
                }
                if changed.count > maxChanged { complete = false; changed.removeAll(); return }
            }
        }
        func finish() -> UniversalDEXBodyPlan {
            .init(changed:changed.sorted(),complete:complete,localEdits:complete ? localEdits : nil,localLimited:localLimited)
        }
    }

    /// Self-delimiting, lossless encoding of the normalized body.
    /// Unsigned varints and explicit optional tags avoid hash collisions
    /// and do not require platform-specific crypto libraries.
    static func compact(_ body:MAXShortBody.Body) -> Data? {
        var bytes = Data()
        var overflow = false
        func put(_ n:UInt64) {
            guard !overflow else { return }
            var value = n
            repeat {
                if bytes.count >= maxRecordBytes { overflow = true; return }
                let low = UInt8(value & 127)
                value >>= 7
                bytes.append(low | (value == 0 ? 0 : 128))
            } while value != 0
        }
        func integer(_ n:Int) {
            let value = Int64(n)
            put(UInt64(bitPattern:(value << 1) ^ (value >> 63)))
        }
        func string(_ value:String?) {
            guard let value else { put(0); return }
            let count = value.utf8.count
            put(UInt64(count)+1)
            guard !overflow,count <= maxRecordBytes-bytes.count else { overflow = true; return }
            bytes.append(contentsOf:value.utf8)
        }
        integer(body.registers); integer(body.incoming); put(UInt64(body.ops.count))
        for op in body.ops {
            put(UInt64(op.words.count))
            for word in op.words { put(UInt64(word)) }
            string(op.reference)
            if let branch = op.branch { put(1); integer(branch) } else { put(0) }
            put(UInt64(op.payload.count))
            for item in op.payload { integer(item) }
            if overflow { return nil }
        }
        put(UInt64(body.exceptionRegions.count))
        for region in body.exceptionRegions {
            integer(region.start); integer(region.end); put(UInt64(region.handlers.count))
            for handler in region.handlers {
                string(handler.type); integer(handler.target)
            }
            if overflow { return nil }
        }
        return overflow ? nil : bytes
    }

    /// A valid plan excludes changed bodies from the general comparison.
    /// Keep any body needed by the supported local-edit comparison.
    /// An absent or malformed plan retains the previous capture behavior.
    static func excludedFromCapture(_ plan:UniversalDEXBodyPlan?,localKeys:Set<String>) -> Set<String> {
        guard let plan,plan.complete,plan.changed.count <= maxChanged else { return [] }
        let changed = Set(plan.changed)
        guard changed.count == plan.changed.count,localKeys.isSubset(of:changed) else { return [] }
        return changed.subtracting(localKeys)
    }

    struct Inventory {
        private(set) var bodies:[String:Data] = [:]
        private(set) var limited = false
        private(set) var bytes = 0
        private(set) var attemptedWords = 0
        mutating func reserve(_ units:Int) -> Bool {
            guard !limited,units > 0,units <= maxUnits,
                  units <= maxAttemptedWords-attemptedWords else { limited = true; return false }
            attemptedWords += units
            return true
        }
        mutating func add(_ key:String,_ body:MAXShortBody.Body) {
            guard !limited else { return }
            guard let encoded = compact(body) else { limited = true; return }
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
        let changed = Set(plan.changed)
        result.excluded = commonCode.reduce(0) { $0 + (changed.contains($1) ? 1 : 0) }
        result.unchangedMethods = commonCode.count-result.excluded
        result.limited = original.limited || rebuilt.limited
        result.originalStoredBytes = original.bytes; result.rebuiltStoredBytes = rebuilt.bytes
        result.originalAttemptedWords = original.attemptedWords; result.rebuiltAttemptedWords = rebuilt.attemptedWords
        for key in commonCode.sorted() where !changed.contains(key) {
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
