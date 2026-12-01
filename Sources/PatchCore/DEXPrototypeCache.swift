import Foundation

/// Per-DEX bounded cache of immutable decoded prototype suffixes.
/// A full cache falls back to decoding, never reduces validation coverage.
struct DEXPrototypeCache {
    static let maxEntries = 8192
    static let maxBytes = 4*1024*1024
    private var values:[Int:String] = [:]
    private(set) var bytes = 0
    var count:Int { values.count }
    private let entryLimit:Int
    private let byteLimit:Int

    init(entryLimit:Int = Self.maxEntries,byteLimit:Int = Self.maxBytes) {
        self.entryLimit = max(0,min(entryLimit,Self.maxEntries))
        self.byteLimit = max(0,min(byteLimit,Self.maxBytes))
    }

    mutating func suffix(_ index:Int,decode:() throws -> String) rethrows -> String {
        if let value = values[index] { return value }
        let value = try decode()
        let cost = value.utf8.count
        if values.count < entryLimit,cost <= byteLimit-bytes {
            values[index] = value
            bytes += cost
        }
        return value
    }
}
