import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

/// File-backed, read-only mapping for one bounded decompressed DEX.
/// The temporary file is unlinked before any APK bytes are written.
/// Its descriptor and pages are released independently, including on errors.
enum APKEntryMapping {
    static let threshold = 8*1024*1024

    static func usesFileBacking(size:UInt64) -> Bool {
        size >= UInt64(threshold)
    }

    static func materialize(size:Int,limit:Int,write:(FileHandle)throws->Void) throws -> Data {
        let invalid = PatchError("Не удалось создать отображаемый буфер DEX.")
        guard size > 0,limit >= size else { throw invalid }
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
        try write(writer)
        var info = stat()
        guard fstat(fd,&info) == 0,info.st_size == off_t(size) else { throw invalid }
        guard let address = mmap(nil,size,PROT_READ,MAP_PRIVATE,fd,0),
              address != UnsafeMutableRawPointer(bitPattern:-1) else { throw invalid }
        return Data(bytesNoCopy:address,count:size,deallocator:.custom { pointer,count in
            _ = munmap(pointer,count)
        })
    }
}
