import Foundation

/// Structural normal-flow audit, not an ART verifier. Exceptional edges,
/// register types and runtime behavior are deliberately outside this result.
enum BinaryDEXControlFlow {
    struct Result {
        let instructions: Int
        let edges: Int
        let backwardEdges: Int
        let unreachable: Int
    }
    static let maxUnits = 8192
    static let maxEdges = 32768
    static func inspect(_ words: [UInt16], offsets: [Int]) -> Result? {
        guard !words.isEmpty, words.count <= maxUnits,
              offsets.first == 0, offsets.count <= words.count,
              offsets.allSatisfy({ words.indices.contains($0) }),
              zip(offsets,offsets.dropFirst()).allSatisfy({ $0.0 < $0.1 }) else { return nil }
        var instructions = Set<Int>(), payloads: [Int:MAXDEXPayload.Table] = [:]
        for (i,offset) in offsets.enumerated() {
            let w = words[offset]
            if w & 255 == 0 && w != 0 {
                guard let payload = MAXDEXPayload.read(words,at:offset),
                      offset+payload.width == (i+1 < offsets.count ? offsets[i+1] : words.count)
                else { return nil }
                payloads[offset] = payload
            } else { instructions.insert(offset) }
        }
        guard instructions.contains(0) else { return nil }
        var edges: [Int:[Int]] = [:]
        var used = Set<Int>(), count = 0, backward = 0
        for (i,offset) in offsets.enumerated() where instructions.contains(offset) {
            let w = Int(words[offset]), op = w & 255
            let next = i+1 < offsets.count ? offsets[i+1] : words.count
            let width = next-offset
            var targets: [Int] = []
            switch op {
            case 0x0e...0x11,0x27: break // return / throw
            case 0x28:
                guard width == 1 else { return nil }
                let delta = Int(Int8(bitPattern:UInt8(w >> 8)))
                guard delta != 0 else { return nil }
                targets.append(offset+delta)
            case 0x29,0x32...0x3d:
                guard width == 2 else { return nil }
                let delta = Int(Int16(bitPattern:words[offset+1]))
                guard delta != 0 else { return nil }
                targets.append(offset+delta)
                if op != 0x29 { targets.append(next) }
            case 0x2a:
                guard width == 3 else { return nil }
                targets.append(offset+MAXDEXPayload.signed32(words[offset+1],words[offset+2]))
            case 0x26,0x2b,0x2c:
                guard width == 3 else { return nil }
                let address = offset+MAXDEXPayload.signed32(words[offset+1],words[offset+2])
                let expected: UInt16 = op == 0x26 ? 0x0300 : (op == 0x2b ? 0x0100 : 0x0200)
                guard let table = payloads[address], table.kind == expected,
                      table.relativeTargets.count <= maxEdges-count else { return nil }
                used.insert(address)
                targets += table.relativeTargets.map { offset+$0 }
                targets.append(next)
            default: targets.append(next)
            }
            // An alignment nop immediately before a payload has no legal
            // executable successor. Treat it as padding only if no edge
            // enters it (checked below); reject every other invalid edge.
            if w == 0, offset % 2 == 1, payloads[next] != nil {
                edges[offset] = targets
                continue
            }
            guard targets.allSatisfy(instructions.contains), targets.count <= maxEdges-count else { return nil }
            count += targets.count
            backward += targets.filter { $0 <= offset }.count
            edges[offset] = targets
        }
        guard used == Set(payloads.keys) else { return nil }
        let incoming = Set(edges.values.flatMap { $0 })
        let padding = Set(instructions.filter { offset in
            offset % 2 == 1 && words[offset] == 0 && payloads[offset+1] != nil &&
                edges[offset] == [offset+1] && !incoming.contains(offset)
        })
        for offset in padding { instructions.remove(offset); edges.removeValue(forKey:offset) }
        guard edges.values.allSatisfy({ $0.allSatisfy(instructions.contains) }) else { return nil }
        var reached = Set<Int>(), pending = [0]
        while let offset = pending.popLast() {
            if reached.insert(offset).inserted { pending += edges[offset] ?? [] }
        }
        return .init(instructions:instructions.count,edges:count,backwardEdges:backward,
                     unreachable:instructions.count-reached.count)
    }
}
