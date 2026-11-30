import Foundation

/// A read-only, straight-line constant review. Never evaluates arbitrary
/// code, loads a class, invokes reflection, or executes a shell command.
enum UniversalStringReview {
    enum Value: Equatable { case string(String), type(String) }
    struct Finding {
        let line: Int
        let target: String
        let signal: UniversalPrivacy.Signal
    }
    static let maxSteps = 20_000
    static let maxFindings = 128

    struct State {
        var locals: Int?
        var total: Int?
        var parameters: Int?
        var values: [Int:Value] = [:]
        var pending: Value?
        var steps = 0

        mutating func begin(_ header: String) {
            self = .init()
            let flags = header.split(whereSeparator:\.isWhitespace)
            guard let name = flags.last,let sig = UniversalForwarding.signature(String(name)) else { return }
            parameters = sig.words + (flags.contains("static") ? 0 : 1)
        }
        mutating func clear() { values.removeAll(keepingCapacity:true); pending = nil }
        func reg(_ raw: String) -> Int? {
            let text = raw.trimmingCharacters(in:.whitespaces)
            guard let total,let locals,let parameters,let first = text.first,
                  first == "p" || first == "v",!text.dropFirst().isEmpty,
                  text.dropFirst().utf8.allSatisfy({ (48...57).contains($0) }),
                  let n = Int(text.dropFirst()),n < 65536 else { return nil }
            if first == "p" { return n < parameters ? locals+n : nil }
            return n < total ? n : nil
        }
        func args(_ raw: String,opcode: String,count: Int) -> [Int]? {
            if opcode.hasSuffix("/range") {
                let parts = raw.components(separatedBy:"..")
                if count == 1,parts.count == 1,let a = reg(parts[0]) { return [a] }
                guard parts.count == 2,let a = reg(parts[0]),let b = reg(parts[1]),b-a+1 == count else { return nil }
                return Array(a...b)
            }
            let parts = raw.components(separatedBy:",")
            let result = parts.compactMap(reg)
            return parts.count == count && result.count == count && count <= 5 && result.allSatisfy({ $0 < 16 }) ? result : nil
        }
        mutating func put(_ reg: Int,_ value: Value?) {
            values[reg] = value
            if values.count > 64 { clear() }
        }
        static func plain(_ raw: String) -> String? {
            let t = raw.trimmingCharacters(in:.whitespaces)
            guard t.first == "\"",t.last == "\"",t.utf8.count >= 2,t.utf8.count <= 514 else { return nil }
            let body = t.dropFirst().dropLast()
            guard body.utf8.allSatisfy({ (32...126).contains($0) && $0 != 34 && $0 != 92 }) else { return nil }
            return String(body)
        }
        static func owner(_ name: String) -> String? {
            guard name.utf8.count <= 256,!name.isEmpty else { return nil }
            let parts = name.split(separator:".",omittingEmptySubsequences:false)
            guard parts.allSatisfy({ part in
                !part.isEmpty && part.utf8.allSatisfy { (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 95 || $0 == 36 }
            }) else { return nil }
            return "L"+parts.joined(separator:"/")+";"
        }

        mutating func other(_ line: String) {
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(".line ") || line == ".prologue" || line == ".epilogue" { return }
            guard steps < UniversalStringReview.maxSteps else { clear(); return }
            steps += 1
            let words = line.split(whereSeparator:\.isWhitespace)
            guard let op = words.first else { clear(); return }
            if op == ".locals" || op == ".registers" {
                clear()
                guard total == nil,words.count == 2,let p = parameters,let n = Int(words[1]),n >= 0,n <= 65535 else {
                    total = nil; locals = nil; parameters = nil; return
                }
                let count = op == ".locals" ? n+p : n
                guard count >= p,count <= 65535 else { parameters = nil; return }
                total = count; locals = count-p; return
            }
            let result = pending; pending = nil
            let operands = String(line.dropFirst(op.count)).trimmingCharacters(in:.whitespaces)
            if op == "move-result-object" {
                guard let dest = reg(operands) else { clear(); return }
                put(dest,result); return
            }
            if op == "const-string" || op == "const-string/jumbo" {
                guard let comma = operands.firstIndex(of:","),let dest = reg(String(operands[..<comma])) else { clear(); return }
                put(dest,Self.plain(String(operands[operands.index(after:comma)...])).map(Value.string)); return
            }
            let parts = operands.components(separatedBy:",")
            if ["move-object","move-object/from16","move-object/16"].contains(String(op)) {
                guard parts.count == 2,let dest = reg(parts[0]),let source = reg(parts[1]) else { clear(); return }
                let value = values[source]; put(dest,value); return
            }
            if op == "const-class" {
                guard parts.count == 2,let dest = reg(parts[0]) else { clear(); return }
                let name = parts[1].trimmingCharacters(in:.whitespaces)
                let owner = name.hasPrefix("L") && name.hasSuffix(";") ?
                    Self.owner(String(name.dropFirst().dropLast()).replacingOccurrences(of:"/",with:".")) : nil
                put(dest,owner.map(Value.type)); return
            }
            if ["const/4","const/16","const","const/high16","move-result"].contains(String(op)),
               let dest = reg(parts[0]) { put(dest,nil); return }
            // Labels, branches, wide writes and unknown instructions are
            // barriers. No aliases survive a potential control-flow join.
            if op != "nop" { clear() }
        }

        mutating func invoke(_ call: UniversalForwarding.Call,line: Int) -> [Finding] {
            pending = nil
            guard steps < UniversalStringReview.maxSteps else { clear(); return [] }
            steps += 1
            func known(_ count: Int,_ opcode: String) -> [Int]? {
                call.baseOpcode == opcode ? args(call.registers,opcode:call.opcode,count:count) : nil
            }
            func string(_ r: Int) -> String? {
                if case .string(let value)? = values[r] { return value }; return nil
            }
            if call.target == "Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;",
               let regs = known(2,"invoke-virtual"),let a = string(regs[0]),let b = string(regs[1]),a.utf8.count+b.utf8.count <= 512 {
                pending = .string(a+b); return []
            }
            if call.target == "Ljava/lang/Class;->forName(Ljava/lang/String;)Ljava/lang/Class;",
               let regs = known(1,"invoke-static"),let name = string(regs[0]),let owner = Self.owner(name) {
                // Class loading may execute initialization; clear prior state.
                clear(); pending = .type(owner); return []
            }
            if ["Ljava/lang/Class;->getMethod(Ljava/lang/String;[Ljava/lang/Class;)Ljava/lang/reflect/Method;",
                "Ljava/lang/Class;->getDeclaredMethod(Ljava/lang/String;[Ljava/lang/Class;)Ljava/lang/reflect/Method;"].contains(call.target),
               let regs = known(3,"invoke-virtual"),case .type(let owner)? = values[regs[0]],let method = string(regs[1]),
               let observed = UniversalVPNReview.call(owner,method) {
                clear()
                return [.init(line:line,target:owner+"->"+method,signal:.init(category:observed.category,kind:.reflectionLookup,
                    explanation:"Известный класс и имя метода при рефлексивном поиске. Параметры, фактическое разрешение и выполнение не установлены."))]
            }
            if ["Ljava/lang/System;->getProperty(Ljava/lang/String;)Ljava/lang/String;",
                "Landroid/os/SystemProperties;->get(Ljava/lang/String;)Ljava/lang/String;"].contains(call.target),
               let regs = known(1,"invoke-static"),let key = string(regs[0]),let signal = UniversalVPNReview.literal(key) {
                clear()
                return [.init(line:line,target:call.target,signal:.init(category:signal.category,kind:.resolvedString,
                    explanation:"Статически восстановлен известный ключ сетевой конфигурации в аргументе API. Значение свойства и исполнение не установлены."))]
            }
            clear(); return []
        }
    }

    static func scan(_ source: String) -> [Finding] {
        guard source.contains("invoke-"),source.contains("->concat(") || source.contains("->getProperty(") ||
              source.contains("Landroid/os/SystemProperties;->get(") || source.contains("Ljava/lang/Class;->get") else { return [] }
        var state = State(),inside = false, findings: [Finding] = []
        for (i,raw) in source.split(separator:"\n",omittingEmptySubsequences:false).enumerated() {
            let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if line.hasPrefix(".method ") || line.hasPrefix(".method\t") { inside = true; state.begin(line); continue }
            if line == ".end method" { inside = false; state.clear(); continue }
            guard inside else { continue }
            if let call = UniversalForwarding.parseCall(line) {
                findings.append(contentsOf:state.invoke(call,line:i+1))
                if findings.count >= maxFindings { break }
            } else { state.other(line) }
        }
        return findings
    }
}
