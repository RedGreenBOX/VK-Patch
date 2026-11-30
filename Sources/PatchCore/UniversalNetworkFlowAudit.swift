import Foundation

/// Counts observations per analysis pass, not unique runtime transfers.
/// A known SDK event can be reviewed using the existing optional rule;
/// network requests must never inherit an SDK modification category.
public struct UniversalNetworkFlowAudit: Codable, Sendable {
    public enum Destination: String, Codable, Sendable { case sdkEvent, networkRequest }
    public struct Relation: Codable, Sendable, Equatable {
        public let source: String
        public let sourceLine: Int
        public let sink: String
        public let argument: Int
        public let destination: Destination
        public let catalogCategory: UniversalModification?
        public let forwarded: Bool
    }
    public struct Example: Codable, Sendable {
        public let relation: Relation
        public let file: String
        public let line: Int
        public let kind: PrivacyEvidenceKind
    }
    public var sdkObservations = 0
    public var requestObservations = 0
    public var examples: [Example] = []
    public var lines: [String] {
        var result = ["Сетевые данные: \(sdkObservations) наблюдений передачи в известные SDK, \(requestObservations) наблюдений аргументов сетевых запросов; примеров \(examples.count).",
                      "Счётчики относятся к статическим цепочкам разных проходов и могут повторять один вызов. Категория каталога — возможное отдельное отключение события, не разрешение на удаление метода. Сетевые запросы не меняются."]
        for example in examples.prefix(24) {
            let item = example.relation
            let destination = item.destination == .sdkEvent ? "SDK" : "сетевой запрос"
            result.append("  \(example.file):\(example.line) · \(item.source) → \(item.sink) · \(destination)" +
                          (item.catalogCategory.map { " · каталог: " + $0.title } ?? "") +
                          (item.forwarded ? " · через обёртку" : ""))
        }
        return result
    }
    mutating func record(_ relation: Relation,file: String,line: Int,kind: PrivacyEvidenceKind) {
        switch relation.destination {
        case .sdkEvent: sdkObservations += 1
        case .networkRequest: requestObservations += 1
        }
        // Keep separate quotas so high-volume SDK events cannot hide network
        // request examples (or vice versa). Stable traversal order is retained.
        if examples.filter({ $0.relation.destination == relation.destination }).count < 24 {
            examples.append(.init(relation:relation,file:file,line:line,kind:kind))
        }
    }
    static func classify(source: String,sourceLine: Int,sink: String,argument: Int,forwarded: Bool) -> Relation? {
        guard let info = UniversalRegisterFlow.sources[source] else { return nil }
        let operatorData = source.hasPrefix("Landroid/telephony/TelephonyManager;->getNetwork") ||
            source.hasPrefix("Landroid/telephony/TelephonyManager;->getSimOperator") ||
            source == "Landroid/telephony/TelephonyManager;->getSimCountryIso()Ljava/lang/String;"
        let wifi = source.hasPrefix("Landroid/net/wifi/WifiInfo;->")
        guard info.category == .vpn || operatorData || wifi else { return nil }
        if let rule = UniversalModificationRules.additional[sink], rule.forcedBoolean == nil,
           [.analytics,.attribution,.crashes,.telemetry].contains(rule.category) {
            return .init(source:source,sourceLine:sourceLine,sink:sink,argument:argument,
                         destination:.sdkEvent,catalogCategory:rule.category,forwarded:forwarded)
        }
        if sink == "Landroid/webkit/WebView;->loadUrl(Ljava/lang/String;)V" ||
           sink == "Landroid/webkit/WebView;->postUrl(Ljava/lang/String;[B)V" {
            return .init(source:source,sourceLine:sourceLine,sink:sink,argument:argument,
                         destination:.networkRequest,catalogCategory:nil,forwarded:forwarded)
        }
        return nil
    }
}
