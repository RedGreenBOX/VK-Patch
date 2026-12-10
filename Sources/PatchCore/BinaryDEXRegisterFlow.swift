import Foundation

/// Bounded register-word analysis for ordinary control flow. This is
/// diagnostic only: no inferred value authorizes a rewrite or a branch edit.
enum BinaryDEXRegisterFlow {
    enum Value: Equatable {
        case undefined, maybeUndefined, unknown, constant(Int32)
        func merged(with other: Value) -> Value {
            if self == other { return self }
            if self == .undefined || other == .undefined || self == .maybeUndefined || other == .maybeUndefined {
                return .maybeUndefined
            }
            return .unknown
        }
    }
    struct Result: Codable, Sendable {
        let reachableInstructions: Int
        let constantReads: Int
        let maybeUndefinedReads: Int
        let iterations: Int
    }
    private struct Operation {
        let reads: [Int]
        let destination: Int?
        let literal: Int32?
        let copy: Int?
        let width: Int
        let highLiteral: Int32?
        let next: [Int]
    }
    static let maxUnits = 512
    static let maxRegisters = 128
    static func inspect(_ words: [UInt16], header: BinaryRuleBody.Header,
                        resolve: (Int) throws -> String? = { _ in nil },
                        field: (Int) throws -> String? = { _ in nil }) -> Result? {
        guard header.tries == 0, header.registers >= header.incoming, header.incoming >= 0,
              header.registers <= maxRegisters, !words.isEmpty, words.count <= maxUnits,
              let layout = UniversalSDKInvokeReview.decode(words,methodCount:65536,fieldCount:65536,captureOffsets:true),
              BinaryDEXControlFlow.inspect(words,offsets:layout.instructionOffsets) != nil
        else { return nil }
        var ops: [Int:Operation] = [:]
        var resultKinds: [Int:String] = [:]
        var resultConsumers = Set<Int>()
        func resultKind(_ type: String) -> String? {
            switch type {
            case "V": return "void"
            case "J","D": return "wide"
            case "I","F","Z","B","S","C": return "scalar"
            default: return type.hasPrefix("[") || (type.hasPrefix("L") && type.hasSuffix(";")) ? "object" : nil
            }
        }
        for (index,i) in layout.instructionOffsets.enumerated() {
            let w = Int(words[i]), op = w & 255
            let next = index+1 < layout.instructionOffsets.count ? layout.instructionOffsets[index+1] : words.count
            var reads:[Int] = [], destination:Int?, literal:Int32?, copy:Int?
            var edges = [next], width = 1
            var highLiteral:Int32?
            switch op {
            case 0:
                guard w == 0 else { return nil }
            case 0x01,0x04,0x07:
                destination = (w >> 8)&15; copy = w >> 12; width = op == 4 ? 2 : 1
            case 0x02,0x05,0x08:
                destination = w >> 8; copy = Int(words[i+1]); width = op == 5 ? 2 : 1
            case 0x03,0x06,0x09:
                destination = Int(words[i+1]); copy = Int(words[i+2]); width = op == 6 ? 2 : 1
            case 0x0a...0x0c:
                let kind = op == 0x0b ? "wide" : op == 0x0c ? "object" : "scalar"
                guard resultKinds[i] == kind else { return nil }
                resultConsumers.insert(i)
                destination = w >> 8; width = op == 0x0b ? 2 : 1
            case 0x0e:
                guard w == 0 else { return nil }
                edges = []
            case 0x0f,0x10,0x11,0x27:
                reads = op == 0x10 ? [w >> 8,(w >> 8)+1] : [w >> 8]; edges = []
            case 0x12:
                destination = (w >> 8)&15
                let nibble = w >> 12
                literal = Int32(nibble < 8 ? nibble : nibble-16)
            case 0x13:
                destination = w >> 8; literal = Int32(Int16(bitPattern:words[i+1]))
            case 0x14:
                destination = w >> 8
                literal = Int32(bitPattern:UInt32(words[i+1]) | UInt32(words[i+2]) << 16)
            case 0x15:
                destination = w >> 8; literal = Int32(bitPattern:UInt32(words[i+1]) << 16)
            case 0x16...0x19:
                destination = w >> 8; width = 2
                let value: UInt64
                switch op {
                case 0x16: value = UInt64(bitPattern:Int64(Int16(bitPattern:words[i+1])))
                case 0x17: value = UInt64(bitPattern:Int64(Int32(bitPattern:UInt32(words[i+1]) | UInt32(words[i+2]) << 16)))
                case 0x18:
                    value = UInt64(words[i+1]) | UInt64(words[i+2]) << 16 | UInt64(words[i+3]) << 32 | UInt64(words[i+4]) << 48
                default: value = UInt64(words[i+1]) << 48
                }
                literal = Int32(bitPattern:UInt32(truncatingIfNeeded:value))
                highLiteral = Int32(bitPattern:UInt32(truncatingIfNeeded:value >> 32))
            case 0x21:
                destination = (w >> 8)&15; reads = [w >> 12]
            case 0x44...0x51:
                let value = w >> 8
                let wide = op == 0x45 || op == 0x4c
                reads = [Int(words[i+1]&255),Int(words[i+1] >> 8)]
                if op <= 0x4a { destination = value; width = wide ? 2 : 1 }
                else { reads += wide ? [value,value+1] : [value] }
            case 0x52...0x6d:
                guard let ref = try? field(Int(words[i+1])),
                      let colon = ref.lastIndex(of:":") else { return nil }
                let type = String(ref[ref.index(after:colon)...])
                let variant = (op-0x52)%7
                let validType: Bool
                switch variant {
                case 0: validType = type == "I" || type == "F"
                case 1: validType = type == "J" || type == "D"
                case 2: validType = resultKind(type) == "object"
                case 3: validType = type == "Z"
                case 4: validType = type == "B"
                case 5: validType = type == "C"
                default: validType = type == "S"
                }
                guard validType else { return nil }
                let instance = op < 0x60, value = instance ? (w >> 8)&15 : w >> 8
                let write = ((op-0x52)/7)%2 == 1
                if instance { reads.append(w >> 12) }
                if write { reads += variant == 1 ? [value,value+1] : [value] }
                else { destination = value; width = variant == 1 ? 2 : 1 }
            case 0x6e...0x72,0x74...0x78:
                guard let target = try? resolve(Int(words[i+1])),
                      let close = target.lastIndex(of:")"),
                      let kind = resultKind(String(target[target.index(after:close)...])),
                      let params = BinaryRuleBody.argumentWidths(target) else { return nil }
                let range = op >= 0x74, isStatic = op == 0x71 || op == 0x77
                let widths = (isStatic ? [] : [1]) + params
                let count = range ? w >> 8 : w >> 12
                guard count == widths.reduce(0,+), count <= header.outgoing else { return nil }
                let packed = Int(words[i+2])
                if range { reads = (0..<count).map { packed+$0 } }
                else {
                    guard count <= 5 else { return nil }
                    reads = Array([packed&15,(packed>>4)&15,(packed>>8)&15,packed>>12,(w>>8)&15].prefix(count))
                }
                var at = 0
                for span in widths {
                    if span == 2 && reads[at+1] != reads[at]+1 { return nil }
                    at += span
                }
                resultKinds[next] = kind
            case 0x28:
                edges = [i+Int(Int8(bitPattern:UInt8(w >> 8)))]
            case 0x29:
                edges = [i+Int(Int16(bitPattern:words[i+1]))]
            case 0x2a:
                edges = [i+MAXDEXPayload.signed32(words[i+1],words[i+2])]
            case 0x32...0x37:
                reads = [(w >> 8)&15,w >> 12]
                edges.append(i+Int(Int16(bitPattern:words[i+1])))
            case 0x38...0x3d:
                reads = [w >> 8]
                edges.append(i+Int(Int16(bitPattern:words[i+1])))
            default: return nil
            }
            if let copy { reads += (0..<width).map { copy+$0 } }
            guard (reads + (destination.map { dst in (0..<width).map { dst+$0 } } ?? [])).allSatisfy({ (0..<header.registers).contains($0) })
            else { return nil }
            ops[i] = .init(reads:reads,destination:destination,literal:literal,copy:copy,width:width,highLiteral:highLiteral,next:edges)
        }
        guard ops.values.allSatisfy({ $0.next.allSatisfy { ops[$0] != nil } }) else { return nil }
        // A move-result may only be entered from its immediate producer.
        var incomingEdges: [Int:Set<Int>] = [:]
        for (source,op) in ops {
            for target in op.next where resultConsumers.contains(target) {
                incomingEdges[target,default:[]].insert(source)
            }
        }
        let previous = Dictionary(uniqueKeysWithValues: zip(layout.instructionOffsets.dropFirst(),layout.instructionOffsets))
        for consumer in resultConsumers {
            guard let producer = previous[consumer],
                  incomingEdges[consumer] == Set([producer]) else { return nil }
        }
        var initial = Array(repeating:Value.undefined,count:header.registers)
        for reg in (header.registers-header.incoming)..<header.registers { initial[reg] = .unknown }
        var states = [0:initial], pending = [0], queued:Set<Int> = [0], iterations = 0
        while let i = pending.popLast() {
            queued.remove(i)
            iterations += 1
            guard iterations <= 4096, let op = ops[i], var out = states[i] else { return nil }
            if let dst = op.destination {
                // Read the original pair before writing, including overlapping moves.
                if let literal = op.literal {
                    out[dst] = .constant(literal)
                    if let high = op.highLiteral { out[dst+1] = .constant(high) }
                } else if let copy = op.copy {
                    let values = Array(out[copy..<copy+op.width])
                    for j in 0..<op.width { out[dst+j] = values[j] }
                } else {
                    for j in 0..<op.width { out[dst+j] = .unknown }
                }
            }
            for next in op.next {
                let merged = states[next].map { zip($0,out).map { $0.0.merged(with:$0.1) } } ?? out
                if states[next] != merged {
                    states[next] = merged
                    if queued.insert(next).inserted { pending.append(next) }
                }
            }
        }
        // Count only after convergence, never count a transient state twice.
        var constantReads = 0, maybeUndefinedReads = 0
        for (i,state) in states {
            guard let op = ops[i] else { return nil }
            for r in op.reads {
                switch state[r] {
                case .constant: constantReads += 1
                case .undefined,.maybeUndefined: maybeUndefinedReads += 1
                case .unknown: break
                }
            }
        }
        return .init(reachableInstructions:states.count,constantReads:constantReads,
                     maybeUndefinedReads:maybeUndefinedReads,iterations:iterations)
    }
}
