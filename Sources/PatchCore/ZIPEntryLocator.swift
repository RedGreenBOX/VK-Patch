import Foundation

/// Indexes requested ZIP32 entries in a single pass. Local headers and data
/// descriptors are still read and cross-checked before extracting each entry.
struct ZIPEntryLocator {
    struct Entry {
        let size: UInt64
        let compressed: UInt64
        let crc: UInt32
        let method: UInt16
        let offset: UInt64
    }

    private struct CentralRecord {
        let flags: UInt16
        let method: UInt16
        let crc: UInt32
        let compressed: UInt32
        let size: UInt32
        let disk: UInt16
        let external: UInt32
        let local: UInt64

        init(_ data: Data, at pos: Int) {
            flags = u16(data, pos + 8)
            method = u16(data, pos + 10)
            crc = u32(data, pos + 16)
            compressed = u32(data, pos + 20)
            size = u32(data, pos + 24)
            disk = u16(data, pos + 34)
            external = u32(data, pos + 38)
            local = UInt64(u32(data, pos + 42))
        }
    }

    private enum Match {
        case unique(CentralRecord)
        case duplicate
    }

    private let directoryOffset: UInt64
    private let records: [Data: Match]
    private let wrappedName: Data?

    /// Nil selects the sole APK in a .apk.zip wrapper. Named entries are
    /// matched by their literal UTF-8 bytes, including case and normalization.
    init(_ handle: FileHandle, names: [String]?) throws {
        let invalid = Self.invalid(names?.first)
        var requested = Set<Data>()
        for name in names ?? [] {
            let bytes = Data(name.utf8)
            guard !bytes.isEmpty, bytes.count <= 65_535, !name.hasSuffix("/"),
                  !name.contains("\0") else { throw Self.invalid(name) }
            requested.insert(bytes)
        }

        let length = try handle.seekToEnd()
        guard length >= 22 else { throw invalid }
        let tailCount = Int(min(length, 65_557)), tailStart = length - UInt64(tailCount)
        let tail = try Self.read(handle, at: tailStart, count: tailCount, invalid: invalid)
        guard let end = stride(from: tail.count - 22, through: 0, by: -1).first(where: {
            u32(tail, $0) == 0x06054b50 && $0 + 22 + Int(u16(tail, $0 + 20)) == tail.count
        }) else { throw invalid }
        let count = Int(u16(tail, end + 10))
        let directorySize = UInt64(u32(tail, end + 12))
        let directoryOffset = UInt64(u32(tail, end + 16))
        guard u16(tail, end + 4) == 0, u16(tail, end + 6) == 0,
              Int(u16(tail, end + 8)) == count, count > 0, count < 65_535,
              directorySize <= 64 * 1024 * 1024,
              directoryOffset + directorySize <= tailStart + UInt64(end) else { throw invalid }
        if names == nil && count != 1 {
            throw PatchError("Архив .apk.zip должен содержать один файл APK.")
        }

        let directory = try Self.read(handle, at: directoryOffset, count: Int(directorySize), invalid: invalid)
        let only = requested.count == 1 ? requested.first : nil
        let lengths = Set(requested.map(\.count))
        var records: [Data: Match] = [:]
        var wrappedName: Data?
        var pos = 0
        for _ in 0..<count {
            guard pos + 46 <= directory.count, u32(directory, pos) == 0x02014b50 else { throw invalid }
            let n = Int(u16(directory, pos + 28))
            let extra = Int(u16(directory, pos + 30)), comment = Int(u16(directory, pos + 32))
            let next = pos + 46 + n + extra + comment
            guard n > 0, next <= directory.count else { throw invalid }
            defer { pos = next }

            if names != nil && !lengths.contains(n) { continue }
            let rawName = directory[(pos + 46)..<(pos + 46 + n)]
            let key: Data
            if names == nil {
                // Older ZIP tools store names in local code pages. The name
                // is used only for validation; extraction has a fixed path.
                guard n > 4, String(decoding: rawName.suffix(4), as: UTF8.self).lowercased() == ".apk",
                      !rawName.contains(where: { $0 < 32 || $0 == 127 || $0 == 47 || $0 == 58 || $0 == 92 }) else { throw invalid }
                key = rawName.withUnsafeBytes { Data($0) }
                wrappedName = key
            } else if let only {
                guard rawName == only else { continue }
                key = only
            } else {
                guard let match = requested.firstIndex(of: rawName) else { continue }
                key = requested[match]
            }

            if records[key] == nil {
                records[key] = .unique(CentralRecord(directory, at: pos))
            } else {
                records[key] = .duplicate
            }
        }
        guard pos == directory.count else { throw invalid }
        self.directoryOffset = directoryOffset
        self.records = records
        self.wrappedName = wrappedName
    }

    func locate(_ handle: FileHandle, name: String?) throws -> Entry {
        let invalid = Self.invalid(name)
        guard let key = name.map({ Data($0.utf8) }) ?? wrappedName,
              case let .unique(record)? = records[key] else { throw invalid }
        let flags = record.flags, method = record.method, local = record.local
        let crc = record.crc, compressed = record.compressed, size = record.size
        guard record.disk == 0, flags & 0x2041 == 0, method == 0 || method == 8,
              compressed != UInt32.max, size != UInt32.max,
              ((record.external >> 16) & 0xf000) != 0xa000,
              local + 30 <= directoryOffset else { throw invalid }

        let header = try Self.read(handle, at: local, count: 30, invalid: invalid)
        let nameLength = Int(u16(header, 26)), extraLength = Int(u16(header, 28))
        let dataOffset = local + 30 + UInt64(nameLength) + UInt64(extraLength)
        guard u32(header, 0) == 0x04034b50, u16(header, 6) == flags,
              u16(header, 8) == method, nameLength == key.count,
              dataOffset <= directoryOffset, UInt64(compressed) <= directoryOffset - dataOffset,
              try Self.read(handle, at: local + 30, count: nameLength, invalid: invalid) == key else { throw invalid }
        let localCRC = u32(header, 14), localCompressed = u32(header, 18), localSize = u32(header, 22)
        if flags & 8 == 0 {
            guard localCRC == crc, localCompressed == compressed, localSize == size else { throw invalid }
        } else {
            // With a data descriptor, zero or matching values are valid.
            guard (localCRC == 0 || localCRC == crc),
                  (localCompressed == 0 || localCompressed == compressed),
                  (localSize == 0 || localSize == size) else { throw invalid }
            let descriptor = dataOffset + UInt64(compressed)
            guard directoryOffset - descriptor >= 12 else { throw invalid }
            let first = try Self.read(handle, at: descriptor, count: 12, invalid: invalid)
            if u32(first, 0) != crc || u32(first, 4) != compressed || u32(first, 8) != size {
                guard u32(first, 0) == 0x08074b50, directoryOffset - descriptor >= 16,
                      u32(first, 4) == crc, u32(first, 8) == compressed,
                      u32(try Self.read(handle, at: descriptor + 12, count: 4, invalid: invalid), 0) == size else { throw invalid }
            }
        }
        return Entry(size: UInt64(size), compressed: UInt64(compressed), crc: crc,
                     method: method, offset: dataOffset)
    }

    private static func invalid(_ name: String?) -> PatchError {
        PatchError("Повреждённая или неподдерживаемая запись ZIP: \(name ?? "единственный APK в корне архива").")
    }

    private static func read(_ handle: FileHandle, at offset: UInt64, count: Int, invalid: PatchError) throws -> Data {
        try handle.seek(toOffset: offset)
        let data = try handle.read(upToCount: count) ?? Data()
        guard data.count == count else { throw invalid }
        return data
    }
}

private func u16(_ data: Data, _ i: Int) -> UInt16 {
    UInt16(data[i]) | (UInt16(data[i + 1]) << 8)
}

private func u32(_ data: Data, _ i: Int) -> UInt32 {
    UInt32(u16(data, i)) | (UInt32(u16(data, i + 2)) << 16)
}
