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
    public struct Branch: Codable, Sendable {
        public let from: Int
        public let to: Int
    }
    public struct Handler: Codable, Sendable {
        public let type: String?
        public let target: Int
    }
    public struct Region: Codable, Sendable {
        public let start: Int
        public let end: Int
        public let handlers: [Handler]
    }
    public var branches: [Branch]? = nil
    public var regions: [Region]? = nil
    public var tables: [UniversalDEXPayloadPlan]? = nil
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
    public var plannedControlFlow: Int? = nil
    public var matchedControlFlow: Int? = nil
    public var plannedPayloads: Int? = nil
    public var matchedPayloads: Int? = nil
    public var lines: [String] {
        ["Локальные правки DEX: совпало \(matched)/\(planned), отличаются \(different), нет сопоставления \(unavailable); вне области \(outsideScope)/\(changedMethods).",
         limited ? "Покрытие локальных правок ограничено бюджетом или неполным планом." : "Проверяются точные локальные правки, включая поддерживаемые переходы и try/catch; поддерживаемые таблицы switch/array сверяются отдельно.",
         "Сверка остальных нормализованных инструкций диагностическая; не доказывает исполнение и не блокирует публикацию."] +
        (plannedControlFlow.map { ["Методы с переходами или исключениями: совпало \(matchedControlFlow ?? 0)/\($0)."] } ?? []) +
        (plannedPayloads.map { ["Методы с таблицами данных: совпало \(matchedPayloads ?? 0)/\($0)."] } ?? []) +
        examples.prefix(24).map { "  Отличается: " + $0 }
    }
}

enum UniversalDEXLocalEditReview {
    static let maxMethods = 2048
    static let maxSites = 4096
    static let maxMethodBytes = 256*1024
    static let maxLabels = 4096
    static let maxRegions = 8
    static let maxHandlers = 32
    static let maxFlowEntries = 8192
    private static let catchPattern = try! NSRegularExpression(
        pattern: #"^\.catch(?:\s+(L[^;\s]+;))?\s+\{(:[A-Za-z0-9_$-]+)\s+\.\.\s+(:[A-Za-z0-9_$-]+)\}\s+(:[A-Za-z0-9_$-]+)$"#)
    private static let catchAllPattern = try! NSRegularExpression(
        pattern: #"^\.catchall\s+\{(:[A-Za-z0-9_$-]+)\s+\.\.\s+(:[A-Za-z0-9_$-]+)\}\s+(:[A-Za-z0-9_$-]+)$"#)

    static func label(_ value:String) -> Bool {
        value.hasPrefix(":") && value.utf8.count > 1 && value.utf8.count <= 256 &&
        value.dropFirst().utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) ||
            (97...122).contains($0) || [UInt8(95),36,45].contains($0)
        }
    }

    private struct Catch {
        let start:String
        let end:String
        let target:String
        let type:String?
    }
    private static func catchDirective(_ line:String) -> Catch? {
        let all = line.hasPrefix(".catchall ")
        let expression = all ? catchAllPattern : catchPattern
        guard let match = expression.firstMatch(in:line,range:NSRange(line.startIndex..<line.endIndex,in:line)) else { return nil }
        func group(_ index:Int) -> String? {
            Range(match.range(at:index),in:line).map { String(line[$0]) }
        }
        let offset = all ? 1 : 2
        let type = all ? nil : group(1)
        guard all || type != nil,let start = group(offset),let end = group(offset+1),
              let target = group(offset+2),label(start),label(end),label(target) else { return nil }
        return .init(start:start,end:end,target:target,type:type)
    }

    static func plan(method:String,before:String,after:String) -> UniversalDEXLocalEdit? {
        guard before.utf8.count <= maxMethodBytes,after.utf8.count <= maxMethodBytes else { return nil }
        let a = before.split(whereSeparator:\.isNewline), b = after.split(whereSeparator:\.isNewline)
        guard a.count == b.count else { return nil }
        var sites:[UniversalDEXLocalEdit.Site] = [], ordinal = 0
        var labels:[String:Int] = [:]
        var pending:[(Int,String)] = [], catches:[Catch] = []
        var ended = false
        var active:UniversalDEXPayloadReview.Pending? = nil
        var rawTables:[UniversalDEXPayloadReview.Pending] = []
        var tableRefs:[(Int,String,String)] = []
        for (old,new) in zip(a,b) {
            let line = old.trimmingCharacters(in:.whitespacesAndNewlines)
            let replacement = new.trimmingCharacters(in:.whitespacesAndNewlines)
            if ended && !line.isEmpty && !line.hasPrefix("#") { return nil }
            if var table = active {
                guard old == new else { return nil }
                if line == ".end "+table.kind {
                    guard table.kind == "array-data" || table.count > 0 else { return nil }
                    rawTables.append(table); active = nil
                    ordinal += 1
                    guard ordinal <= UniversalDEXBodyReview.maxUnits else { return nil }
                } else if !line.isEmpty && !line.hasPrefix("#") {
                    guard table.add(line) else { return nil }; active = table
                }
                continue
            }
            if line.hasPrefix(".packed-switch") || line.hasPrefix(".sparse-switch") || line.hasPrefix(".array-data") {
                guard old == new,rawTables.count < UniversalDEXPayloadReview.maxTables,
                      labels.values.contains(ordinal),
                      let table = UniversalDEXPayloadReview.Pending(ordinal:ordinal,line:line) else { return nil }
                active = table
                continue
            }
            if line == ".end method" { ended = true }
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(".method ") ||
                line == ".end method" || line.hasPrefix(".locals ") ||
                line.hasPrefix(".registers ") || line.hasPrefix(".line ") {
                guard old == new else { return nil }
                continue
            }
            if line.hasPrefix(":") {
                guard old == new,label(line),labels.count < maxLabels,
                      labels.updateValue(ordinal,forKey:line) == nil else { return nil }
                continue
            }
            if line.hasPrefix(".catch ") || line.hasPrefix(".catchall ") {
                guard old == new,catches.count < maxRegions*maxHandlers,
                      let entry = catchDirective(line) else { return nil }
                catches.append(entry)
                continue
            }
            guard !line.hasPrefix("."),
                  let instruction = line.split(whereSeparator:\.isWhitespace).first else { return nil }
            if ["packed-switch","sparse-switch","fill-array-data"].contains(String(instruction)) {
                guard old == new,tableRefs.count < UniversalDEXPayloadReview.maxTables,
                      let destination = line.split(whereSeparator:\.isWhitespace).last,
                      label(String(destination)) else { return nil }
                tableRefs.append((ordinal,String(destination),instruction == "fill-array-data" ? "array-data" : String(instruction)))
            }
            if instruction.hasPrefix("if-") || instruction.hasPrefix("goto") {
                guard old == new,pending.count < UniversalDEXBodyReview.maxUnits,
                      let destination = line.split(whereSeparator:\.isWhitespace).last,
                      label(String(destination)) else { return nil }
                pending.append((ordinal,String(destination)))
            }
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
        guard ended,active == nil,!sites.isEmpty,ordinal > 0 else { return nil }
        let payloadOrdinals = Set(rawTables.map(\.ordinal))
        guard payloadOrdinals.count == rawTables.count,tableRefs.count == rawTables.count else { return nil }
        var tables:[UniversalDEXPayloadPlan] = [], used = Set<Int>()
        for (source,name,kind) in tableRefs {
            guard let at = labels[name],let table = rawTables.first(where:{ $0.ordinal == at }),
                  table.kind == kind,used.insert(at).inserted,!payloadOrdinals.contains(source) else { return nil }
            var targets:[Int] = []
            for name in table.targets {
                guard let target = labels[name],target < ordinal,!payloadOrdinals.contains(target) else { return nil }
                targets.append(target)
            }
            tables.append(.init(ordinal:at,kind:kind,source:source,cases:table.cases,targets:targets,
                elementWidth:table.width,elementCount:kind == "array-data" ? table.count : nil,
                sourceWords:table.sourceWords))
        }
        guard UniversalDEXPayloadReview.cost(tables) != nil else { return nil }
        var branches:[UniversalDEXLocalEdit.Branch] = []
        for (from,name) in pending {
            guard let to = labels[name],to < ordinal,!payloadOrdinals.contains(to) else { return nil }
            branches.append(.init(from:from,to:to))
        }
        var regions:[UniversalDEXLocalEdit.Region] = []
        // Preserve the encoded handler order for each exact try range.
        // Overlapping or split ranges remain outside this diagnostic scope.
        for entry in catches {
            guard let start = labels[entry.start],let end = labels[entry.end],
                  let target = labels[entry.target],start < end,end <= ordinal,target < ordinal else { return nil }
            let handler = UniversalDEXLocalEdit.Handler(type:entry.type,target:target)
            if let index = regions.firstIndex(where:{ $0.start == start && $0.end == end }) {
                let previous = regions[index]
                guard previous.handlers.count < maxHandlers,
                      !previous.handlers.contains(where:{ $0.type == nil || $0.type == handler.type }) else { return nil }
                regions[index] = .init(start:start,end:end,handlers:previous.handlers+[handler])
            } else {
                guard regions.count < maxRegions else { return nil }
                regions.append(.init(start:start,end:end,handlers:[handler]))
            }
        }
        regions.sort { $0.start < $1.start }
        guard zip(regions,regions.dropFirst()).allSatisfy({ $0.0.end <= $0.1.start }) else { return nil }
        return .init(method:method,instructionCount:ordinal,sites:sites,branches:branches,regions:regions,tables:tables)
    }

    /// Construct the expected normalized record from the original body
    /// solely for comparison. The actual APK and its code are not modified.
    static func project(_ original:MAXShortBody.Body,edit:UniversalDEXLocalEdit) -> MAXShortBody.Body? {
        guard let body = UniversalDEXPayloadReview.align(original,edit:edit),
              body.ops.allSatisfy({ !$0.words.isEmpty }),
              UniversalDEXPayloadReview.matchesSource(body,tables:edit.tables ?? []),
              !edit.sites.isEmpty,edit.sites.count <= maxSites else { return nil }
        let branches = edit.branches ?? []
        let regions = edit.regions ?? []
        guard branches.count <= body.ops.count,regions.count <= maxRegions else { return nil }
        var expectedBranches:[Int:Int] = [:]
        for branch in branches {
            guard body.ops.indices.contains(branch.from),body.ops.indices.contains(branch.to),
                  expectedBranches.updateValue(branch.to,forKey:branch.from) == nil else { return nil }
        }
        for (index,op) in body.ops.enumerated() {
            guard op.branch == expectedBranches[index] else { return nil }
        }
        let expectedRegions = regions.map { region in
            MAXExceptionDEX.Region(start:region.start,end:region.end,handlers:region.handlers.map {
                .init(type:$0.type,target:$0.target)
            })
        }
        guard expectedRegions == body.exceptionRegions else { return nil }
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
        return .init(registers:body.registers,incoming:body.incoming,ops:ops,exceptionRegions:body.exceptionRegions)
    }

    static func index(_ plan:UniversalDEXBodyPlan?) -> [String:UniversalDEXLocalEdit] {
        guard let plan,plan.complete,let edits = plan.localEdits,
              edits.count <= maxMethods else { return [:] }
        let changed = Set(plan.changed)
        var result:[String:UniversalDEXLocalEdit] = [:], sites = 0, flow = 0
        for edit in edits {
            guard changed.contains(edit.method),result[edit.method] == nil,
                  edit.instructionCount > 0,edit.instructionCount <= UniversalDEXBodyReview.maxUnits,
                  !edit.sites.isEmpty,edit.sites.count <= maxSites-sites else { return [:] }
            let branches = edit.branches ?? [], regions = edit.regions ?? []
            guard branches.count <= edit.instructionCount,regions.count <= maxRegions,
                  regions.allSatisfy({ !$0.handlers.isEmpty && $0.handlers.count <= maxHandlers }) else { return [:] }
            guard let payloadCost = UniversalDEXPayloadReview.cost(edit.tables ?? []) else { return [:] }
            let cost = branches.count+regions.reduce(0) { $0+1+$1.handlers.count }+payloadCost
            guard cost <= maxFlowEntries-flow else { return [:] }
            flow += cost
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
        let controlFlow = Set(keys.filter { key in
            !(edits[key]?.branches ?? []).isEmpty || !(edits[key]?.regions ?? []).isEmpty
        })
        audit.plannedControlFlow = controlFlow.count; audit.matchedControlFlow = 0
        let payloadMethods = Set(keys.filter { !(edits[$0]?.tables ?? []).isEmpty })
        audit.plannedPayloads = payloadMethods.count; audit.matchedPayloads = 0
        audit.limited = original.limited || rebuilt.limited || plan.localLimited == true ||
            edits.count != (plan.localEdits?.count ?? 0)
        for key in keys.sorted() {
            guard let before = original.bodies[key],let after = rebuilt.bodies[key] else {
                audit.unavailable += 1; continue
            }
            if before == after {
                audit.matched += 1
                if controlFlow.contains(key) { audit.matchedControlFlow = (audit.matchedControlFlow ?? 0)+1 }
                if payloadMethods.contains(key) { audit.matchedPayloads = (audit.matchedPayloads ?? 0)+1 }
            }
            else {
                audit.different += 1
                if audit.examples.count < 64 { audit.examples.append(key) }
            }
        }
        return audit
    }
}
