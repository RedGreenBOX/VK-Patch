import Foundation

public struct UniversalNativeBufferAudit: Codable, Sendable {
    public struct Finding: Codable, Sendable {
        public let function: UInt64
        public let source: String
        public let sourceVA: UInt64
        public let sink: String
        public let sinkVA: UInt64
        public let preservedRegister: Int
        public let category: PrivacyCategory
    }
    public var sourceSites = 0
    public var candidates = 0
    public var limited = false
    public var findings: [Finding] = []
    public var lines: [String] {
        ["  ARM64 буферы: источников \(sourceSites), кандидатов повторного использования \(candidates)" + (limited ? " (лимит)" : "") + ".",
         "  Совпадение адреса буфера не доказывает его содержимое, успех чтения, длину отправки или фактическое исполнение."] +
        findings.prefix(16).map { "  " + $0.source + " → " + $0.sink + " через x" + String($0.preservedRegister) }
    }
}

/// Narrow ABI-aware local evidence: selected native APIs write to x1,
/// then selected network APIs consume a buffer at x1. Require explicit
/// MOV x1,x19...x28 on both sides of the source; unknown instructions,
/// branches and other calls stop the candidate. A preserved register is
/// an ABI assumption, not a proof of memory or runtime data provenance.
enum UniversalNativeBufferFlow {
    static let sources: [String:PrivacyCategory] = ["__system_property_get":.identifiers,"AAudioStream_read":.microphone]
    static let sinks: Set<String> = ["send","sendto","SSL_write","SSL_write_ex"]
    static let maxSites = 20_000
    static let maxExamples = 128

    static func move(_ word: UInt32) -> (destination:Int,source:Int)? {
        // MOV Xd,Xm alias of ORR Xd,XZR,Xm with no shift.
        guard word & 0xffe0ffe0 == 0xaa0003e0, word&31 != 31, (word>>16)&31 != 31 else { return nil }
        return (Int(word&31),Int((word>>16)&31))
    }
    static func inspect(function: UniversalNativeCallGraph.Function,calls: [UniversalNativeGraphAudit.Edge],
                        word: (Int)->UInt32,audit: inout UniversalNativeBufferAudit) {
        let byAddress = Dictionary(grouping:calls,by:\.instruction)
        for source in calls {
            guard let name = source.importedName, let category = sources[name] else { continue }
            guard audit.sourceSites < maxSites else { audit.limited = true; return }
            audit.sourceSites += 1
            guard source.instruction >= function.start+4, source.instruction < function.end,
                  let setup = move(word(function.offset+Int(source.instruction-function.start)-4)),
                  setup.destination == 1, (19...28).contains(setup.source) else { continue }
            let saved = setup.source
            var argument = false
            for step in 1...8 {
                let pc = source.instruction+UInt64(step*4)
                guard pc < function.end else { break }
                if let edges = byAddress[pc] {
                    guard edges.count == 1, argument, let sink = edges[0].importedName, sinks.contains(sink) else { break }
                    audit.candidates += 1
                    if audit.findings.count < maxExamples {
                        audit.findings.append(.init(function:function.start,source:name,sourceVA:source.instruction,
                            sink:sink,sinkVA:pc,preservedRegister:saved,category:category))
                    } else { audit.limited = true }
                    break
                }
                let op = word(function.offset+Int(pc-function.start))
                if op == 0xd503201f { continue }
                if let mov = move(op), mov.destination != saved {
                    if mov.destination == 1 { argument = mov.source == saved }
                    continue
                }
                // MOVZ/MOVK W/X to unrelated argument registers only.
                let kind = op&0x7f800000, dst = Int(op&31)
                if (kind == 0x52800000 || kind == 0x72800000), (0...7).contains(dst), dst != 1 { continue }
                break
            }
        }
    }
}
