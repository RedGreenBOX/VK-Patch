import Foundation

/// A one-shot, thread-safe cancellation token. Cancellation is cooperative:
/// in-flight subprocesses and scanners finish their current unit of work.
public final class PatchCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    public init() {}
    public func cancel() {
        lock.lock(); defer { lock.unlock() }
        cancelled = true
    }
    public var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }
    public func check() throws {
        if isCancelled { throw CancellationError() }
    }
}
