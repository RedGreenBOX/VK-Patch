import Foundation
import CZlib
import CPatchMapping

/// Sequential bounded extraction shared by APK and APKS readers.
enum APKEntryStream {
    static let blockSize = 65_536

    /// One open file and one index for a sequential group of reads. Open on
    /// demand, since some optional scans may never need to read a partition.
    final class Reader {
        let archive: URL
        private let names: [String]?
        private var opened: Result<(FileHandle, ZIPEntryLocator), Error>?

        init(_ archive: URL, names: [String]?) {
            self.archive = archive
            self.names = names
        }

        deinit {
            if case let .success((handle, _))? = opened { try? handle.close() }
        }

        fileprivate func locate(_ name: String?) throws -> (FileHandle, ZIPEntryLocator.Entry) {
            let source = opened ?? Result {
                let handle = try FileHandle(forReadingFrom: archive)
                do { return (handle, try ZIPEntryLocator(handle, names: names)) }
                catch {
                    try? handle.close()
                    throw error
                }
            }
            opened = source
            let (handle, index) = try source.get()
            return (handle, try index.locate(handle, name: name))
        }

        func extract(name: String, limit: UInt64, exactSize: UInt64? = nil, write: (Data) throws -> Void) throws {
            try extractEntry(self, name: name, limit: limit, exactSize: exactSize, write: write)
        }

        /// Retain the requested prefix while checking the entire entry.
        func prefix(name: String, size: UInt64, count: Int, observe: (Data) throws -> Void = { _ in }) throws -> Data {
            guard count >= 0, count <= blockSize, UInt64(count) <= size else {
                throw PatchError("Недопустимый размер заголовка ZIP.")
            }
            var prefix = Data()
            prefix.reserveCapacity(count)
            try extract(name: name, limit: size, exactSize: size) { block in
                if prefix.count < count { prefix.append(block.prefix(count - prefix.count)) }
                try observe(block)
            }
            guard prefix.count == count else { throw PatchError("Неполный заголовок ZIP.") }
            return prefix
        }
    }

    static func consume(limit:UInt64,exactSize:UInt64? = nil,
                        read:()throws->Data?,write:(Data)throws->Void) throws {
        let invalid = PatchError("Размер распакованной записи не соответствует допустимому.")
        guard exactSize.map({ $0 <= limit }) ?? true else { throw invalid }
        var total:UInt64 = 0
        while let block = try read(),!block.isEmpty {
            let count = UInt64(block.count)
            guard count <= UInt64(blockSize),count <= limit-total else { throw invalid }
            try write(block)
            total += count
        }
        guard exactSize.map({ $0 == total }) ?? true else { throw invalid }
    }

    /// Retain a bounded prefix but verify every byte, including the tail.
    /// No partial result is returned on a size, deflate or CRC failure.
    static func prefix(_ archive:URL,name:String,size:UInt64,count:Int,
                       observe:(Data)throws->Void = { _ in }) throws -> Data {
        try Reader(archive, names: [name]).prefix(name: name, size: size, count: count, observe: observe)
    }

    /// Extract exactly one literal ZIP entry, never interpreting names as globs.
    /// No subprocess or temporary compressed copy is needed.
    static func extract(_ archive:URL,name:String,limit:UInt64,exactSize:UInt64? = nil,
                        write:(Data)throws->Void) throws {
        try Reader(archive, names: [name]).extract(name: name, limit: limit, exactSize: exactSize, write: write)
    }

    static func extractSingleAPK(_ archive: URL, prepare: (UInt64) throws -> Void, write: (Data) throws -> Void) throws {
        try extractEntry(Reader(archive, names: nil), name: nil, limit: 4 * 1024 * 1024 * 1024, prepare: prepare, write: write)
    }

    private static func extractEntry(_ source: Reader, name: String?, limit: UInt64, exactSize: UInt64? = nil,
                                     prepare: (UInt64) throws -> Void = { _ in }, write: (Data) throws -> Void) throws {
        let invalid = PatchError("Не удалось прочитать запись архива: \(name ?? "вложенный APK").")
        guard exactSize.map({ $0 <= limit }) ?? true else { throw invalid }
        let (reader, entry) = try source.locate(name)
        guard entry.size <= limit, exactSize.map({ $0 == entry.size }) ?? true else { throw invalid }
        try prepare(entry.size)
        try reader.seek(toOffset: entry.offset)
        var remaining = entry.compressed, total: UInt64 = 0
        var crc: UInt32 = 0
        let hardwareCRC = vkpatch_crc32_hardware_available() != 0
        func deliver(_ bytes: Data) throws {
            guard UInt64(bytes.count) <= entry.size - total else { throw invalid }
            crc = bytes.withUnsafeBytes { raw in
                let bytes = raw.bindMemory(to: UInt8.self)
                if hardwareCRC { return vkpatch_crc32_arm_update(crc, bytes.baseAddress, bytes.count) }
                return UInt32(truncatingIfNeeded: crc32(uLong(crc), bytes.baseAddress, uInt(bytes.count)))
            }
            total += UInt64(bytes.count)
            try write(bytes)
        }
        func next() throws -> Data {
            let count = Int(min(remaining, UInt64(blockSize)))
            guard count > 0 else { return Data() }
            let bytes = try reader.read(upToCount: count) ?? Data()
            guard bytes.count == count else { throw invalid }
            remaining -= UInt64(count)
            return bytes
        }
        if entry.method == 0 {
            guard entry.compressed == entry.size else { throw invalid }
            while remaining > 0 { try deliver(next()) }
        } else {
            var z = z_stream()
            guard inflateInit2_(&z, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw invalid }
            defer { inflateEnd(&z) }
            // Write directly to Data. Callers retaining blocks get normal
            // copy-on-write semantics, while streaming CRC needs no extra copy.
            var output = Data(count: blockSize)
            var ended = false
            while !ended {
                let input = try next()
                try input.withUnsafeBytes { raw in
                    z.next_in = UnsafeMutablePointer(mutating: raw.bindMemory(to: Bytef.self).baseAddress)
                    z.avail_in = uInt(raw.count)
                    defer { z.next_in = nil; z.avail_in = 0 }
                    repeat {
                        let before = z.avail_in
                        let result = output.withUnsafeMutableBytes { raw -> Int32 in
                            let buffer = raw.bindMemory(to: Bytef.self)
                            z.next_out = buffer.baseAddress
                            z.avail_out = uInt(buffer.count)
                            let code = inflate(&z, Z_NO_FLUSH)
                            z.next_out = nil
                            return code
                        }
                        let count = blockSize - Int(z.avail_out)
                        if count > 0 { try deliver(count == blockSize ? output : output.prefix(count)) }
                        if result == Z_STREAM_END {
                            guard z.avail_in == 0, remaining == 0 else { throw invalid }
                            ended = true
                            break
                        }
                        // A full output buffer may need another call even with
                        // no input left. Z_BUF_ERROR with no input is harmless
                        // only when there is another compressed block to read.
                        if result == Z_BUF_ERROR, z.avail_in == 0, remaining > 0, count == 0 { break }
                        guard result == Z_OK, count > 0 || before != z.avail_in else { throw invalid }
                    } while z.avail_in > 0 || z.avail_out == 0 || remaining == 0
                }
            }
        }
        guard total == entry.size, UInt32(truncatingIfNeeded: crc) == entry.crc else { throw invalid }
    }
}
