import Foundation

/// Snapshot measurements from Android system diagnostics, not continuous
/// profiling. Missing or ambiguous readings stay absent.
public struct AndroidPerformance: Codable, Sendable {
    public let launchTotalMilliseconds: Int?
    public let launchWaitMilliseconds: Int?
    public let sampleAttempts: Int
    public let pssKiB: [Int]
    public let cpuPercent: [Double]
    public var averagePSSKiB: Double? {
        pssKiB.isEmpty ? nil : pssKiB.reduce(0.0) { $0 + Double($1) } / Double(pssKiB.count)
    }
    public var averageCPUPercent: Double? {
        cpuPercent.isEmpty ? nil : cpuPercent.reduce(0,+) / Double(cpuPercent.count)
    }
}

public struct AndroidLifecycle: Codable, Sendable {
    public let backgroundObserved: Bool
    public let resumeObserved: Bool
    public let sameProcess: Bool
    public var passed: Bool { backgroundObserved && resumeObserved && sameProcess }
}

enum AndroidPerformanceParser {
    static func captures(_ text: String, _ pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)).compactMap {
            guard $0.numberOfRanges == 2, let range = Range($0.range(at: 1), in: text) else { return nil }
            return String(text[range])
        }
    }

    static func launch(_ text: String, field: String) -> Int? {
        guard ["TotalTime","WaitTime"].contains(field) else { return nil }
        let values = captures(text, "(?m)^" + field + #":[ \t]*(\d+)[ \t]*\r?$"#)
        guard values.count == 1, let value = Int(values[0]), (1...300_000).contains(value) else { return nil }
        return value
    }

    static func pss(_ text: String, pid: Int, package: String) -> Int? {
        let header = "MEMINFO in pid " + String(pid) + " [" + package + "]"
        guard text.components(separatedBy: header).count == 2 else { return nil }
        // Modern Android App Summary; never confuse TOTAL RSS with TOTAL PSS.
        let values = captures(text, #"(?m)^[ \t]*TOTAL PSS:[ \t]*(\d+)(?:[ \t]+TOTAL RSS:.*)?[ \t]*\r?$"#)
        guard values.count == 1, let value = Int(values[0]), (1...64*1024*1024).contains(value) else { return nil }
        return value
    }

    static func cpu(_ text: String, pid: Int, package: String) -> Double? {
        let target = NSRegularExpression.escapedPattern(for: package)
        let values = captures(text, #"(?m)^[ \t]*\+?(\d+(?:\.\d+)?)%[ \t]+"# + String(pid) + "/" + target + #":[ \t]"#)
        guard values.count == 1, let value = Double(values[0]), value.isFinite, (0...12800).contains(value) else { return nil }
        return value
    }
}
