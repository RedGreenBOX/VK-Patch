import Foundation
import CPatchMapping

/// File-backed, read-only mapping for one bounded decompressed DEX.
/// POSIX uses an unlinked file; Windows uses an exclusive delete-on-close file.
/// The file and mapped pages are released independently, including on errors.
enum APKEntryMapping {
    static let threshold = 8*1024*1024

    static func usesFileBacking(size:UInt64) -> Bool {
        size >= UInt64(threshold)
    }

    /// Keep the DEX parser independent of FileHandle and native handle types.
    struct Writer {
        private let append: (Data) throws -> Void
        init(_ append: @escaping (Data) throws -> Void) { self.append = append }
        func write<T: DataProtocol>(contentsOf bytes: T) throws {
            // Data's value semantics avoid a copy for ordinary streamed blocks.
            try append(Data(bytes))
        }
    }

    static func materialize(size:Int,limit:Int,write:(Writer)throws->Void) throws -> Data {
        let invalid = PatchError("Не удалось создать отображаемый буфер DEX.")
        guard size > 0,limit >= size else { throw invalid }
        #if os(Windows)
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("vkpatch-dex-" + UUID().uuidString).path
        let wide = Array(path.utf16) + [0]
        guard let file = wide.withUnsafeBufferPointer({ vkpatch_mapping_create($0.baseAddress) }) else {
            throw invalid
        }
        defer { vkpatch_mapping_close(file) }
        var written = 0
        try write(Writer { bytes in
            guard bytes.count <= size - written else { throw invalid }
            if !bytes.isEmpty {
                let success = bytes.withUnsafeBytes { raw in
                    vkpatch_mapping_write(file, raw.baseAddress, raw.count)
                }
                guard success != 0 else { throw invalid }
            }
            written += bytes.count
        })
        guard written == size, let address = vkpatch_mapping_view(file, UInt64(size)) else { throw invalid }
        return Data(bytesNoCopy:address,count:size,deallocator:.custom { pointer,_ in
            vkpatch_mapping_unmap(pointer)
        })
        #elseif os(macOS) || os(Linux) || os(Android)
        var template = Array(FileManager.default.temporaryDirectory
            .appendingPathComponent("vkpatch-dex-XXXXXX").path.utf8CString)
        let fd = template.withUnsafeMutableBufferPointer {
            vkpatch_posix_mapping_create($0.baseAddress)
        }
        guard fd >= 0 else { throw invalid }
        defer { vkpatch_posix_close(fd) }
        var written = 0
        try write(Writer { bytes in
            guard bytes.count <= size - written else { throw invalid }
            if !bytes.isEmpty {
                let success = bytes.withUnsafeBytes { raw in
                    vkpatch_posix_mapping_write(fd, raw.baseAddress, raw.count)
                }
                guard success != 0 else { throw invalid }
            }
            written += bytes.count
        })
        guard written == size, let address = vkpatch_posix_mapping_view(fd, size) else { throw invalid }
        return Data(bytesNoCopy:address,count:size,deallocator:.custom { pointer,count in
            vkpatch_posix_mapping_unmap(pointer,count)
        })
        #else
        // Never silently allocate an entire large DEX when mapping is unavailable.
        throw invalid
        #endif
    }
}
