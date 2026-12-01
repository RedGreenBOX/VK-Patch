import Foundation

/// A conservative lexical prefilter for existing declaration readers.
/// Only definite non-directive ASCII lines are rejected. Unicode prefixes
/// fall back to the existing Foundation trimming and tokenization rules.
enum SmaliDirectiveScan {
    static func mayBeDirective(_ line:Substring) -> Bool {
        for byte in line.utf8 {
            switch byte {
            case 9...13,32: continue
            case 46: return true
            case 128...255: return true
            default: return false
            }
        }
        return false
    }

    /// Avoid constructing an array containing every line of a large file.
    static func forEach(_ source:String,visit:(Substring)throws->Void) rethrows {
        var cursor = source.startIndex
        while cursor < source.endIndex {
            let end = source[cursor...].firstIndex(where:\.isNewline) ?? source.endIndex
            let raw = source[cursor..<end]
            if mayBeDirective(raw) { try visit(raw) }
            cursor = end == source.endIndex ? end : source.index(after:end)
        }
    }
}
