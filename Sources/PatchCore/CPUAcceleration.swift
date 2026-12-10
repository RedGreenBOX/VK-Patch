import Foundation
import CPatchMapping

enum CPUAcceleration {
    static var description: String {
        let flags = vkpatch_cpu_features()
        let simd = flags & 4 != 0 ? "ARM NEON" : flags & 8 != 0 ? "SSE2" : "scalar"
        let crc = vkpatch_crc32_hardware_available() != 0 ? "ARM CRC32" : "zlib CRC32"
        return "CPU: " + simd + " · " + FileSHA256.backend + " · " + crc
    }
}
