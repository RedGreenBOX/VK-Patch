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

    /// Validate instruction boundaries, forward-only control flow, exact
    /// invocation arity and register spans. Not a complete ART type verifier.
    static func classify(actualID:String, header h:Header, words:[UInt16],
                         field: (Int) throws -> String? = { _ in nil },
                         resolve:(Int)throws->String) throws -> State {
        guard let rule = PrivacyProfile.resolve(actualID), case .noReport = rule.action,
              let arrow = actualID.range(of:"->"), actualID.hasSuffix(")V"),
              !actualID[arrow.upperBound...].hasPrefix("<"),
              h.flags & 0x20520 == 0, h.tries == 0, h.debugInfo == 0, h.annotations == 0,
              h.registers >= h.incoming, h.incoming >= 0,
              h.registers <= 65535, !words.isEmpty, words.count <= maxUnits,
              (h.flags & 8 != 0) == (String(actualID[..<arrow.lowerBound]) == PrivacyProfile.metrica),
              let parameters = argumentWidths(actualID),
              h.incoming == parameters.reduce(0,+) + (h.flags & 8 == 0 ? 1 : 0)
        else { return .needsSmali }
        if words == [0x000e] && h.registers == h.incoming { return .alreadyStub }
        func valid(_ r:Int, wide:Bool = false) -> Bool { r >= 0 && r + (wide ? 1 : 0) < h.registers }
        var successors: [Int:[Int]] = [:]
        var i = 0
        while i < words.count {
            let start = i
            let w = Int(words[i]), op = w & 255
            var branch: Int?
            var fallthroughAllowed = true
            switch op {
            case 0:
                guard w == 0 else { return .needsSmali }
                i += 1
            case 0x0e:
                guard w == 0x000e else { return .needsSmali }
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
                guard delta > 0 else { return .needsSmali }
                branch = start+delta
                fallthroughAllowed = false
            case 0x32...0x3d:
                guard i+1 < words.count else { return .needsSmali }
                if op <= 0x37 {
                    guard valid((w >> 8)&15),valid(w >> 12) else { return .needsSmali }
                } else { guard valid(w >> 8) else { return .needsSmali } }
                let delta = Int(Int16(bitPattern:words[i+1]))
                guard delta > 0 else { return .needsSmali }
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
                guard registers.allSatisfy(valid) else { return .needsSmali }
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
        // No jump into an operand, fall off the end, or unsupported dead
        // instructions. With strictly forward branches all paths terminate.
        guard successors.values.allSatisfy({ $0.allSatisfy { successors[$0] != nil } }) else { return .needsSmali }
        var reached = Set<Int>(), pending = [0]
        while let offset = pending.popLast() {
            if reached.insert(offset).inserted { pending += successors[offset] ?? [] }
        }
        return reached.count == successors.count ? .confirmed : .needsSmali
    }
}
