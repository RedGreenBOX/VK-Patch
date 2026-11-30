import Foundation

/// A snapshot of attributable live socket rows, not a count of connections
/// opened during the observation. No endpoint, inode or UID is exported.
public struct AndroidSocketCounts: Codable, Sendable, Equatable {
    public let tcpEstablished: Int
    public let tcpListening: Int
    public let tcpOther: Int
    public let udpConnected: Int
    public let udpUnconnected: Int
    public var total: Int { tcpEstablished + tcpListening + tcpOther + udpConnected + udpUnconnected }
}

enum AndroidSocketStats {
    private static let invalid = PatchError("Таблица сокетов недоступна или имеет неподдерживаемый формат.")
    enum Table: String, CaseIterable {
        case tcp, tcp6, udp, udp6
        var isTCP: Bool { self == .tcp || self == .tcp6 }
        var width: Int { self == .tcp6 || self == .udp6 ? 32 : 8 }
    }
    private struct Row {
        let inode: UInt64
        let state: UInt8
        let connected: Bool
    }

    private static func hex(_ text: Substring, width: Int) -> Bool {
        text.utf8.count == width && text.utf8.allSatisfy {
            (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
        }
    }

    private static func endpoint(_ text: Substring, width: Int) throws -> Bool {
        let parts = text.split(separator:":",omittingEmptySubsequences:false)
        guard parts.count == 2, hex(parts[0],width:width), hex(parts[1],width:4),
              let port = UInt16(parts[1],radix:16) else { throw invalid }
        return port != 0 && parts[0].utf8.contains { $0 != 48 }
    }

    private static func rows(_ text: String, table: Table, uid: Int) throws -> [Row] {
        let lines = text.split(whereSeparator:\.isNewline).filter { !$0.trimmingCharacters(in:.whitespaces).isEmpty }
        guard !lines.isEmpty, lines.count <= 100_001 else { throw invalid }
        let header = lines[0].split(whereSeparator:\.isWhitespace).map(String.init)
        guard header.count >= 12, header[0] == "sl", header[1] == "local_address",
              ["rem_address","remote_address"].contains(header[2]), header[3] == "st",
              Array(header[4...11]) == ["tx_queue","rx_queue","tr","tm->when","retrnsmt","uid","timeout","inode"] else { throw invalid }
        var result: [Row] = [], seen = Set<UInt64>()
        for line in lines.dropFirst() {
            let p = line.split(whereSeparator:\.isWhitespace)
            guard p.count >= 10, p[0].hasSuffix(":"), Int(p[0].dropLast()) != nil,
                  hex(p[3],width:2), let state = UInt8(p[3],radix:16),
                  let owner = Int(p[7]), owner >= 0, let inode = UInt64(p[9]) else { throw invalid }
            _ = try endpoint(p[1],width:table.width)
            let connected = try endpoint(p[2],width:table.width)
            // TIME_WAIT and some embryonic sockets have no live inode.
            // Never attribute them to the application merely by address.
            guard owner == uid, inode != 0 else { continue }
            guard (1...12).contains(state), seen.insert(inode).inserted else { throw invalid }
            result.append(.init(inode:inode,state:state,connected:connected))
        }
        return result
    }

    static func parse(_ tables: [Table:String], uid: Int) throws -> AndroidSocketCounts {
        guard (10000..<100000).contains(uid), tables.count == Table.allCases.count else { throw invalid }
        var established = 0, listening = 0, other = 0, udpConnected = 0, udpUnconnected = 0
        var inodes = Set<UInt64>()
        for table in Table.allCases {
            guard let text = tables[table] else { throw invalid }
            for row in try rows(text,table:table,uid:uid) {
                guard inodes.insert(row.inode).inserted else { throw invalid }
                if table.isTCP {
                    switch row.state {
                    case 1: established += 1
                    case 10: listening += 1
                    default: other += 1
                    }
                } else if row.connected { udpConnected += 1 }
                else { udpUnconnected += 1 }
            }
        }
        return .init(tcpEstablished:established,tcpListening:listening,tcpOther:other,
                     udpConnected:udpConnected,udpUnconnected:udpUnconnected)
    }

    static func snapshot(call: ([String]) throws -> String, uid: Int, package: String) -> AndroidSocketCounts? {
        do {
            // Validate UID ownership both before and after the four reads.
            // No root, run-as, permission modification, packet capture or
            // fallback to unattributed global socket counts.
            func currentUID() throws -> Int {
                try AndroidNetworkStats.uid(call(["shell","pm","list","packages","-U","--user","0"]),package:package)
            }
            guard try currentUID() == uid else { return nil }
            var tables: [Table:String] = [:]
            for table in Table.allCases {
                tables[table] = try call(["shell","cat","/proc/net/" + table.rawValue])
            }
            guard try currentUID() == uid else { return nil }
            return try parse(tables,uid:uid)
        } catch { return nil }
    }
}
