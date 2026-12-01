import Foundation

/// Diagnostic plan for already selected, exact optional SDK event edits.
/// No new modification rules, and no inferred permission to delete code.
public struct UniversalDEXLocalEdit: Codable, Sendable {
    public struct Site: Codable, Sendable {
        public let ordinal: Int
        public let target: String
        public let opcode: String
    }
    public let method: String
    public let instructionCount: Int
    public let sites: [Site]
}

public struct UniversalDEXLocalEditAudit: Codable, Sendable {
    public var changedMethods = 0
    public var planned = 0
    public var matched = 0
    public var different = 0
    public var unavailable = 0
    public var outsideScope = 0
    public var limited = false
    public var examples: [String] = []
    public var lines: [String] {
        ["Локальные правки DEX: совпало \(matched)/\(planned), отличаются \(different), нет сопоставления \(unavailable); вне области \(outsideScope)/\(changedMethods).",
         limited ? "Покрытие локальных правок ограничено бюджетом или неполным планом." : "Проверяются только прямолинейные тела с точными заменами вызовов SDK на nop.",
         "Сверка остальных нормализованных инструкций диагностическая; не доказывает исполнение и не блокирует публикацию."] +
        examples.prefix(24).map { "  Отличается: " + $0 }
    }
}

enum UniversalDEXLocalEditReview {
    static let maxMethods = 2048
    static let maxSites = 4096
    static let maxMethodBytes = 256*1024

    static func plan(method:String,before:String,after:String) -> UniversalDEXLocalEdit? {
        guard before.utf8.count <= maxMethodBytes,after.utf8.count <= maxMethodBytes else { return nil }
        let a = before.split(whereSeparator:\.isNewline), b = after.split(whereSeparator:\.isNewline)
        guard a.count == b.count else { return nil }
        var sites:[UniversalDEXLocalEdit.Site] = [], ordinal = 0
        for (old,new) in zip(a,b) {
            let line = old.trimmingCharacters(in:.whitespacesAndNewlines)
            let replacement = new.trimmingCharacters(in:.whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(".method ") ||
                line == ".end method" || line.hasPrefix(".locals ") ||
                line.hasPrefix(".registers ") || line.hasPrefix(".line ") {
                guard old == new else { return nil }
                continue
            }
            guard !line.hasPrefix("."),!line.hasPrefix(":"),
                  let instruction = line.split(whereSeparator:\.isWhitespace).first,
                  !instruction.hasPrefix("if-"),!instruction.hasPrefix("goto"),
                  !instruction.hasSuffix("switch"),instruction != "fill-array-data" else { return nil }
            if old != new {
                guard let call = UniversalForwarding.parseCall(line),
                      let rule = UniversalModificationRules.rule(call.target),
                      rule.forcedBoolean == nil,call.baseOpcode == rule.opcode,
                      replacement == "nop # VKPatch: "+rule.category.rawValue+" disabled",
                      sites.count < maxSites else { return nil }
                sites.append(.init(ordinal:ordinal,target:call.target,opcode:call.baseOpcode))
            }
            ordinal += 1
            guard ordinal <= UniversalDEXBodyReview.maxUnits else { return nil }
        }
        guard !sites.isEmpty,ordinal > 0 else { return nil }
        return .init(method:method,instructionCount:ordinal,sites:sites)
    }

    /// Construct the expected normalized record from the original body
    /// solely for comparison. The actual APK and its code are not modified.
    static func project(_ body:MAXShortBody.Body,edit:UniversalDEXLocalEdit) -> MAXShortBody.Body? {
        guard body.ops.count == edit.instructionCount,body.exceptionRegions.isEmpty,
              body.ops.allSatisfy({ $0.branch == nil && $0.payload.isEmpty && $0.words.first != 0x0300 }),
              !edit.sites.isEmpty,edit.sites.count <= maxSites else { return nil }
        var ops = body.ops, seen = Set<Int>()
        for site in edit.sites {
            guard ops.indices.contains(site.ordinal),seen.insert(site.ordinal).inserted,
                  let rule = UniversalModificationRules.rule(site.target),rule.forcedBoolean == nil,
                  rule.opcode == site.opcode else { return nil }
            let old = ops[site.ordinal]
            let opcode:UInt16 = site.opcode == "invoke-static" ? 0x71 : 0x6e
            guard old.reference == site.target,old.words.first == opcode,
                  old.words.count == 2+rule.registers,Int(old.words[1]) == rule.registers else { return nil }
            ops[site.ordinal] = .init(words:[0])
        }
        return .init(registers:body.registers,incoming:body.incoming,ops:ops,exceptionRegions:[])
    }

    static func index(_ plan:UniversalDEXBodyPlan?) -> [String:UniversalDEXLocalEdit] {
        guard let plan,plan.complete,let edits = plan.localEdits,
              edits.count <= maxMethods else { return [:] }
        let changed = Set(plan.changed)
        var result:[String:UniversalDEXLocalEdit] = [:], sites = 0
        for edit in edits {
            guard changed.contains(edit.method),result[edit.method] == nil,
                  edit.instructionCount > 0,edit.instructionCount <= UniversalDEXBodyReview.maxUnits,
                  !edit.sites.isEmpty,edit.sites.count <= maxSites-sites else { return [:] }
            sites += edit.sites.count; result[edit.method] = edit
        }
        return result
    }

    static func compare(original:UniversalDEXBodyReview.Inventory,rebuilt:UniversalDEXBodyReview.Inventory,
                        commonCode:Set<String>,plan:UniversalDEXBodyPlan?) -> UniversalDEXLocalEditAudit {
        var audit = UniversalDEXLocalEditAudit()
        guard let plan,plan.complete else { audit.limited = true; return audit }
        let changed = commonCode.intersection(plan.changed)
        let edits = index(plan)
        let keys = changed.intersection(edits.keys)
        audit.changedMethods = changed.count; audit.planned = keys.count
        audit.outsideScope = changed.count-keys.count
        audit.limited = original.limited || rebuilt.limited || plan.localLimited == true ||
            edits.count != (plan.localEdits?.count ?? 0)
        for key in keys.sorted() {
            guard let before = original.bodies[key],let after = rebuilt.bodies[key] else {
                audit.unavailable += 1; continue
            }
            if before == after { audit.matched += 1 }
            else {
                audit.different += 1
                if audit.examples.count < 64 { audit.examples.append(key) }
            }
        }
        return audit
    }
}
