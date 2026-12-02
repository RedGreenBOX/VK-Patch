import Foundation
import CPatchMapping

public struct CleanupResult: Sendable {
    public var removed = 0
    public var failed = 0
    public init(removed: Int = 0, failed: Int = 0) { self.removed = removed; self.failed = failed }
}

/// A lease must keep the private workspace exclusively locked until cleanup.
public protocol PatchWorkspace: AnyObject {
    var root: URL { get }
    func processingRoot(caseSensitive: Bool, requiredBytes: UInt64) throws -> URL
    @discardableResult func cleanup() -> Bool
}

public protocol PatchWorkspaceProvider: Sendable {
    func create(base: URL) throws -> any PatchWorkspace
    func sweep(base: URL) -> CleanupResult
}

public struct DefaultWorkspaceProvider: PatchWorkspaceProvider {
    public init() {}
    public func create(base: URL) throws -> any PatchWorkspace { try Workspace(base: base) }
    public func sweep(base: URL) -> CleanupResult { Workspace.sweep(base: base) }
}

final class Workspace: PatchWorkspace {
    #if os(macOS) || os(Linux) || os(Android)
    let root: URL
    private let lockFD: Int32
    private var closed = false

    static func base() -> URL {
        FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("VKPatchStudio-workspaces", isDirectory: true)
    }

    private static func privateDirectory(_ url: URL) -> Bool {
        url.path.withCString { vkpatch_posix_private_directory($0) != 0 }
    }

    private static func prepare(_ base: URL) throws {
        if !FileManager.default.fileExists(atPath: base.path) {
            do {
                try FileManager.default.createDirectory(at: base, withIntermediateDirectories: false,
                    attributes: [.posixPermissions: 0o700])
            } catch {
                guard privateDirectory(base) else { throw error }
            }
        }
        guard privateDirectory(base) else { throw PatchError("Небезопасный рабочий каталог VK Patch Studio.") }
    }

    private static func acquire(_ url: URL) -> Int32? {
        let fd = url.path.withCString { vkpatch_posix_workspace_lock($0) }
        return fd >= 0 ? fd : nil
    }

    init(base: URL = Workspace.base()) throws {
        try Self.prepare(base)
        root = base.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700])
        guard let fd = Self.acquire(root.appendingPathComponent(".lock")) else {
            try? FileManager.default.removeItem(at: root)
            throw PatchError("Не удалось заблокировать временный каталог.")
        }
        lockFD = fd
    }

    func processingRoot(caseSensitive: Bool, requiredBytes: UInt64) throws -> URL {
        guard caseSensitive else { return root }
        if try CaseSensitiveWorkspace.probe(root) { return root }
        return try CaseSensitiveWorkspace.mount(in: root, requiredBytes: requiredBytes)
    }

    @discardableResult func cleanup() -> Bool {
        guard !closed else { return true }
        closed = true
        defer { vkpatch_posix_close(lockFD) }
        guard CaseSensitiveWorkspace.detachIfNeeded(in: root) else { return false }
        do { try FileManager.default.removeItem(at: root); return true }
        catch { return false }
    }

    deinit { cleanup() }

    static func sweep(base: URL = Workspace.base(), olderThan: TimeInterval = 3600, now: Date = Date()) -> CleanupResult {
        var result = CleanupResult()
        let fm = FileManager.default
        do {
            try prepare(base)
            for url in try fm.contentsOfDirectory(at: base, includingPropertiesForKeys: [.contentModificationDateKey]) {
                guard UUID(uuidString: url.lastPathComponent) != nil, privateDirectory(url),
                      let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      now.timeIntervalSince(date) >= max(1, olderThan),
                      let fd = acquire(url.appendingPathComponent(".lock")) else { continue }
                defer { vkpatch_posix_close(fd) }
                guard CaseSensitiveWorkspace.detachIfNeeded(in: url) else { result.failed += 1; continue }
                do { try fm.removeItem(at: url); result.removed += 1 }
                catch { result.failed += 1 }
            }
        } catch { result.failed += 1 }
        return result
    }
    #else
    // Fail closed until a host provides secure directory ownership and locking.
    let root: URL
    static func base() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("VKPatchStudio-workspaces", isDirectory: true)
    }
    init(base: URL = Workspace.base()) throws {
        root = base
        throw PatchError("Secure workspace provider unavailable on this platform")
    }
    func processingRoot(caseSensitive: Bool, requiredBytes: UInt64) throws -> URL {
        throw PatchError("Secure workspace provider unavailable on this platform")
    }
    @discardableResult func cleanup() -> Bool { false }
    static func sweep(base: URL = Workspace.base(), olderThan: TimeInterval = 3600, now: Date = Date()) -> CleanupResult {
        CleanupResult(failed: 1)
    }
    #endif

}
