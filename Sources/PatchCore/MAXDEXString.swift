import Foundation

/// Lossless bounded DEX string_data_item payload normalization. DEX MUTF-8
/// encodes individual UTF-16 code units (including unpaired surrogates).
/// Do not use Swift String equality on decoded text: canonical equivalence
/// would collapse distinct Java strings. Only the internal ASCII token is
/// compared; neither token nor original value is exported in the audit.
enum MAXDEXString {
    static let maxUnits = 4096
    static let maxTokenBytes = 4 + 4 * maxUnits

    static func canonical(_ bytes: [UInt8], utf16Length: Int) -> String? {
        guard (0...maxUnits).contains(utf16Length), bytes.count <= 3 * maxUnits + 1 else { return nil }
        let hex = Array("0123456789abcdef".utf8)
        var token = Array("u16:".utf8)
        token.reserveCapacity(4 + 4 * utf16Length)
        var pos = 0
        for _ in 0..<utf16Length {
            guard pos < bytes.count else { return nil }
            let a = bytes[pos]; pos += 1
            let unit: UInt16
            switch a {
            case 1...127:
                unit = UInt16(a)
            case 0xc0:
                guard pos < bytes.count, bytes[pos] == 0x80 else { return nil }
                pos += 1; unit = 0
            case 0xc2...0xdf:
                guard pos < bytes.count else { return nil }
                let b = bytes[pos]; pos += 1
                guard (0x80...0xbf).contains(b) else { return nil }
                unit = (UInt16(a & 31) << 6) | UInt16(b & 63)
            case 0xe0...0xef:
                guard bytes.count - pos >= 2 else { return nil }
                let b = bytes[pos], c = bytes[pos+1]; pos += 2
                guard (0x80...0xbf).contains(b), (0x80...0xbf).contains(c),
                      a != 0xe0 || b >= 0xa0 else { return nil }
                unit = (UInt16(a & 15) << 12) | (UInt16(b & 63) << 6) | UInt16(c & 63)
            default: return nil
            }
            token.append(hex[Int((unit >> 12) & 15)])
            token.append(hex[Int((unit >> 8) & 15)])
            token.append(hex[Int((unit >> 4) & 15)])
            token.append(hex[Int(unit & 15)])
        }
        guard pos < bytes.count, bytes[pos] == 0 else { return nil }
        return String(decoding: token, as: UTF8.self)
    }
}
