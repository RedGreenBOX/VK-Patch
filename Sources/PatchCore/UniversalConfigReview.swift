import Foundation

/// Inspect only known configuration key names. Never report arbitrary
/// values, URLs, credentials or other application data.
enum UniversalConfigReview {
    static let maxFileBytes = 128*1024
    static let totalBytes = 4*1024*1024
    static let maxFiles = 128
    static let keys: Set<String> = ["proxyHost","proxyPort","http.proxyHost","http.proxyPort",
        "https.proxyHost","https.proxyPort","socksProxyHost","socksProxyPort",
        "dnsServers","privateDnsServerName","net.dns1","net.dns2","mtu","interfaceName",
        "analyticsEnabled","telemetryEnabled","crashReportingEnabled"]
    static func isCandidate(_ path: String) -> Bool {
        guard path.hasPrefix("assets/") || path.hasPrefix("res/raw/") || path.hasPrefix("res/raw-") else { return false }
        let ext = URL(fileURLWithPath:path).pathExtension.lowercased()
        return ext == "json" || ext == "properties"
    }
    // Guard parser depth, including brackets inside strings and escapes.
    static func boundedJSON(_ data: Data) -> Bool {
        var depth = 0, quoted = false, escaped = false
        for b in data {
            if quoted {
                if escaped { escaped = false }
                else if b == 92 { escaped = true }
                else if b == 34 { quoted = false }
            } else if b == 34 { quoted = true }
            else if b == 123 || b == 91 { depth += 1; if depth > 24 { return false } }
            else if b == 125 || b == 93 { depth -= 1; if depth < 0 { return false } }
        }
        return depth == 0 && !quoted && !escaped
    }
    static func inspect(_ data: Data,path: String) -> [String]? {
        guard data.count <= maxFileBytes,isCandidate(path) else { return nil }
        var found = Set<String>()
        if path.lowercased().hasSuffix(".json") {
            guard boundedJSON(data),let root = try? JSONSerialization.jsonObject(with:data) else { return nil }
            var queue: [Any] = [root], visited = 0
            while let next = queue.popLast() {
                visited += 1; guard visited <= 8192,queue.count <= 8192 else { return nil }
                if let dict = next as? [String:Any] {
                    guard dict.count <= 8192-queue.count else { return nil }
                    for (key,value) in dict {
                        if keys.contains(key) { found.insert(key) }
                        if value is [String:Any] || value is [Any] { queue.append(value) }
                    }
                } else if let array = next as? [Any] {
                    guard array.count <= 8192-queue.count else { return nil }
                    for value in array where value is [String:Any] || value is [Any] { queue.append(value) }
                }
            }
        } else {
            guard let text = String(data:data,encoding:.utf8) else { return nil }
            var continuation = false
            for raw in text.split(whereSeparator:\.isNewline) {
                let line = raw.trimmingCharacters(in:.whitespaces)
                let prior = continuation
                continuation = line.reversed().prefix(while:{ $0 == "\\" }).count % 2 == 1
                if prior || continuation || line.hasPrefix("#") || line.hasPrefix("!") { continue }
                guard let sep = line.firstIndex(where:{ $0 == "=" || $0 == ":" || $0.isWhitespace }) else { continue }
                let key = String(line[..<sep])
                if keys.contains(key) { found.insert(key) }
            }
        }
        return found.sorted()
    }
    static func signal(_ key: String) -> UniversalPrivacy.Signal {
        let category: PrivacyCategory = ["analyticsEnabled","telemetryEnabled","crashReportingEnabled"].contains(key) ? .telemetry : .vpn
        return .init(category:category,kind:.configurationKey,explanation:"Известное имя ключа конфигурации; значение не извлекается. Использование и назначение не установлены.")
    }
}

public struct UniversalConfigCoverage: Codable, Sendable {
    public var expected = 0
    public var attempted = 0
    public var parsed = 0
    public var line: String {
        "Конфигурации JSON/properties: разобрано \(parsed)/\(expected), ошибок \(attempted-parsed), пропущено \(expected-attempted). Только известные имена ключей, без значений."
    }
}
