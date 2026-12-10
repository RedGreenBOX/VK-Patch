import Foundation

/// Bounded scalar register analysis for ordinary control flow. This is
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
        let next: [Int]
    }
    static let maxUnits = 512
    static let maxRegisters = 128
    static func inspect(_ words: [UInt16], header: BinaryRuleBody.Header) -> Result? {
        guard header.tries == 0, header.registers >= header.incoming, header.incoming >= 0,
              header.registers <= maxRegisters, !words.isEmpty, words.count <= maxUnits,
              let layout = UniversalSDKInvokeReview.decode(words,methodCount:0,fieldCount:0,captureOffsets:true),
              BinaryDEXControlFlow.inspect(words,offsets:layout.instructionOffsets) != nil
        else { return nil }
        var ops: [Int:Operation] = [:]
        for (index,i) in layout.instructionOffsets.enumerated() {
            let w = Int(words[i]), op = w & 255
            let next = index+1 < layout.instructionOffsets.count ? layout.instructionOffsets[index+1] : words.count
            var reads:[Int] = [], destination:Int?, literal:Int32?, copy:Int?
            var edges = [next]
            switch op {
            case 0:
                guard w == 0 else { return nil }
            case 0x01,0x07:
                destination = (w >> 8)&15; copy = w >> 12
            case 0x02,0x08:
                destination = w >> 8; copy = Int(words[i+1])
            case 0x03,0x09:
                destination = Int(words[i+1]); copy = Int(words[i+2])
            case 0x0e:
                guard w == 0 else { return nil }
                edges = []
            case 0x0f,0x11,0x27:
                reads = [w >> 8]; edges = []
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
            if let copy { reads.append(copy) }
            guard (reads + (destination.map { [$0] } ?? [])).allSatisfy({ (0..<header.registers).contains($0) })
            else { return nil }
            ops[i] = .init(reads:reads,destination:destination,literal:literal,copy:copy,next:edges)
        }
        guard ops.values.allSatisfy({ $0.next.allSatisfy { ops[$0] != nil } }) else { return nil }
        var initial = Array(repeating:Value.undefined,count:header.registers)
        for reg in (header.registers-header.incoming)..<header.registers { initial[reg] = .unknown }
        var states = [0:initial], pending = [0], queued:Set<Int> = [0], iterations = 0
        while let i = pending.popLast() {
            queued.remove(i)
            iterations += 1
            guard iterations <= 4096, let op = ops[i], var out = states[i] else { return nil }
            if let dst = op.destination {
                if let literal = op.literal { out[dst] = .constant(literal) }
                else if let copy = op.copy { out[dst] = out[copy] }
                else { out[dst] = .unknown }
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
