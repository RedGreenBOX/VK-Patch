import Foundation

/// Bounded central-directory lookup for ZIP32. Local-header fields and exact
/// name bytes must agree with the central record before reading any payload.
enum ZIPEntryLocator {
    struct Entry {
        let size: UInt64
        let compressed: UInt64
        let crc: UInt32
        let method: UInt16
        let offset: UInt64
    }

    /// A nil name selects the sole APK in a .apk.zip wrapper.
    static func locate(_ handle: FileHandle, name: String?) throws -> Entry {
        let invalid = PatchError("Повреждённая или неподдерживаемая запись ZIP: \(name ?? "единственный APK в корне архива").")
        let requested = name.map { Data($0.utf8) }
        if let name, let requested {
            guard !requested.isEmpty, requested.count <= 65_535, !name.hasSuffix("/"),
                  !name.contains("\0") else { throw invalid }
        }
        func read(_ offset: UInt64, _ count: Int) throws -> Data {
            try handle.seek(toOffset: offset)
            let data = try handle.read(upToCount: count) ?? Data()
            guard data.count == count else { throw invalid }
            return data
        }
        func u16(_ data: Data, _ i: Int) -> UInt16 {
            UInt16(data[i]) | (UInt16(data[i+1]) << 8)
        }
        func u32(_ data: Data, _ i: Int) -> UInt32 {
            UInt32(u16(data,i)) | (UInt32(u16(data,i+2)) << 16)
        }
        let length = try handle.seekToEnd()
        guard length >= 22 else { throw invalid }
        let tailCount = Int(min(length,65_557)), tailStart = length - UInt64(tailCount)
        let tail = try read(tailStart,tailCount)
        guard let end = stride(from:tail.count-22,through:0,by:-1).first(where:{
            u32(tail,$0) == 0x06054b50 && $0+22+Int(u16(tail,$0+20)) == tail.count
        }) else { throw invalid }
        let count = Int(u16(tail,end+10))
        let directorySize = UInt64(u32(tail,end+12)), directoryOffset = UInt64(u32(tail,end+16))
        guard u16(tail,end+4) == 0, u16(tail,end+6) == 0,
              Int(u16(tail,end+8)) == count, count > 0, count < 65_535,
              directorySize <= 64*1024*1024,
              directoryOffset+directorySize <= tailStart+UInt64(end) else { throw invalid }
        if name == nil, count != 1 { throw PatchError("Архив .apk.zip должен содержать один файл APK.") }
        let directory = try read(directoryOffset,Int(directorySize))
        var result: Entry?, pos = 0
        for _ in 0..<count {
            guard pos+46 <= directory.count, u32(directory,pos) == 0x02014b50 else { throw invalid }
            let n = Int(u16(directory,pos+28)), extra = Int(u16(directory,pos+30)), comment = Int(u16(directory,pos+32))
            let next = pos+46+n+extra+comment
            guard n > 0, next <= directory.count else { throw invalid }
            defer { pos = next }
            let rawName = directory[(pos+46)..<(pos+46+n)]
            if let requested {
                guard rawName.elementsEqual(requested) else { continue }
            } else {
                // Older ZIP tools store names in local code pages. The name
                // is used only for validation; extraction has a fixed path.
                guard n > 4, String(decoding: rawName.suffix(4), as: UTF8.self).lowercased() == ".apk",
                      !rawName.contains(where: { $0 < 32 || $0 == 127 || $0 == 47 || $0 == 58 || $0 == 92 }) else { throw invalid }
            }
            let flags = u16(directory,pos+8), method = u16(directory,pos+10)
            let crc = u32(directory,pos+16), compressed = u32(directory,pos+20), size = u32(directory,pos+24)
            let local = UInt64(u32(directory,pos+42))
            let external = u32(directory,pos+38)
            guard result == nil, u16(directory,pos+34) == 0,
                  flags & 0x2041 == 0, method == 0 || method == 8,
                  compressed != UInt32.max, size != UInt32.max,
                  ((external >> 16) & 0xf000) != 0xa000,
                  local+30 <= directoryOffset else { throw invalid }
            let header = try read(local,30)
            let nameLength = Int(u16(header,26)), extraLength = Int(u16(header,28))
            let dataOffset = local+30+UInt64(nameLength)+UInt64(extraLength)
            guard u32(header,0) == 0x04034b50, u16(header,6) == flags,
                  u16(header,8) == method, nameLength == n,
                  dataOffset <= directoryOffset, UInt64(compressed) <= directoryOffset-dataOffset,
                  try read(local+30,nameLength).elementsEqual(rawName) else { throw invalid }
            let localCRC = u32(header,14), localCompressed = u32(header,18), localSize = u32(header,22)
            if flags & 8 == 0 {
                guard localCRC == crc, localCompressed == compressed, localSize == size else { throw invalid }
            } else {
                // With a data descriptor, zero or matching values are valid.
                guard (localCRC == 0 || localCRC == crc),
                      (localCompressed == 0 || localCompressed == compressed),
                      (localSize == 0 || localSize == size) else { throw invalid }
                let descriptor = dataOffset+UInt64(compressed)
                guard directoryOffset-descriptor >= 12 else { throw invalid }
                let first = try read(descriptor,12)
                if u32(first,0) == crc && u32(first,4) == compressed && u32(first,8) == size {
                    // Descriptor without optional signature.
                } else {
                    guard u32(first,0) == 0x08074b50, directoryOffset-descriptor >= 16,
                          u32(first,4) == crc, u32(first,8) == compressed,
                          u32(try read(descriptor+12,4),0) == size else { throw invalid }
                }
            }
            result = Entry(size:UInt64(size),compressed:UInt64(compressed),crc:crc,method:method,offset:dataOffset)
        }
        guard pos == directory.count, let result else { throw invalid }
        return result
    }
}
