import Foundation

enum APKCommandLog {
    static let diagnosticBytes = 256*1024

    static func diagnostic(_ url:URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom:url) else { return "" }
        defer { try? handle.close() }
        do {
            let length = try handle.seekToEnd()
            try handle.seek(toOffset:0)
            if length <= UInt64(diagnosticBytes) {
                return String(decoding:try handle.read(upToCount:diagnosticBytes) ?? Data(),as:UTF8.self)
            }
            let half = diagnosticBytes/2
            let head = try handle.read(upToCount:half) ?? Data()
            try handle.seek(toOffset:length-UInt64(half))
            let tail = try handle.read(upToCount:half) ?? Data()
            return String(decoding:head,as:UTF8.self)+"\n… середина журнала пропущена …\n"+String(decoding:tail,as:UTF8.self)
        } catch { return "" }
    }
}
