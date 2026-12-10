import Foundation

/// Deliberately narrow direct implementation of the simple noReport rule.
/// Any unsupported code or metadata falls back to the existing Smali guard.
enum BinaryRuleBody {
    static let maxUnits = 2048
    enum State: String { case confirmed, alreadyStub, needsSmali }
    struct Header {
        let flags: Int
        let registers: Int
        let incoming: Int
        let outgoing: Int
        let tries: Int
        let debugInfo: Int
        let annotations: Int
    }

    /// Parse parameter word count, including wide parameters and array types.
    static func argumentWidths(_ signature: String) -> [Int]? {
        guard let open = signature.firstIndex(of:"("), let close = signature.firstIndex(of:")"), open < close else { return nil }
        let p = Array(signature[signature.index(after:open)..<close].utf8)
        var widths:[Int] = [], i = 0
        while i < p.count {
            var array = false
            while i < p.count && p[i] == 91 { array = true; i += 1 }
            guard i < p.count else { return nil }
            let kind = p[i]; i += 1
            if kind == 76 {
                let start = i
                while i < p.count && p[i] != 59 { i += 1 }
                guard i < p.count, i > start else { return nil }
                i += 1
            } else if ![66,67,68,70,73,74,83,90].contains(kind) { return nil }
            widths.append(!array && (kind == 68 || kind == 74) ? 2 : 1)
        }
        return widths
    }

    /// Validate instruction boundaries, bounded control flow, exact
    /// invocation arity and register spans. Not a complete ART type verifier.
    static func classify(actualID:String, header h:Header, words:[UInt16],
                         field: (Int) throws -> String? = { _ in nil },
                         exceptions: (MAXPartialDEX.Body) throws -> [MAXExceptionDEX.Region] = { _ in [] },
                         resolve:(Int)throws->String) throws -> State {
        guard let rule = PrivacyProfile.resolve(actualID), case .noReport = rule.action,
              let arrow = actualID.range(of:"->"), actualID.hasSuffix(")V"),
              !actualID[arrow.upperBound...].hasPrefix("<"),
              h.flags & 0x20520 == 0, (0...8).contains(h.tries), h.debugInfo == 0, h.annotations == 0,
              h.registers >= h.incoming, h.incoming >= 0,
              h.registers <= 65535, !words.isEmpty, words.count <= maxUnits,
              (h.flags & 8 != 0) == (String(actualID[..<arrow.lowerBound]) == PrivacyProfile.metrica),
              let parameters = argumentWidths(actualID),
              h.incoming == parameters.reduce(0,+) + (h.flags & 8 == 0 ? 1 : 0)
        else { return .needsSmali }
        if words == [0x000e] && h.registers == h.incoming && h.tries == 0 { return .alreadyStub }
        func valid(_ r:Int, wide:Bool = false) -> Bool { r >= 0 && r + (wide ? 1 : 0) < h.registers }
        var successors: [Int:[Int]] = [:]
        var payloads: [Int:MAXDEXPayload.Table] = [:]
        var payloadRefs: [Int:(address:Int, kind:UInt16)] = [:]
        var returns = Set<Int>()
        var moveExceptions = Set<Int>()
        var i = 0
        while i < words.count {
            let start = i
            let w = Int(words[i]), op = w & 255
            if op == 0 && w != 0 {
                guard let table = MAXDEXPayload.read(words,at:i) else { return .needsSmali }
                payloads[i] = table
                i += table.width
                continue
            }
            var branch: Int?
            var fallthroughAllowed = true
            switch op {
            case 0:
                guard w == 0 else { return .needsSmali }
                i += 1
            case 0x0d:
                guard h.tries > 0, valid(w >> 8) else { return .needsSmali }
                moveExceptions.insert(start)
                i += 1
            case 0x0e:
                guard w == 0x000e else { return .needsSmali }
                returns.insert(start)
                fallthroughAllowed = false
                i += 1
            case 0x12:
                guard valid((w >> 8) & 15) else { return .needsSmali }
                i += 1
            case 0x13,0x15:
                guard i+1 < words.count,valid(w >> 8) else { return .needsSmali }
                i += 2
            case 0x14:
                guard i+2 < words.count,valid(w >> 8) else { return .needsSmali }
                i += 3
            case 0x16,0x19:
                guard i+1 < words.count,valid(w >> 8,wide:true) else { return .needsSmali }
                i += 2
            case 0x17:
                guard i+2 < words.count,valid(w >> 8,wide:true) else { return .needsSmali }
                i += 3
            case 0x18:
                guard i+4 < words.count,valid(w >> 8,wide:true) else { return .needsSmali }
                i += 5
            case 0x01,0x04,0x07:
                guard valid((w >> 8)&15,wide:op == 0x04),valid(w >> 12,wide:op == 0x04) else { return .needsSmali }
                i += 1
            case 0x02,0x05,0x08:
                guard i+1 < words.count,valid(w >> 8,wide:op == 0x05),valid(Int(words[i+1]),wide:op == 0x05) else { return .needsSmali }
                i += 2
            case 0x03,0x06,0x09:
                guard i+2 < words.count,w >> 8 == 0,valid(Int(words[i+1]),wide:op == 0x06),valid(Int(words[i+2]),wide:op == 0x06) else { return .needsSmali }
                i += 3
            case 0x21: // array-length, 12x
                guard valid((w >> 8)&15),valid(w >> 12) else { return .needsSmali }
                i += 1
            case 0x26,0x2b,0x2c:
                guard i+2 < words.count,valid(w >> 8) else { return .needsSmali }
                let address = start+MAXDEXPayload.signed32(words[i+1],words[i+2])
                let kind:UInt16 = op == 0x26 ? 0x0300 : (op == 0x2b ? 0x0100 : 0x0200)
                payloadRefs[start] = (address,kind)
                i += 3
            case 0x28...0x2a:
                let delta: Int
                if op == 0x28 { delta = Int(Int8(bitPattern:UInt8(w >> 8))); i += 1 }
                else if op == 0x29 {
                    guard w >> 8 == 0, i+1 < words.count else { return .needsSmali }
                    delta = Int(Int16(bitPattern:words[i+1])); i += 2
                } else {
                    guard w >> 8 == 0, i+2 < words.count else { return .needsSmali }
                    delta = Int(Int32(bitPattern:UInt32(words[i+1]) | (UInt32(words[i+2]) << 16))); i += 3
                }
                guard delta != 0 else { return .needsSmali }
                branch = start+delta
                fallthroughAllowed = false
            case 0x32...0x3d:
                guard i+1 < words.count else { return .needsSmali }
                if op <= 0x37 {
                    guard valid((w >> 8)&15),valid(w >> 12) else { return .needsSmali }
                } else { guard valid(w >> 8) else { return .needsSmali } }
                let delta = Int(Int16(bitPattern:words[i+1]))
                guard delta != 0 else { return .needsSmali }
                branch = start+delta
                i += 2
            case 0x44...0x51: // aget/aput, 23x; wide values span two registers
                guard i+1 < words.count,valid(w >> 8,wide:op == 0x45 || op == 0x4c),
                      valid(Int(words[i+1]&255)),valid(Int(words[i+1] >> 8)) else { return .needsSmali }
                i += 2
            case 0x52...0x6d:
                guard i+1 < words.count,let ref = try field(Int(words[i+1])),
                      let colon = ref.lastIndex(of:":") else { return .needsSmali }
                let type = String(ref[ref.index(after:colon)...])
                let variant = (op-0x52)%7
                let correctType:Bool
                switch variant {
                case 0: correctType = type == "I" || type == "F"
                case 1: correctType = type == "J" || type == "D"
                case 2: correctType = type.hasPrefix("L") && type.hasSuffix(";") || type.hasPrefix("[")
                case 3: correctType = type == "Z"
                case 4: correctType = type == "B"
                case 5: correctType = type == "C"
                default: correctType = type == "S"
                }
                guard correctType else { return .needsSmali }
                if op < 0x60 {
                    guard valid((w >> 8)&15,wide:variant == 1),valid(w >> 12) else { return .needsSmali }
                } else {
                    guard valid(w >> 8,wide:variant == 1) else { return .needsSmali }
                }
                i += 2
            case 0x6e...0x72,0x74...0x78:
                guard i+2 < words.count else { return .needsSmali }
                let target = try resolve(Int(words[i+1]))
                guard target.hasSuffix(")V"), let params = argumentWidths(target) else { return .needsSmali }
                let range = op >= 0x74, isStatic = op == 0x71 || op == 0x77
                let widths = (isStatic ? [] : [1]) + params
                let count = range ? w >> 8 : w >> 12
                guard count == widths.reduce(0,+), count <= h.outgoing else { return .needsSmali }
                let packed = Int(words[i+2])
                let registers:[Int]
                if range {
                    guard count == 0 || packed+count <= h.registers else { return .needsSmali }
                    registers = (0..<count).map { packed+$0 }
                } else {
                    guard count <= 5 else { return .needsSmali }
                    registers = Array([packed&15,(packed>>4)&15,(packed>>8)&15,packed>>12,(w>>8)&15].prefix(count))
                }
                guard registers.allSatisfy({ valid($0) }) else { return .needsSmali }
                var at = 0
                for width in widths {
                    if width == 2 && registers[at+1] != registers[at]+1 { return .needsSmali }
                    at += width
                }
                i += 3
            default: return .needsSmali
            }
            var edges: [Int] = []
            if let branch { edges.append(branch) }
            if fallthroughAllowed { edges.append(i) }
            successors[start] = edges
        }
        // Payload words are data, never executable CFG nodes. Switch targets
        // are relative to the switch instruction, not the table address.
        var usedPayloads = Set<Int>()
        for (start, ref) in payloadRefs {
            guard let table = payloads[ref.address], table.kind == ref.kind,
                  usedPayloads.insert(ref.address).inserted else { return .needsSmali }
            if ref.kind != 0x0300 {
                guard table.relativeTargets.allSatisfy({ $0 != 0 }) else { return .needsSmali }
                successors[start,default:[]] += table.relativeTargets.map { start+$0 }
            }
        }
        guard usedPayloads.count == payloads.count, successors[0] != nil else { return .needsSmali }
        // An unreachable single NOP at an odd address immediately before a
        // payload is permitted alignment, but cannot be a branch destination.
        let padding = Set(payloads.keys.compactMap { address -> Int? in
            let before = address-1
            guard before > 0, words[before] == 0, successors[before] == [address],
                  !successors.values.contains(where:{ $0.contains(before) }) else { return nil }
            return before
        })
        for offset in padding { successors.removeValue(forKey:offset) }
        guard successors.values.allSatisfy({ $0.allSatisfy { successors[$0] != nil } }) else { return .needsSmali }
        if h.tries > 0 {
            // Reuse the bounded try_item/handler parser with the actual
            // instruction boundaries, including non-executable payloads.
            let offsets = (Array(successors.keys) + Array(payloads.keys) + Array(padding)).sorted()
            let dataIndices = Set(offsets.indices.filter { payloads[offsets[$0]] != nil || padding.contains(offsets[$0]) })
            let layout = MAXPartialDEX.Body(registers:h.registers,incoming:h.incoming,tries:h.tries,
                offsets:offsets,units:words.count,ops:offsets.map { .init(words:[words[$0]]) },
                payloadIndices:dataIndices)
            let regions = try exceptions(layout)
            guard regions.count == h.tries else { return .needsSmali }
            var handlers = Set<Int>()
            var previousEnd = 0
            let normalTargets = Set(successors.values.flatMap { $0 })
            for region in regions {
                guard region.start >= previousEnd, region.start < region.end,
                      region.end <= offsets.count, !region.handlers.isEmpty,
                      !dataIndices.contains(where:{ $0 >= region.start && $0 < region.end }) else { return .needsSmali }
                previousEnd = region.end
                var destinations: [Int] = []
                for handler in region.handlers {
                    guard offsets.indices.contains(handler.target) else { return .needsSmali }
                    let target = offsets[handler.target]
                    guard target != 0, moveExceptions.contains(target), !normalTargets.contains(target) else { return .needsSmali }
                    handlers.insert(target)
                    destinations.append(target)
                }
                // Conservative exception edges from each protected instruction.
                // This models possible handler reachability, not precise
                // throwability or exception type inference.
                for index in region.start..<region.end {
                    let source = offsets[index]
                    guard successors[source] != nil else { return .needsSmali }
                    successors[source,default:[]] += destinations
                }
            }
            guard handlers == moveExceptions else { return .needsSmali }
        } else if !moveExceptions.isEmpty { return .needsSmali }
        // Iterative traversal terminates even with back edges. Require every
        // executable instruction reachable, and a possible path to a return
        // from every node. This does NOT prove runtime loop termination.
        var reached = Set<Int>(), pending = [0]
        while let offset = pending.popLast() {
            if reached.insert(offset).inserted { pending += successors[offset] ?? [] }
        }
        guard reached.count == successors.count, !returns.isEmpty else { return .needsSmali }
        var predecessors: [Int:[Int]] = [:]
        for (source,edges) in successors {
            for target in edges { predecessors[target,default:[]].append(source) }
        }
        var canReturn = Set<Int>()
        pending = Array(returns)
        while let offset = pending.popLast() {
            if canReturn.insert(offset).inserted { pending += predecessors[offset] ?? [] }
        }
        return canReturn.count == successors.count ? .confirmed : .needsSmali
    }
}
