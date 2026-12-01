import Foundation

/// Bounded DEX try_item and encoded_catch_handler_list decoder. Normalize
/// protected ranges and handler destinations to instruction indices.
enum MAXExceptionDEX {
    struct Handler: Equatable {
        let type: String?
        let target: Int
    }
    struct Region: Equatable {
        let start: Int
        let end: Int
        let handlers: [Handler]
    }
    private static let invalid = PatchError("MAX: некорректная таблица исключений DEX.")

    // bytes starts at the aligned first try_item (after code/padding).
    // Only the parsed prefix belongs to this code_item.
    static func parse(_ bytes: [UInt8], body: MAXPartialDEX.Body,
                      resolveType: (Int) throws -> String) throws -> [Region] {
        let tries = body.tries
        if tries == 0 { return [] }
        guard (1...8).contains(tries), bytes.count <= 4096,
              bytes.count > 8 * tries,
              body.offsets.count == body.ops.count,
              Set(body.offsets).count == body.offsets.count else { throw invalid }
        let indices = Dictionary(uniqueKeysWithValues: body.offsets.enumerated().map { ($0.element, $0.offset) })
        func instruction(_ offset: Int, end: Bool = false) throws -> Int {
            if end && offset == body.units { return body.ops.count }
            guard let i = indices[offset], end || !body.payloadIndices.contains(i) else { throw invalid }
            return i
        }
        func u16(_ i: Int) -> Int { Int(bytes[i]) | (Int(bytes[i+1]) << 8) }
        func u32(_ i: Int) -> Int { u16(i) | (u16(i+2) << 16) }
        let base = 8 * tries
        var pos = base
        func leb(signed: Bool = false) throws -> Int {
            var value: Int64 = 0
            for shift in stride(from: 0, through: 28, by: 7) {
                guard pos < bytes.count else { throw invalid }
                let byte = Int64(bytes[pos]); pos += 1
                value |= (byte & 127) << shift
                if byte & 128 == 0 {
                    if signed && byte & 64 != 0 { value |= (-1 as Int64) << (shift+7) }
                    if signed {
                        guard value >= Int64(Int32.min), value <= Int64(Int32.max) else { throw invalid }
                    } else {
                        guard value >= 0, value <= Int64(UInt32.max) else { throw invalid }
                    }
                    return Int(value)
                }
            }
            throw invalid
        }
        let count = try leb()
        guard (1...32).contains(count) else { throw invalid }
        var lists: [Int: [Handler]] = [:]
        for _ in 0..<count {
            let offset = pos - base
            let signedCount = try leb(signed: true)
            guard (-32...32).contains(signedCount) else { throw invalid }
            var handlers: [Handler] = [], seen = Set<String>()
            for _ in 0..<abs(signedCount) {
                let type = try resolveType(leb())
                guard type.hasPrefix("L"), type.hasSuffix(";"), seen.insert(type).inserted else { throw invalid }
                handlers.append(.init(type: type, target: try instruction(leb())))
            }
            if signedCount <= 0 {
                handlers.append(.init(type: nil, target: try instruction(leb())))
            }
            lists[offset] = handlers
        }
        var result: [Region] = [], previousEnd = 0
        for i in 0..<tries {
            let start = u32(8*i), length = u16(8*i+4), handler = u16(8*i+6)
            guard length > 0, start >= previousEnd, start < body.units,
                  length <= body.units - start, let handlers = lists[handler] else { throw invalid }
            let end = start + length
            result.append(.init(start: try instruction(start), end: try instruction(end, end: true), handlers: handlers))
            previousEnd = end
        }
        return result
    }
}
