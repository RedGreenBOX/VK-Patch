import Foundation
import CPatchMapping

enum CPUAcceleration {
    static var description: String {
        let flags = vkpatch_cpu_features()
        let simd: String
        if flags & VKPATCH_CPU_NEON != 0 { simd = "ARM NEON" }
        else if flags & VKPATCH_CPU_AVX2 != 0 { simd = "AVX2 / SSE2" }
        else if flags & VKPATCH_CPU_SSE2 != 0 { simd = "SSE2" }
        else { simd = "scalar" }
        let crc = vkpatch_crc32_hardware_available() != 0 ? "ARM CRC32" : "zlib CRC32"
        return "CPU: " + simd + " · " + FileSHA256.backend + " · " + crc
    }
}
