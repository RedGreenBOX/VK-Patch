import Foundation
import PatchCore

public typealias CoreProgressCallback = @convention(c) (UnsafePointer<CChar>?, UnsafeMutableRawPointer?) -> Void

// The caller owns the callback context for the duration of this synchronous call.
// Serialize callback delivery; the frontend must marshal to its own UI thread.
private final class CallbackBridge: @unchecked Sendable {
    let callback: CoreProgressCallback?
    let context: UnsafeMutableRawPointer?
    private let lock = NSLock()
    init(_ callback: CoreProgressCallback?, _ context: UnsafeMutableRawPointer?) {
        self.callback = callback; self.context = context
    }
    func emit(_ progress: CoreAPI.Progress) {
        guard let callback, let data = try? JSONEncoder().encode(progress),
              let json = String(data: data, encoding: .utf8) else { return }
        lock.lock()
        defer { lock.unlock() }
        json.withCString { callback($0, context) }
    }
}

@_cdecl("vkpatch_core_api_version")
public func vkpatch_core_api_version() -> Int32 { Int32(CoreAPI.version) }

@_cdecl("vkpatch_core_execute")
public func vkpatch_core_execute(_ request: UnsafePointer<CChar>?, _ callback: CoreProgressCallback?,
                                 _ context: UnsafeMutableRawPointer?) -> UnsafeMutablePointer<CChar>? {
    guard let request, let json = String(validatingUTF8: request) else { return nil }
    let bridge = CallbackBridge(callback, context)
    let result = CoreAPI.executeJSON(Data(json.utf8)) { bridge.emit($0) }
    guard let string = String(data: result, encoding: .utf8) else { return nil }
    let bytes = string.utf8CString
    let out = UnsafeMutablePointer<CChar>.allocate(capacity: bytes.count)
    bytes.withUnsafeBufferPointer { out.initialize(from: $0.baseAddress!, count: $0.count) }
    return out
}

@_cdecl("vkpatch_core_free")
public func vkpatch_core_free(_ value: UnsafeMutablePointer<CChar>?) { value?.deallocate() }
