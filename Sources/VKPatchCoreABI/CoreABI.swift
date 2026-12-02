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
    execute(request, callback, context, runtime: .desktop)
}

private func execute(_ request: UnsafePointer<CChar>?, _ callback: CoreProgressCallback?,
                     _ context: UnsafeMutableRawPointer?, runtime: PatchRuntime) -> UnsafeMutablePointer<CChar>? {
    guard let request, let json = String(validatingUTF8: request) else { return nil }
    let bridge = CallbackBridge(callback, context)
    let result = CoreAPI.executeJSON(Data(json.utf8), runtime: runtime) { bridge.emit($0) }
    guard let string = String(data: result, encoding: .utf8) else { return nil }
    let bytes = string.utf8CString
    let out = UnsafeMutablePointer<CChar>.allocate(capacity: bytes.count)
    bytes.withUnsafeBufferPointer { out.initialize(from: $0.baseAddress!, count: $0.count) }
    return out
}

@_cdecl("vkpatch_core_free")
public func vkpatch_core_free(_ value: UnsafeMutablePointer<CChar>?) { value?.deallocate() }

/* One token per operation. Caller must keep it alive until execution returns. */
@_cdecl("vkpatch_core_cancel_token_create")
public func vkpatch_core_cancel_token_create() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(PatchCancellation()).toOpaque()
}

@_cdecl("vkpatch_core_cancel_token_cancel")
public func vkpatch_core_cancel_token_cancel(_ handle: UnsafeMutableRawPointer?) {
    guard let handle else { return }
    Unmanaged<PatchCancellation>.fromOpaque(handle).takeUnretainedValue().cancel()
}

@_cdecl("vkpatch_core_cancel_token_free")
public func vkpatch_core_cancel_token_free(_ handle: UnsafeMutableRawPointer?) {
    guard let handle else { return }
    Unmanaged<PatchCancellation>.fromOpaque(handle).release()
}

@_cdecl("vkpatch_core_execute_cancellable")
public func vkpatch_core_execute_cancellable(_ request: UnsafePointer<CChar>?,
                                             _ callback: CoreProgressCallback?,
                                             _ context: UnsafeMutableRawPointer?,
                                             _ handle: UnsafeMutableRawPointer?) -> UnsafeMutablePointer<CChar>? {
    guard let handle else { return nil }
    let token = Unmanaged<PatchCancellation>.fromOpaque(handle).takeUnretainedValue()
    return execute(request, callback, context, runtime: PatchRuntime.desktop.withCancellation(token))
}

#if os(Android)
/// Mobile inspection, selection and private stale-workspace maintenance entry point. The caller supplies its private cache directory;
/// never fall back to a desktop temp directory or execute external tools.
@_cdecl("vkpatch_core_android_read")
public func vkpatch_core_android_read(_ request: UnsafePointer<CChar>?,
                                      _ cacheDirectory: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>? {
    guard let request, let json = String(validatingUTF8: request),
          let cacheDirectory, let path = String(validatingUTF8: cacheDirectory),
          path.hasPrefix("/"), !path.isEmpty,
          let parsed = try? JSONDecoder().decode(CoreAPI.Request.self, from: Data(json.utf8)),
          ["profiles", "identify", "preview", "selection", "cleanup"].contains(parsed.operation) else { return nil }
    let directory = URL(fileURLWithPath: path, isDirectory: true)
    let empty = Tools(apktool: "", zipalign: "", apksigner: "", keytool: "")
    let runtime = PatchRuntime(runner: DesktopCommandRunner(), zip: "", unzip: "",
        signingKey: { throw CocoaError(.featureUnsupported) },
        workspaceBase: directory.appendingPathComponent("core-workspaces", isDirectory: true),
        toolchain: ConfiguredToolchain(tools: empty), isToolAvailable: { _ in false })
    return execute(request, nil, nil, runtime: runtime)
}
#endif
