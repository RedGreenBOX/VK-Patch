import Foundation

/// Local cleanup exclusively after suppression of a catalogued SDK event.
/// No method, system call, network check, field or resource is removed.
enum UniversalTelemetryCleanup {
    private static let move = try! NSRegularExpression(pattern:#"^move(?:-object)?(?:/from16|/16)?\s+(v[0-9]+),\s*(v[0-9]+)$"#)
    private static let constant = try! NSRegularExpression(pattern:#"^const(?:/4|/16|/high16)?\s+(v[0-9]+),\s*-?(?:0x[0-9a-fA-F]+|[0-9]+)$"#)
    static func trim(_ line:String) -> String { line.trimmingCharacters(in:.whitespacesAndNewlines) }
    private static func local(_ raw:String,count:Int) -> Int? {
        let s = trim(raw)
        guard s.first == "v", !s.dropFirst().isEmpty,
              s.dropFirst().utf8.allSatisfy({ (48...57).contains($0) }),
              let n = Int(s.dropFirst()),n < count else { return nil }
        return n
    }
    private static func captures(_ text:String,_ re:NSRegularExpression) -> [String] {
        guard let m = re.firstMatch(in:text,range:NSRange(text.startIndex..<text.endIndex,in:text)) else { return [] }
        return (1..<m.numberOfRanges).compactMap { i in Range(m.range(at:i),in:text).map { String(text[$0]) } }
    }
    static func prune(original:String,rewritten:[String],suppressed:Set<Int>) -> (lines:[String],removed:Int) {
        guard !suppressed.isEmpty else { return (rewritten,0) }
        let before = original.components(separatedBy:"\n")
        guard before.count == rewritten.count else { return (rewritten,0) }
        var result = rewritten, removed = 0
        var start:Int?
        for i in before.indices {
            let text = trim(before[i])
            if text.hasPrefix(".method ") || text.hasPrefix(".method\t") { start = i; continue }
            guard text == ".end method",let first = start else { continue }
            start = nil
            guard i-first <= 8192,trim(before[first]).hasSuffix(")V") else { continue }
            let body = ((first+1)..<i).filter { j in
                let t = trim(before[j]); return !t.isEmpty && !t.hasPrefix("#")
            }
            guard body.count >= 3,let last = body.last,trim(before[last]) == "return-void" else { continue }
            // No labels, branching, handlers, debug local declarations or
            // annotations. A single terminal return makes locals dead.
            guard !body.dropLast().contains(where:{ j in
                let t = trim(before[j])
                return t.hasPrefix(":") || t.hasPrefix("if-") || t.hasPrefix("goto") ||
                    t.hasPrefix("return") || t.hasPrefix("throw") || t.contains("switch") ||
                    t.hasPrefix("fill-array-data") || (t.hasPrefix(".") && !t.hasPrefix(".locals "))
            }) else { continue }
            let decl = trim(before[body[0]]).split(whereSeparator:\.isWhitespace)
            guard decl.count == 2,decl[0] == ".locals",let count = Int(decl[1]),(1...256).contains(count),
                  body.filter({trim(before[$0]).hasPrefix(".locals ")}).count == 1 else { continue }
            let site = body[body.count-2]
            guard suppressed.contains(site+1),trim(rewritten[site]) == "nop # VKPatch: networkTelemetry disabled",
                  let call = UniversalForwarding.parseCall(trim(before[site])),
                  !call.opcode.hasSuffix("/range"),call.target.hasSuffix(")V"),
                  let rule = UniversalModificationRules.additional[call.target],rule.forcedBoolean == nil,
                  UniversalAds.validRegisters(call.registers,opcode:call.opcode,expected:rule.registers,baseOpcode:rule.opcode) else { continue }
            let args = call.registers.components(separatedBy:",")
            let locals = args.compactMap { local($0,count:count) }
            guard locals.count == args.count else { continue }
            var needed = Set(locals), edits:[Int] = []
            for j in body.dropLast(2).reversed().prefix(32) {
                guard j != body[0],before[j] == rewritten[j] else { break }
                let text = trim(before[j]), m = captures(text,move), c = captures(text,constant)
                if m.count == 2,let dst = local(m[0],count:count),let src = local(m[1],count:count),
                   needed.remove(dst) != nil {
                    needed.insert(src); edits.append(j)
                } else if c.count == 1,let dst = local(c[0],count:count),needed.remove(dst) != nil {
                    edits.append(j)
                } else { break }
            }
            guard removed+edits.count <= 10_000 else { return (rewritten,0) }
            for j in edits {
                let indent = rewritten[j].prefix(while:{ $0 == " " || $0 == "\t" })
                result[j] = String(indent)+"# VKPatch: unused telemetry argument preparation"+(rewritten[j].hasSuffix("\r") ? "\r" : "")
            }
            removed += edits.count
        }
        // Never allow cleanup to change the remaining call classification.
        if removed > 0 && UniversalNetworkTelemetrySites.collect(result.joined(separator:"\n")) !=
            UniversalNetworkTelemetrySites.collect(rewritten.joined(separator:"\n")) { return (rewritten,0) }
        return (result,removed)
    }
}
