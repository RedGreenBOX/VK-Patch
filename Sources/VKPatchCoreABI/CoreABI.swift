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
    return ownedCString(String(decoding: result, as: UTF8.self))
}

private func ownedCString(_ string: String) -> UnsafeMutablePointer<CChar> {
    let bytes = string.utf8CString
    let out = UnsafeMutablePointer<CChar>.allocate(capacity: bytes.count)
    bytes.withUnsafeBufferPointer { out.initialize(from: $0.baseAddress!, count: $0.count) }
    return out
}

private func androidFailure(_ code: String, _ detail: String) -> UnsafeMutablePointer<CChar> {
    let value: [String: Any] = ["version": CoreAPI.version, "ok": false,
        "error": detail, "code": code, "stage": "android-host"]
    let data = (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]))
        ?? Data("{\"version\":1,\"ok\":false,\"error\":\"Android host error\"}".utf8)
    return ownedCString(String(decoding: data, as: UTF8.self))
}

// Resolve the parent of a not-yet-created output separately. On mobile a
// cache path may use /data/data or /data/user/0 aliases. Never weaken the
// containment check to accommodate either spelling.
public enum AndroidHostPaths {
    public static func canonical(_ path: String, output: Bool = false) -> URL? {
        guard path.hasPrefix("/"), !path.contains("\0") else { return nil }
        let url = URL(fileURLWithPath: path).standardizedFileURL
        if output && !FileManager.default.fileExists(atPath: url.path) {
            let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
            return parent.appendingPathComponent(url.lastPathComponent).standardizedFileURL
        }
        return url.resolvingSymlinksInPath().standardizedFileURL
    }

    public static func privatePath(_ path: String, cache: URL, output: Bool = false) -> URL? {
        guard let url = canonical(path, output: output),
              url.path.hasPrefix(cache.path + "/") else { return nil }
        return url
    }
}

public enum AndroidHostRequest {
    public static func decode(_ data: Data) throws -> CoreAPI.Request {
        do { return try JSONDecoder().decode(CoreAPI.Request.self, from: data) }
        catch let failure as DecodingError {
            let path: [any CodingKey]
            switch failure {
            case .keyNotFound(let key, let context): path = context.codingPath + [key]
            case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
                path = context.codingPath
            @unknown default: path = []
            }
            throw PatchError("Некорректный JSON запроса Android: " + (path.isEmpty ? "корень" : path.map(\.stringValue).joined(separator: ".")))
        }
    }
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
          ["profiles", "identify", "preview", "selection", "cleanup", "androidRelease", "gpuCheck"].contains(parsed.operation) else { return nil }
    let directory = URL(fileURLWithPath: path, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
    if ["identify", "preview"].contains(parsed.operation) {
        guard let input = parsed.input, input.hasPrefix("/"), !input.contains("\0") else { return nil }
        let url = URL(fileURLWithPath: input).resolvingSymlinksInPath().standardizedFileURL
        guard url.path.hasPrefix(directory.path + "/") else { return nil }
    }
    let empty = Tools(apktool: "", zipalign: "", apksigner: "", keytool: "")
    let runtime = PatchRuntime(runner: DesktopCommandRunner(), zip: "", unzip: "",
        signingKey: { throw CocoaError(.featureUnsupported) },
        workspaceBase: directory.appendingPathComponent("core-workspaces", isDirectory: true),
        toolchain: ConfiguredToolchain(tools: empty), isToolAvailable: { _ in false })
    return execute(request, nil, nil, runtime: runtime)
}
public typealias CoreToolCallback = @convention(c) (UnsafePointer<CChar>?, UnsafeMutableRawPointer?) -> Int32

/// Context is retained by the caller until the synchronous execute returns.
private final class HostToolBridge: @unchecked Sendable {
    let callback: CoreToolCallback
    let context: UnsafeMutableRawPointer?
    private let lock = NSLock()
    init(_ callback: CoreToolCallback, _ context: UnsafeMutableRawPointer?) {
        self.callback = callback; self.context = context
    }
    func invoke(_ bytes: Data) -> Int32 {
        guard let json = String(data: bytes, encoding: .utf8) else { return -1 }
        lock.lock()
        defer { lock.unlock() }
        return json.withCString { callback($0, context) }
    }
}

private struct AndroidHostConfiguration: Decodable {
    let cacheDirectory: String
    let filesDirectory: String
    let available: Set<String>
}

@_cdecl("vkpatch_core_android_execute")
public func vkpatch_core_android_execute(_ request: UnsafePointer<CChar>?,
                                         _ configuration: UnsafePointer<CChar>?,
                                         _ toolCallback: CoreToolCallback?,
                                         _ progressCallback: CoreProgressCallback?,
                                         _ context: UnsafeMutableRawPointer?) -> UnsafeMutablePointer<CChar>? {
    guard let request, let json = String(validatingUTF8: request) else {
        return androidFailure("HOST_REQUEST_UTF8", "Не удалось прочитать запрос Android.")
    }
    guard let configuration, let configJSON = String(validatingUTF8: configuration),
          let config = try? JSONDecoder().decode(AndroidHostConfiguration.self, from: Data(configJSON.utf8)),
          let cache = AndroidHostPaths.canonical(config.cacheDirectory),
          let files = AndroidHostPaths.canonical(config.filesDirectory) else {
        return androidFailure("HOST_CONFIGURATION", "Некорректная конфигурация каталогов Android.")
    }
    guard let toolCallback else {
        return androidFailure("HOST_CALLBACK", "Не подключён обработчик мобильных инструментов.")
    }
    var parsed: CoreAPI.Request
    do { parsed = try AndroidHostRequest.decode(Data(json.utf8)) }
    catch { return androidFailure("HOST_REQUEST_JSON", error.localizedDescription) }
    guard parsed.version == CoreAPI.version,
          ["archiveCheck", "run", "validateRun", "tools", "diagnose"].contains(parsed.operation) else {
        return androidFailure("HOST_OPERATION", "Неподдерживаемая операция или версия ядра Android.")
    }
    let supported: Set<String> = ["apktool", "zipalign", "apksigner", "keytool", "zip", "unzip"]
    guard config.available.isSubset(of: supported) else {
        return androidFailure("HOST_TOOLS", "Конфигурация содержит неизвестные мобильные инструменты.")
    }
    let tools = Tools(apktool: "apktool", zipalign: "zipalign", apksigner: "apksigner", keytool: "keytool")
    if parsed.operation == "archiveCheck" {
        guard let input = parsed.input, let resolved = AndroidHostPaths.privatePath(input, cache: cache) else {
            return androidFailure("HOST_INPUT_PATH", "Исходный архив находится вне приватного кеша Android.")
        }
        parsed.input = resolved.path
    }
    if parsed.operation == "run" || parsed.operation == "validateRun" {
        guard var run = parsed.run else {
            return androidFailure("HOST_RUN_MISSING", "Отсутствуют параметры обработки APK.")
        }
        guard let input = AndroidHostPaths.privatePath(run.input, cache: cache) else {
            return androidFailure("HOST_INPUT_PATH", "Исходный APK находится вне приватного кеша Android.")
        }
        run.input = input.path
        if let output = run.output {
            guard let resolved = AndroidHostPaths.privatePath(output, cache: cache, output: true),
                  resolved.path != input.path else {
                return androidFailure("HOST_OUTPUT_PATH", "Выходной APK находится вне приватного кеша Android или совпадает с исходным.")
            }
            run.output = resolved.path
        }
        run.tools = tools
        parsed.run = run
        if parsed.operation == "validateRun" {
            return ownedCString("{\"version\":1,\"ok\":true,\"validated\":true}")
        }
    }
    let bridge = HostToolBridge(toolCallback, context)
    let available = config.available
    let runtime = PatchRuntime(runner: HostCommandRunner(available: available, invoke: { bridge.invoke($0) }),
        zip: "zip", unzip: "unzip",
        signingKey: { files.appendingPathComponent("signing/local-test.p12") },
        workspaceBase: cache.appendingPathComponent("core-workspaces", isDirectory: true),
        toolchain: ConfiguredToolchain(tools: tools), isToolAvailable: { available.contains($0) })
    guard let encoded = try? JSONEncoder().encode(parsed),
          let normalized = String(data: encoded, encoding: .utf8) else {
        return androidFailure("HOST_ENCODE", "Не удалось подготовить проверенный запрос Android.")
    }
    return normalized.withCString { execute($0, progressCallback, context, runtime: runtime) }
}
#endif
