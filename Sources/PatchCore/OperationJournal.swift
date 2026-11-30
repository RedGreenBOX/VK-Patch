import Foundation

public struct JournalLine: Identifiable, Sendable, Equatable {
    public enum Level: Sendable { case stage, info, warning, error, success }
    public let id: Int
    public let timestamp: Date
    public let text: String
    public let level: Level
}

public struct OperationJournal: Sendable {
    public private(set) var lines: [JournalLine] = []
    public init() {}

    public mutating func append(_ text: String, level: JournalLine.Level = .info, at date: Date = Date()) {
        guard !text.isEmpty else { return }
        var parts = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        if parts.last == "" && parts.count > 1 { parts.removeLast() }
        for part in parts {
            let actual: JournalLine.Level
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            let upper = trimmed.uppercased()
            if level == .info && (upper.hasPrefix("E:") || upper.hasPrefix("ERROR") || upper.hasPrefix("EXCEPTION IN THREAD") || upper.hasPrefix("FATAL") || trimmed.contains(": error:")) { actual = .error }
            else if level == .info && (upper.hasPrefix("W:") || upper.hasPrefix("WARNING") || trimmed.hasPrefix("Не найдено") || trimmed.hasPrefix("Исключено:") || trimmed.hasPrefix("Неоднозначное правило:")) { actual = .warning }
            else { actual = level }
            lines.append(JournalLine(id: lines.count, timestamp: date, text: part, level: actual))
        }
    }

    public var text: String {
        guard !lines.isEmpty else { return "" }
        return lines.map(\.text).joined(separator: "\n") + "\n"
    }
}
