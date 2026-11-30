import Foundation

public struct AndroidTraffic: Codable, Sendable, Equatable {
    public let receivedBytes: Int64
    public let sentBytes: Int64
    public let receivedPackets: Int64
    public let sentPackets: Int64
}
public struct AndroidNetworkObservation: Codable, Sendable {
    public let launchAndObservation: AndroidTraffic?
    public let observationSeconds: Double?
    public let background: AndroidTraffic?
    public let backgroundSeconds: Double?
    public let backgroundPSSKiB: Int?
    public let backgroundCPUPercent: Double?
    public let backgroundRequested: Bool
    public let socketsBeforeLaunch: AndroidSocketCounts?
    public let socketsAfterObservation: AndroidSocketCounts?
    public let socketsInBackground: AndroidSocketCounts?
    public let limitations: [String]
}
enum AndroidNetworkStats {
    private static let invalid = PatchError("Статистика UID недоступна или неоднозначна.")
    static let limitations = [
        "Счётчики Android по уникальному UID; включают вспомогательные процессы с этим UID, но не изолированные UID.",
        "Принудительный системный опрос и интервалы учёта могут вносить задержку. VPN, переадресация и сетевые условия влияют на результат.",
        "Пакеты не являются соединениями. TCP/UDP — отдельные снимки живых сокетов по UID, если доступны все четыре таблицы IPv4/IPv6. Это не число созданных соединений за интервал.",
        "Ограничения Android, сетевые пространства имён и изолированные UID могут скрывать сокеты. Адреса, содержимое и сырые таблицы не экспортируются."
    ]
    struct Snapshot {
        // Raw identity strings are private, ephemeral, and never serialized.
        let rows: [String: AndroidTraffic]
    }
    static func uid(_ list: String, package: String) throws -> Int {
        let pairs = list.split(whereSeparator: \.isNewline).compactMap { line -> (String, Int)? in
            let p = line.split(whereSeparator: \.isWhitespace)
            guard p.count == 2, p[0].hasPrefix("package:"), p[1].hasPrefix("uid:"),
                  let uid = Int(p[1].dropFirst(4)) else { return nil }
            return (String(p[0].dropFirst(8)),uid)
        }
        let matches = pairs.filter { $0.0 == package }
        guard pairs.count == list.split(whereSeparator: \.isNewline).count,
              matches.count == 1, let id = matches.first?.1, (10000..<100000).contains(id),
              pairs.filter({ $0.1 == id }).count == 1 else { throw invalid }
        return id
    }
    static func parse(_ text: String, uid: Int) throws -> Snapshot {
        var inside = false, sectionCount = 0, history = false
        var key: String?, duration: Int64?, seen = Set<String>(), rows: [String:AndroidTraffic] = [:]
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line == "UID stats:" {
                sectionCount += 1; inside = true; history = false; key = nil; duration = nil; continue
            }
            if line == "UID tag stats:" { inside = false; continue }
            guard inside else { continue }
            if line == "History since boot:" { history = true; continue }
            guard history else { continue }
            if line.hasPrefix("ident=") {
                key = nil; duration = nil
                let tokens = line.split(whereSeparator: \.isWhitespace)
                guard tokens.count >= 4 else { throw invalid }
                let tail = Array(tokens.suffix(3))
                guard tail[0].hasPrefix("uid="), let id = Int(tail[0].dropFirst(4)),
                      tail[1].hasPrefix("set="), tail[2].hasPrefix("tag=") else { throw invalid }
                if id != uid { continue }
                guard ["set=DEFAULT","set=FOREGROUND"].contains(String(tail[1])),
                      ["tag=0x0","tag=0x00000000"].contains(String(tail[2])),
                      seen.insert(line).inserted else { throw invalid }
                key = line
            } else if let key {
                if line.hasPrefix("NetworkStatsHistory: bucketDuration=") {
                    guard duration == nil, let n = Int64(line.dropFirst("NetworkStatsHistory: bucketDuration=".count)), n > 0 else { throw invalid }
                    duration = n
                } else if line.hasPrefix("st=") {
                    guard let duration else { throw invalid }
                    var values: [String:Int64] = [:]
                    for word in line.split(whereSeparator: \.isWhitespace) {
                        let pair = word.split(separator:"=",omittingEmptySubsequences:false)
                        guard pair.count == 2, let value = Int64(pair[1]), value >= 0,
                              values.updateValue(value,forKey:String(pair[0])) == nil else { throw invalid }
                    }
                    guard let st = values["st"], let rb = values["rb"], let rp = values["rp"],
                          let tb = values["tb"], let tp = values["tp"] else { throw invalid }
                    let row = key + "|" + String(duration) + "|" + String(st)
                    guard rows.updateValue(.init(receivedBytes:rb,sentBytes:tb,receivedPackets:rp,sentPackets:tp),forKey:row) == nil,
                          rows.count <= 100000 else { throw invalid }
                } else if !line.isEmpty { throw invalid }
            }
        }
        guard sectionCount == 1, history, !rows.isEmpty else { throw invalid }
        return .init(rows: rows)
    }
    static func delta(_ before: Snapshot?, _ after: Snapshot?) -> AndroidTraffic? {
        guard let before, let after, !before.rows.isEmpty,
              Set(before.rows.keys).isSubset(of: Set(after.rows.keys)) else { return nil }
        var totals = [Int64](repeating:0,count:4)
        func values(_ t: AndroidTraffic) -> [Int64] { [t.receivedBytes,t.sentBytes,t.receivedPackets,t.sentPackets] }
        for (key,row) in after.rows {
            let new = values(row), old = before.rows[key].map(values) ?? [0,0,0,0]
            for i in 0..<4 {
                guard new[i] >= old[i] else { return nil }
                let (sum,overflow) = totals[i].addingReportingOverflow(new[i]-old[i])
                guard !overflow else { return nil }
                totals[i] = sum
            }
        }
        return .init(receivedBytes:totals[0],sentBytes:totals[1],receivedPackets:totals[2],sentPackets:totals[3])
    }
    static func snapshot(call: ([String]) throws -> String, uid: Int, package: String) -> Snapshot? {
        do {
            guard try self.uid(call(["shell","pm","list","packages","-U","--user","0"]),package:package) == uid,
                  try call(["shell","dumpsys","netstats","--poll"]).trimmingCharacters(in:.whitespacesAndNewlines) == "Forced poll" else { return nil }
            return try parse(call(["shell","dumpsys","netstats","--uid"]),uid:uid)
        } catch { return nil }
    }
}
