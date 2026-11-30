import Foundation

public struct UniversalControlFlowAudit: Codable, Sendable {
    public var scannedClasses = 0
    public var expectedClasses = 0
    public var candidates = 0
    public var analyzed = 0
    public var unsupported = 0
    public var limited = 0
    public var visits = 0
    public var findings = 0
    public var lines: [String] {
        ["CFG: классов \(scannedClasses)/\(expectedClasses); методов \(analyzed)/\(candidates), неподдерживаемых \(unsupported), ограниченных бюджетом \(limited).",
         "CFG: \(visits) итераций обработки инструкций, \(findings) цепочек. Совпадающее происхождение на входящих путях; switch и исключения не моделируются."]
    }
}

/// A bounded, instruction-level CFG. Analyze only methods with explicit
/// branches and a potentially relevant source. No exceptional edges are
/// guessed. Evidence is emitted only after convergence, never mid-iteration.
enum UniversalControlFlow {
    static let maxInstructions = 2048
    static let maxVisits = 8192
    static let globalVisits = 2_000_000
    private static let conditions: Set<String> = [
        "if-eq","if-ne","if-lt","if-ge","if-gt","if-le",
        "if-eqz","if-nez","if-ltz","if-gez","if-gtz","if-lez"
    ]
    private static let jumps: Set<String> = ["goto","goto/16","goto/32"]
    private static let exits: Set<String> = ["return","return-object","return-wide","return-void","throw"]
    struct Instruction {
        let text: String
        let line: Int
        let op: String
        let target: String?
    }
    struct Graph {
        let initial: UniversalRegisterFlow.Method
        let nodes: [Instruction]
        let edges: [[Int]]
        let labelTargets: Set<Int>
    }
    struct Finding {
        let line: Int
        let target: String
        let signal: UniversalPrivacy.Signal
    }
    enum Status { case complete, unsupported, limited }
    struct Result {
        let status: Status
        let visits: Int
        let findings: [Finding]
    }

    private static func tokens(_ text: String) -> [String] {
        (text.split(separator:"#",maxSplits:1).first ?? "")
            .split(whereSeparator:\.isWhitespace).map(String.init)
    }
    private static func isRegister(_ text: String) -> Bool {
        guard let first = text.first, first == "p" || first == "v", text.count > 1,
              text.dropFirst().utf8.allSatisfy({ (48...57).contains($0) }),
              let n = Int(text.dropFirst()), n < 65536 else { return false }
        return true
    }
    static func graph(header: String, body: [(Int,String)]) -> Graph? {
        var initial = UniversalRegisterFlow.Method()
        initial.begin(header)
        var declaration = false, nodes: [Instruction] = [], labels: [String:Int] = [:]
        for (line,text) in body {
            if text.isEmpty || text.hasPrefix("#") { continue }
            let words = tokens(text)
            guard let op = words.first else { continue }
            if op == ".locals" || op == ".registers" {
                guard !declaration, nodes.isEmpty, labels.isEmpty else { return nil }
                declaration = true; initial.other(text)
                continue
            }
            if [".line",".prologue",".epilogue",".local",".end",".restart",".param"].contains(op) {
                // Only known debug directives. Reject annotation/handler metadata.
                if op == ".end" && !["local","param"].contains(words.dropFirst().first ?? "") { return nil }
                if op == ".restart" && words.dropFirst().first != "local" { return nil }
                continue
            }
            guard declaration else { return nil }
            if op.hasPrefix(":") {
                guard words.count == 1, labels[op] == nil else { return nil }
                labels[op] = nodes.count
                continue
            }
            guard !op.hasPrefix("."), !op.contains("switch"), op != "fill-array-data",
                  !op.hasPrefix("if-") || conditions.contains(op),
                  !op.hasPrefix("goto") || jumps.contains(op),
                  !op.hasPrefix("return") || exits.contains(op) else { return nil }
            var target: String?
            if conditions.contains(op) || jumps.contains(op) {
                let operands = words.dropFirst().joined(separator:" ").components(separatedBy:",").map {
                    $0.trimmingCharacters(in:.whitespaces)
                }
                let expected = jumps.contains(op) ? 1 : op.hasSuffix("z") ? 2 : 3
                guard operands.count == expected, let label = operands.last, label.hasPrefix(":"),
                      operands.dropLast().allSatisfy(isRegister) else { return nil }
                target = label
            }
            nodes.append(.init(text:text,line:line,op:op,target:target))
            guard nodes.count <= maxInstructions else { return nil }
        }
        guard declaration, initial.cfgReady, !nodes.isEmpty,
              nodes.contains(where:{ $0.target != nil }) else { return nil }
        var edges = [[Int]]()
        for (i,node) in nodes.enumerated() {
            if exits.contains(node.op) { edges.append([]); continue }
            var successors: [Int] = []
            if let label = node.target {
                guard let target = labels[label], target < nodes.count else { return nil }
                // A branch cannot enter a move-result instruction.
                guard !nodes[target].op.hasPrefix("move-result") else { return nil }
                successors.append(target)
            }
            if !jumps.contains(node.op) {
                guard i+1 < nodes.count else { return nil }
                if !successors.contains(i+1) { successors.append(i+1) }
            }
            edges.append(successors)
        }
        return .init(initial:initial,nodes:nodes,edges:edges,labelTargets:Set(labels.values))
    }

    private static func step(_ state: inout UniversalRegisterFlow.Method, node: Instruction,
                             summaries: [String:UniversalForwarding.Summary]) -> [UniversalPrivacy.Signal] {
        state.cfgPrepareStep()
        if node.target != nil { state.cfgBoundary(); return [] }
        if exits.contains(node.op) { state.cfgBoundary(); return [] }
        guard let call = UniversalForwarding.parseCall(node.text) else {
            state.other(node.text); return []
        }
        let summary = call.baseOpcode == "invoke-static" ? summaries[call.target] : nil
        return state.invoke(target:summary?.target ?? call.target,
            opcode:summary.map { $0.opcode + (call.opcode.hasSuffix("/range") ? "/range" : "") } ?? call.opcode,
            registers:call.registers,line:node.line,forwardedBy:summary == nil ? nil : call.target,
            forwardedDepth:summary?.depth ?? 0)
    }

    static func analyze(header: String, body: [(Int,String)],
                        summaries: [String:UniversalForwarding.Summary] = [:],
                        budget: Int = maxVisits) -> Result {
        guard body.count <= maxInstructions * 4 else { return .init(status:.limited,visits:0,findings:[]) }
        guard let graph = graph(header:header,body:body) else { return .init(status:.unsupported,visits:0,findings:[]) }
        let limit = min(budget,maxVisits)
        var incoming: [Int:UniversalRegisterFlow.Method] = [0:graph.initial]
        var queue = [0], queued: Set<Int> = [0], cursor = 0, visits = 0
        while cursor < queue.count {
            guard visits < limit else { return .init(status:.limited,visits:visits,findings:[]) }
            let index = queue[cursor]; cursor += 1; queued.remove(index); visits += 1
            guard var state = incoming[index] else { continue }
            _ = step(&state,node:graph.nodes[index],summaries:summaries)
            for successor in graph.edges[index] {
                var next = state
                next.cfgPrepareStep()
                if graph.labelTargets.contains(successor) { next.cfgBoundary() }
                let changed: Bool
                if var old = incoming[successor] {
                    changed = old.cfgIntersect(next)
                    if changed { incoming[successor] = old }
                } else {
                    incoming[successor] = next; changed = true
                }
                if changed && queued.insert(successor).inserted { queue.append(successor) }
            }
        }
        // Reserve budget for the final evidence pass as well.
        guard incoming.count <= limit-visits else { return .init(status:.limited,visits:visits,findings:[]) }
        var findings: [Finding] = []
        for index in incoming.keys.sorted() {
            guard var state = incoming[index] else { continue }
            let node = graph.nodes[index]; visits += 1
            for signal in step(&state,node:node,summaries:summaries) {
                let explanation = "CFG: согласованное происхождение значения на проанализированных входящих путях. " + signal.explanation
                findings.append(.init(line:node.line,target:UniversalForwarding.parseCall(node.text)?.target ?? node.op,
                    signal:.init(category:signal.category,kind:.controlFlow,explanation:explanation,networkFlow:signal.networkFlow)))
            }
        }
        return .init(status:.complete,visits:visits,findings:findings)
    }

    static func scan(_ source: String, file: String, summaries: [String:UniversalForwarding.Summary],
                     audit: inout UniversalControlFlowAudit, privacy: inout UniversalPrivacy.Accumulator?) {
        audit.scannedClasses += 1
        guard source.contains("invoke-"), source.contains("if-") || source.contains("goto") else { return }
        var header: String?, body: [(Int,String)] = [], branch = false, possibleSource = false, oversized = false
        for (i,raw) in source.split(separator:"\n",omittingEmptySubsequences:false).enumerated() {
            let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if line.hasPrefix(".method ") || line.hasPrefix(".method\t") {
                header = line; body.removeAll(keepingCapacity:true); branch = false; possibleSource = false; oversized = false
            } else if line == ".end method" {
                if let header, branch, possibleSource {
                    audit.candidates += 1
                    if oversized || audit.visits >= globalVisits {
                        audit.limited += 1
                    } else {
                        let result = analyze(header:header,body:body,summaries:summaries,budget:globalVisits-audit.visits)
                        audit.visits += result.visits
                        switch result.status {
                        case .unsupported: audit.unsupported += 1
                        case .limited: audit.limited += 1
                        case .complete:
                            audit.analyzed += 1
                            audit.findings += result.findings.count
                            for finding in result.findings {
                                privacy?.record([finding.signal],file:file,line:finding.line,target:finding.target)
                            }
                        }
                    }
                }
                header = nil
            } else if header != nil {
                if line.hasPrefix("if-") || line.hasPrefix("goto") { branch = true }
                if !possibleSource, let call = UniversalForwarding.parseCall(line) {
                    let target = call.baseOpcode == "invoke-static" ? summaries[call.target]?.target ?? call.target : call.target
                    possibleSource = UniversalRegisterFlow.sources[target] != nil
                }
                if body.count < maxInstructions * 4 { body.append((i+1,line)) }
                else { oversized = true }
            }
        }
    }
}
