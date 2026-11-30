import Foundation

public struct UniversalInterproceduralAudit: Codable, Sendable {
    public let wrapperCandidates: Int
    public let resolvedWrappers: Int
    public let scannedClasses: Int
    public let expectedClasses: Int
    public let truncated: Bool
    public var lines: [String] {
        ["Межпроцедурный анализ: \(resolvedWrappers)/\(wrapperCandidates) обёрток разрешено; повторно проверено \(scannedClasses)/\(expectedClasses) классов.",
         truncated ? "Лимит индекса достигнут; межпроцедурный анализ отключён." :
         "Только точные статические обёртки без ветвлений; до 8 переходов на сводку. Поля, виртуальная диспетчеризация и рефлексия не анализируются."]
    }
}

enum UniversalForwarding {
    static let maxCandidates = 50_000
    static let maxDepth = 8
    private static let invocation = try! NSRegularExpression(pattern: #"^(invoke-(?:static|virtual)(?:/range)?)\s+\{([^}]*)\},\s*(L[^\s;]+;->[^\s(]+\([^\s]*\)[^\s]+)\s*(?:#.*)?$"#)
    struct Call {
        let opcode: String
        let registers: String
        let target: String
        var baseOpcode: String { opcode.hasSuffix("/range") ? String(opcode.dropLast(6)) : opcode }
    }
    static func parseCall(_ line: String) -> Call? {
        guard line.hasPrefix("invoke-"),
              let m = invocation.firstMatch(in:line,range:NSRange(line.startIndex..<line.endIndex,in:line)),
              let op = Range(m.range(at:1),in:line), let regs = Range(m.range(at:2),in:line),
              let target = Range(m.range(at:3),in:line) else { return nil }
        return .init(opcode:String(line[op]),registers:String(line[regs]),target:String(line[target]))
    }
    struct Signature {
        let parameters: String
        let result: String
        let words: Int
    }
    static func signature(_ text: String) -> Signature? {
        guard let open = text.firstIndex(of:"("), let close = text[open...].firstIndex(of:")") else { return nil }
        let parameters = String(text[text.index(after:open)..<close])
        let result = String(text[text.index(after:close)...])
        let chars = Array(parameters)
        var i = 0, words = 0
        while i < chars.count {
            var array = false
            while i < chars.count && chars[i] == "[" { array = true; i += 1 }
            guard i < chars.count else { return nil }
            let c = chars[i]; i += 1
            if c == "L" {
                guard let end = chars[i...].firstIndex(of:";"), end > i else { return nil }
                i = end+1
            } else if !"ZBSCIJFD".contains(c) { return nil }
            words += !array && (c == "J" || c == "D") ? 2 : 1
            guard words <= 255 else { return nil }
        }
        guard !result.isEmpty else { return nil }
        return .init(parameters:parameters,result:result,words:words)
    }
    struct Candidate {
        let target: String
        let opcode: String
        let words: Int
    }
    struct Summary {
        let target: String
        let opcode: String
        let words: Int
        let depth: Int
    }
    static func candidate(owner: String, header: String, body: [String]) -> (String,Candidate)? {
        let flags = header.split(whereSeparator:\.isWhitespace).map(String.init)
        guard flags.count >= 3, flags.contains("static"), !flags.contains("native"),
              !flags.contains("abstract"), !flags.contains("synchronized"), !flags.contains("declared-synchronized"),
              let name = flags.last, !name.hasPrefix("<"), let own = signature(name),
              body.count == 3 || body.count == 4 else { return nil }
        let declaration = body[0].split(whereSeparator:\.isWhitespace)
        guard declaration.count == 2, let count = Int(declaration[1]), count >= 0, count <= 65535,
              declaration[0] == ".locals" || declaration[0] == ".registers",
              let call = parseCall(body[1]), let called = signature(call.target),
              let split = call.target.range(of:";->") else { return nil }
        let receiver = call.baseOpcode == "invoke-virtual" ? String(call.target[..<split.lowerBound])+";" : ""
        guard own.parameters == receiver + called.parameters, own.result == called.result else { return nil }
        let localCount = declaration[0] == ".locals" ? count : count-own.words
        guard localCount >= 0, localCount+own.words <= 65535 else { return nil }
        let regs = call.registers.trimmingCharacters(in:.whitespaces)
        if call.opcode.hasSuffix("/range") {
            guard own.words > 0 else { return nil }
            let parts = regs.components(separatedBy:"..").map { $0.trimmingCharacters(in:.whitespaces) }
            guard (own.words == 1 && parts == ["p0"]) || parts == ["p0","p"+String(own.words-1)] else { return nil }
        } else {
            let parts = regs.isEmpty ? [] : regs.components(separatedBy:",").map { $0.trimmingCharacters(in:.whitespaces) }
            guard parts == (0..<own.words).map({ "p"+String($0) }), own.words <= 5,
                  own.words == 0 || localCount+own.words <= 16 else { return nil }
        }
        if own.result == "V" {
            guard body.count == 3, body[2] == "return-void" else { return nil }
        } else {
            let wide = own.result == "D" || own.result == "J"
            let object = own.result.hasPrefix("L") || own.result.hasPrefix("[")
            let scalar = own.result == "I"
            guard wide || object || scalar, body.count == 4, localCount >= (wide ? 2 : 1),
                  body[2] == (wide ? "move-result-wide v0" : object ? "move-result-object v0" : "move-result v0"),
                  body[3] == (wide ? "return-wide v0" : object ? "return-object v0" : "return v0") else { return nil }
        }
        return (owner+"->"+name,.init(target:call.target,opcode:call.baseOpcode,words:own.words))
    }

    struct Index {
        private(set) var candidates: [String:Candidate] = [:]
        private var ambiguous = Set<String>()
        private(set) var truncated = false
        mutating func collect(_ source: String, owner: String) {
            guard !truncated, source.contains("invoke-"), source.contains("return-") else { return }
            var header: String?, body: [String] = [], rejected = false
            for raw in source.split(separator:"\n",omittingEmptySubsequences:false) {
                let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
                if line.hasPrefix(".method ") || line.hasPrefix(".method\t") {
                    header = line; body.removeAll(keepingCapacity:true); rejected = false
                } else if line == ".end method" {
                    if let header, !rejected, let (key,value) = candidate(owner:owner,header:header,body:body) {
                        if candidates[key] != nil { candidates.removeValue(forKey:key); ambiguous.insert(key) }
                        else if !ambiguous.contains(key) { candidates[key] = value }
                        if candidates.count+ambiguous.count > maxCandidates {
                            truncated = true; candidates.removeAll(); ambiguous.removeAll(); return
                        }
                    }
                    header = nil
                } else if header != nil && !rejected {
                    if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(".line ") || line == ".prologue" || line == ".epilogue" { continue }
                    if body.count == 4 { rejected = true }
                    else { body.append(line) }
                }
            }
        }
        func resolve() -> [String:Summary] {
            guard !truncated else { return [:] }
            var result: [String:Summary] = [:]
            for depth in 1...maxDepth {
                let previous = result
                for (key,c) in candidates where previous[key] == nil {
                    if let s = UniversalRegisterFlow.sources[c.target], s.opcode == c.opcode, s.words == c.words {
                        result[key] = .init(target:c.target,opcode:c.opcode,words:c.words,depth:1)
                    } else if let s = UniversalRegisterFlow.sinks[c.target], s.opcode == c.opcode, s.words == c.words {
                        result[key] = .init(target:c.target,opcode:c.opcode,words:c.words,depth:1)
                    } else if let t = UniversalRegisterFlow.transforms[c.target], t.opcode == c.opcode, t.words == c.words {
                        result[key] = .init(target:c.target,opcode:c.opcode,words:c.words,depth:1)
                    } else if c.opcode == "invoke-static", let next = previous[c.target], next.words == c.words, next.depth < depth {
                        result[key] = .init(target:next.target,opcode:next.opcode,words:next.words,depth:next.depth+1)
                    }
                }
                if result.count == previous.count { break }
            }
            return result
        }
    }

    static func scan(_ source: String, file: String, summaries: [String:Summary], privacy: inout UniversalPrivacy.Accumulator?) {
        guard source.contains("invoke-static") else { return }
        var method = UniversalRegisterFlow.Method(), inside = false
        for (i,raw) in source.split(separator:"\n",omittingEmptySubsequences:false).enumerated() {
            let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if line.hasPrefix(".method ") || line.hasPrefix(".method\t") { inside = true; method.begin(line); continue }
            if line == ".end method" { inside = false; continue }
            guard inside else { continue }
            guard let call = parseCall(line) else { method.other(line); continue }
            let summary = call.baseOpcode == "invoke-static" ? summaries[call.target] : nil
            let signals = method.invoke(target:summary?.target ?? call.target,
                opcode:summary.map { $0.opcode + (call.opcode.hasSuffix("/range") ? "/range" : "") } ?? call.opcode,
                registers:call.registers,line:i+1,forwardedBy:summary == nil ? nil : call.target,
                forwardedDepth:summary?.depth ?? 0)
            let forwarded = signals.filter { $0.kind == .interproceduralFlow }
            if !forwarded.isEmpty { privacy?.record(forwarded,file:file,line:i+1,target:call.target) }
        }
    }
}
