import Foundation
import CPatchMapping

/// Bounded streaming SHA-256 for all hosts, including Android and Windows.
/// Used for APK approval and native-library integrity; no desktop executable.
struct FileSHA256 {
    static var backend: String { vkpatch_sha256_hardware_available() != 0 ? "ARM SHA-256" : "portable SHA-256" }
    private var context = vkpatch_sha256_context()
    init() { vkpatch_sha256_init(&context) }

    mutating func update(_ data: Data) {
        data.withUnsafeBytes { bytes in
            vkpatch_sha256_update(&context, bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count)
        }
    }

    mutating func finish() -> String {
        var digest = [UInt8](repeating: 0, count: 32)
        digest.withUnsafeMutableBufferPointer { out in
            vkpatch_sha256_final(&context, out.baseAddress)
        }
        let hex = Array("0123456789abcdef".utf8)
        return String(decoding: digest.flatMap { [hex[Int($0 >> 4)], hex[Int($0 & 15)]] }, as: UTF8.self)
    }

    static func digest(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = Self()
        while let block = try handle.read(upToCount: 256 * 1024), !block.isEmpty {
            hash.update(block)
        }
        return hash.finish()
    }
}
