import Foundation
import Dispatch
#if os(macOS)
import Darwin
#endif

public enum ScanConcurrency {
    public static func workers(requested: Int? = nil,
                               processors: Int = ProcessInfo.processInfo.activeProcessorCount,
                               memory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> Int {
        let gib = UInt64(1024 * 1024 * 1024)
        let limit = memory <= 8 * gib ? 4 : memory <= 16 * gib ? 8 : 12
        return max(1, min(max(1, processors), min(limit, requested ?? limit)))
    }
    /// Conservative estimate of reclaimable system memory; nil keeps the
    /// existing physical-memory limit if the platform cannot supply a sample.
    static func availableMemory() -> UInt64? {
        #if os(macOS)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let status = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        return (UInt64(stats.free_count) + UInt64(stats.inactive_count)) * UInt64(getpagesize())
        #elseif os(Linux) || os(Android)
        guard let info = try? String(contentsOfFile: "/proc/meminfo", encoding: .utf8),
              let line = info.split(separator: "\n").first(where: { $0.hasPrefix("MemAvailable:") }),
              let kib = line.split(whereSeparator: \.isWhitespace).dropFirst().first.flatMap({ UInt64($0) }),
              kib <= UInt64.max / 1024 else { return nil }
        return kib * 1024
        #else
        return nil
        #endif
    }

    /// The requested number remains an upper bound. Large files and low
    /// headroom reduce concurrency; this is a heuristic, not a memory guarantee.
    static func adaptiveWorkers(limit: Int, largestBytes: UInt64, available: UInt64?, expansion: UInt64 = 12) -> Int {
        let mib: UInt64 = 1_048_576
        let cap = max(1, min(12, limit))
        guard let available else { return cap }
        let bytes = min(largestBytes, 8 * 1024 * mib)
        let estimate = max(32 * mib, bytes * min(64, max(1, expansion)))
        let reserve = min(available / 2, 1024 * mib)
        let budget = min((available - reserve) / 2, available / 4)
        return max(1, min(cap, Int(min(UInt64(cap), budget / estimate))))
    }

    /// Contiguous weighted slices retain deterministic result order while
    /// avoiding equal-count partitions dominated by a few large files.
    static func ranges(count: Int, workers: Int, weights: [UInt64]? = nil) -> [Range<Int>] {
        guard count > 0 else { return [] }
        let groups = min(max(1, workers), count)
        guard let weights, weights.count == count else {
            return (0..<groups).map { ($0 * count / groups)..<(($0 + 1) * count / groups) }
        }
        let bounded = weights.map { min(max(1, $0), 256 * 1_048_576) }
        var remaining = bounded.reduce(UInt64(0), +)
        var start = 0
        var result: [Range<Int>] = []
        result.reserveCapacity(groups)
        for group in 0..<groups {
            let left = groups - group
            if left == 1 { result.append(start..<count); break }
            let target = remaining / UInt64(left)
            var end = start + 1, cost = bounded[start]
            while end < count - (left - 1), cost < target {
                let next = bounded[end]
                if next > target - cost && target - cost < next - (target - cost) { break }
                cost += next
                end += 1
            }
            result.append(start..<end)
            remaining -= cost
            start = end
        }
        return result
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
    static func batches<T: Sendable, R: Sendable>(_ items: [T], workers: Int, weights: [UInt64]? = nil,
                                                  body: @Sendable (ArraySlice<T>) -> R) -> [R] {
        guard !items.isEmpty else { return [] }
        let partitions = ranges(count: items.count, workers: workers, weights: weights)
        if partitions.count == 1 { return [body(items[...])] }
        let slots = Slots<R>(partitions.count)
        DispatchQueue.concurrentPerform(iterations: partitions.count) { index in
            slots.set(body(items[partitions[index]]), at: index)
        }
        return slots.ordered()
    }
}
