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

    /// Validate supported straight-line operations, exact invocation arity
    /// and register spans. No CFG/type inference or metadata rewriting.
    static func classify(actualID:String, header h:Header, words:[UInt16],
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
        func valid(_ r:Int) -> Bool { r >= 0 && r < h.registers }
        var i = 0
        while i < words.count {
            let w = Int(words[i]), op = w & 255
            switch op {
            case 0:
                guard w == 0 else { return .needsSmali }
                i += 1
            case 0x0e:
                guard w == 0x000e, i == words.count-1 else { return .needsSmali }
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
            case 0x01,0x07:
                guard valid((w >> 8)&15),valid(w >> 12) else { return .needsSmali }
                i += 1
            case 0x02,0x08:
                guard i+1 < words.count,valid(w >> 8),valid(Int(words[i+1])) else { return .needsSmali }
                i += 2
            case 0x03,0x09:
                guard i+2 < words.count,w >> 8 == 0,valid(Int(words[i+1])),valid(Int(words[i+2])) else { return .needsSmali }
                i += 3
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
        }
        return words.last == 0x000e ? .confirmed : .needsSmali
    }
}
