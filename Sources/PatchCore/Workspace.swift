import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#elseif canImport(Bionic)
import Bionic
#endif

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
    #if canImport(Glibc) || canImport(Darwin) || canImport(Bionic)
    let root: URL
    private let lockFD: Int32
    private var closed = false

    static func base() -> URL {
        FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("VKPatchStudio-workspaces", isDirectory: true)
    }

    private static func privateDirectory(_ url: URL) -> Bool {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return false }
        return (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) &&
            info.st_uid == geteuid() && (info.st_mode & 0o077) == 0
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
        let fd = open(url.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
        guard fd >= 0 else { return nil }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              info.st_uid == geteuid(), info.st_nlink == 1, flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            _ = close(fd); return nil
        }
        return fd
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
        defer { _ = close(lockFD) }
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
                defer { _ = close(fd) }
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
