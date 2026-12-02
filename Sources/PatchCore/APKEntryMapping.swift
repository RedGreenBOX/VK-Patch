import Foundation
#if os(Windows)
import CPatchMapping
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#elseif canImport(Bionic)
import Bionic
#endif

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
        #elseif canImport(Glibc) || canImport(Darwin) || canImport(Bionic)
        var template = Array(FileManager.default.temporaryDirectory
            .appendingPathComponent("vkpatch-dex-XXXXXX").path.utf8CString)
        let fd = template.withUnsafeMutableBufferPointer { buffer -> Int32 in
            guard let name = buffer.baseAddress else { return -1 }
            return mkstemp(name)
        }
        guard fd >= 0 else { throw invalid }
        var unlinked = false
        defer {
            _ = close(fd)
            if !unlinked {
                // Retry cleanup on an early failure; no data was written
                // while the temporary entry remained visible.
                _ = template.withUnsafeBufferPointer { buffer -> Int32 in
                    guard let name = buffer.baseAddress else { return -1 }
                    return unlink(name)
                }
            }
        }
        guard fcntl(fd,F_SETFD,FD_CLOEXEC) != -1 else { throw invalid }
        let removed = template.withUnsafeBufferPointer { buffer -> Int32 in
            guard let name = buffer.baseAddress else { return -1 }
            return unlink(name)
        }
        guard removed == 0 else { throw invalid }
        unlinked = true
        let writer = FileHandle(fileDescriptor:fd,closeOnDealloc:false)
        var written = 0
        try write(Writer { bytes in
            guard bytes.count <= size - written else { throw invalid }
            try writer.write(contentsOf: bytes)
            written += bytes.count
        })
        guard written == size else { throw invalid }
        var info = stat()
        guard fstat(fd,&info) == 0,info.st_size == off_t(size) else { throw invalid }
        guard let address = mmap(nil,size,PROT_READ,MAP_PRIVATE,fd,0),
              address != UnsafeMutableRawPointer(bitPattern:-1) else { throw invalid }
        return Data(bytesNoCopy:address,count:size,deallocator:.custom { pointer,count in
            _ = munmap(pointer,count)
        })
        #else
        // Never silently allocate an entire large DEX when mapping is unavailable.
        throw invalid
        #endif
    }
}
