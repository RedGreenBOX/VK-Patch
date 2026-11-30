import Foundation
import Dispatch

public enum ScanConcurrency {
    public static func workers(requested: Int? = nil,
                               processors: Int = ProcessInfo.processInfo.activeProcessorCount,
                               memory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> Int {
        let gib = UInt64(1024 * 1024 * 1024)
        let limit = memory <= 8 * gib ? 4 : memory <= 16 * gib ? 8 : 12
        return max(1, min(max(1, processors), min(limit, requested ?? limit)))
    }
    private final class Slots<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [T?]
        init(_ count: Int) { values = Array(repeating: nil, count: count) }
        func set(_ value: T, at index: Int) {
            lock.lock(); defer { lock.unlock() }; values[index] = value
        }
        func ordered() -> [T] {
            lock.lock(); defer { lock.unlock() }; return values.compactMap { $0 }
        }
    }
    static func batches<T: Sendable, R: Sendable>(_ items: [T], workers: Int,
                                                  body: @Sendable (ArraySlice<T>) -> R) -> [R] {
        guard !items.isEmpty else { return [] }
        let count = min(max(1, workers), items.count)
        if count == 1 { return [body(items[...])] }
        let slots = Slots<R>(count)
        DispatchQueue.concurrentPerform(iterations: count) { index in
            let start = items.count * index / count
            let end = items.count * (index + 1) / count
            slots.set(body(items[start..<end]), at: index)
        }
        return slots.ordered()
    }
}
