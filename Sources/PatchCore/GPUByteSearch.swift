import Foundation
import CPatchMapping
#if os(macOS) && canImport(Metal)
import Metal
#endif

/// Optional read-only diagnostic accelerator. A 4-byte prefix only selects
/// candidates; the existing CPU parser still validates every reported token.
/// Never use GPU absence as authorization to modify/delete files.
enum GPUByteSearch {
    static let minimumBytes = 8 * 1024 * 1024
    static let chunkBytes = 4 * 1024 * 1024

    static func word(_ data: Data) -> UInt32? {
        guard data.count >= 4 else { return nil }
        return data.prefix(4).enumerated().reduce(0) { $0 | (UInt32($1.element) << ($1.offset * 8)) }
    }

    static func cpu(_ data: Data, patterns: [UInt32]) -> UInt32 {
        guard !patterns.isEmpty, patterns.count <= 32 else { return 0 }
        return data.withUnsafeBytes { bytes in
            patterns.withUnsafeBufferPointer { keys in
                vkpatch_cpu_prefix_mask(bytes.bindMemory(to:UInt8.self).baseAddress,bytes.count,keys.baseAddress,keys.count)
            }
        }
    }

    static func gpu(_ data: Data, patterns: [UInt32]) -> UInt32? {
        Backend()?.mask(data, patterns: patterns)
    }

    static func fixture() -> (Data, [UInt32]) {
        var fixture = Data(repeating: 0, count: chunkBytes + 8)
        fixture.replaceSubrange(1..<5, with: [1,2,3,4])
        fixture.replaceSubrange((chunkBytes-2)..<(chunkBytes+2), with: [5,6,7,8])
        fixture.replaceSubrange((fixture.count-4)..<fixture.count, with: [9,10,11,12])
        return (fixture,[0x04030201,0x08070605,0x0c0b0a09,0xffffffff])
    }

    static func check() -> ToolCheck {
        #if os(macOS)
        let title = "GPU / Metal"
        #elseif os(Android)
        let title = "GPU / OpenGL ES 3.1"
        #else
        let title = "GPU compute"
        #endif
        let (data, patterns) = fixture()
        let start = ProcessInfo.processInfo.systemUptime
        guard let backend = Backend(), let result = backend.mask(data, patterns: patterns) else {
            return .init(id:"gpu",title:title,state:.notChecked,detail:"GPU недоступен или драйвер отклонил вычисления. Необязательный компонент; CPU работает без него.")
        }
        let coldTime = ProcessInfo.processInfo.systemUptime - start
        let warmStart = ProcessInfo.processInfo.systemUptime
        let repeated = backend.mask(data, patterns: Array(patterns.reversed()))
        let warmTime = ProcessInfo.processInfo.systemUptime - warmStart
        let cpuStart = ProcessInfo.processInfo.systemUptime
        let reference = cpu(data, patterns: patterns)
        let cpuTime = ProcessInfo.processInfo.systemUptime-cpuStart
        guard result == 7, repeated == 14, result == reference else {
            return .init(id:"gpu",title:title,state:.failed,detail:"GPU не прошёл проверку результата. Используется CPU.")
        }
        return .init(id:"gpu", title:title, state:.passed, detail:String(format:
            "Результат совпал с CPU. GPU с подготовкой %.1f мс, повтор %.1f мс, CPU %.1f мс. Тест поиска префиксов.",
            coldTime * 1000, warmTime * 1000, cpuTime * 1000))
    }

    // One session per audit. Verify a known boundary/unaligned fixture and
    // compare the first real input with the CPU. Disable if it is slower.
    final class Session {
        private(set) var usable: Bool?
        private var checked = false
        private var backend: Backend?
        private(set) var acceleratedCalls = 0
        private let progress: (String) -> Void
        init(progress: @escaping (String) -> Void) { self.progress = progress }

        // Called before reading an optional GPU-only inventory, so unsupported
        // devices never pay for extra DEX decompression.
        func prepare() -> Bool {
            if checked { return usable != false }
            checked = true
            guard let backend = Backend(), backend.verify() else {
                usable = false
                #if os(macOS) || os(Android)
                progress("GPU: недоступен или не прошёл контрольный тест; используется CPU.")
                #endif
                return false
            }
            self.backend = backend
            return true
        }

        func mask(_ data: Data, patterns: [UInt32]) -> UInt32? {
            guard data.count >= minimumBytes, !patterns.isEmpty, patterns.count <= 32,
                  prepare(), let backend else { return nil }
            if usable == nil {
                let start = ProcessInfo.processInfo.systemUptime
                let result = backend.mask(data, patterns: patterns)
                let gpuTime = ProcessInfo.processInfo.systemUptime - start
                let cpuStart = ProcessInfo.processInfo.systemUptime
                let reference = cpu(data, patterns: patterns)
                let cpuTime = ProcessInfo.processInfo.systemUptime - cpuStart
                guard result == reference, gpuTime < cpuTime else {
                    usable = false
                    self.backend = nil
                    progress("GPU: нет подтверждённого ускорения или расхождение; используется CPU.")
                    return reference
                }
                usable = true
                acceleratedCalls += 1
                progress(String(format: "GPU: поиск префиксов %.1f мс, CPU %.1f мс.", gpuTime*1000,cpuTime*1000))
                return result
            }
            let valid = UInt32.max >> (32 - patterns.count)
            guard let result = backend.mask(data, patterns: patterns), result & ~valid == 0 else {
                usable = false
                self.backend = nil
                progress("GPU: ошибка вычислений, возврат к CPU.")
                return nil
            }
            acceleratedCalls += 1
            return result
        }
    }

    private final class Backend {
        #if os(macOS) && canImport(Metal)
        private let input: MTLBuffer
        private let output: MTLBuffer

        init?() {
            guard let (device, _, _) = metalState,
                  let input = device.makeBuffer(length: chunkBytes + 4, options: .storageModeShared),
                  let output = device.makeBuffer(length: Self.resultBytes, options: .storageModeShared) else { return nil }
            self.input = input
            self.output = output
        }
        #elseif os(Android)
        private let context: OpaquePointer

        init?() {
            guard let context = vkpatch_gles_create() else { return nil }
            self.context = context
        }

        deinit { vkpatch_gles_destroy(context) }
        #else
        init?() { return nil }
        #endif

        func verify() -> Bool {
            let (data, patterns) = fixture()
            return mask(data, patterns: patterns) == 7
        }

        func mask(_ data: Data, patterns: [UInt32]) -> UInt32? {
            guard data.count >= 4, !patterns.isEmpty, patterns.count <= 32 else { return nil }
            var table = [vkpatch_prefix_entry](repeating: .init(), count: Int(VKPATCH_PREFIX_TABLE_SIZE))
            patterns.withUnsafeBufferPointer { keys in
                table.withUnsafeMutableBufferPointer { slots in
                    vkpatch_prefix_table(keys.baseAddress, keys.count, slots.baseAddress)
                }
            }
            #if os(macOS) && canImport(Metal)
            return metal(data, table: table)
            #elseif os(Android)
            var result: UInt32 = 0
            let ok = data.withUnsafeBytes { bytes in
                table.withUnsafeBufferPointer { slots in
                    vkpatch_gles_prefix_mask(context, bytes.bindMemory(to: UInt8.self).baseAddress,
                                             bytes.count, slots.baseAddress, &result)
                }
            }
            return ok == 1 ? result : nil
            #else
            return nil
            #endif
        }

        #if os(macOS) && canImport(Metal)
        private static let resultBytes = Int(VKPATCH_PREFIX_SHARDS) * MemoryLayout<UInt32>.stride

        private func metal(_ data: Data, table: [vkpatch_prefix_entry]) -> UInt32? {
            guard let (_, queue, pipeline) = metalState else { return nil }
            let width = pipeline.threadExecutionWidth
            let waves = max(1, min(64 / width, pipeline.maxTotalThreadsPerThreadgroup / width))
            let threads = MTLSize(width: width * waves, height: 1, depth: 1)
            memset(output.contents(), 0, Self.resultBytes)

            return data.withUnsafeBytes { bytes -> UInt32? in
                guard let base = bytes.baseAddress else { return nil }
                var offset = 0
                while offset < bytes.count - 3 {
                    let starts = min(chunkBytes, bytes.count - 3 - offset)
                    let copied = starts + 3
                    let padded = (copied + 3) & ~3
                    memcpy(input.contents(), base.advanced(by: offset), copied)
                    memset(input.contents().advanced(by: copied), 0, padded - copied)
                    guard let command = queue.makeCommandBuffer(),
                          let encoder = command.makeComputeCommandEncoder() else { return nil }
                    var limits = UInt32(starts)
                    encoder.setComputePipelineState(pipeline)
                    encoder.setBuffer(input, offset: 0, index: 0)
                    table.withUnsafeBufferPointer { slots in
                        encoder.setBytes(slots.baseAddress!, length: slots.count * MemoryLayout<vkpatch_prefix_entry>.stride, index: 1)
                    }
                    encoder.setBuffer(output, offset: 0, index: 2)
                    encoder.setBytes(&limits, length: MemoryLayout<UInt32>.stride, index: 3)
                    let startsPerGroup = threads.width * 4
                    let groups = MTLSize(width: (starts + startsPerGroup - 1) / startsPerGroup, height: 1, depth: 1)
                    encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: threads)
                    encoder.endEncoding()
                    command.commit()
                    command.waitUntilCompleted()
                    guard command.status == .completed else { return nil }
                    offset += starts
                }
                let count = Int(VKPATCH_PREFIX_SHARDS)
                let masks = output.contents().bindMemory(to: UInt32.self, capacity: count)
                return UnsafeBufferPointer(start: masks, count: count).reduce(0, |)
            }
        }
        #endif
    }

    #if os(macOS) && canImport(Metal)
    private static let metalState: (MTLDevice, MTLCommandQueue, MTLComputePipelineState)? = {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        let source = """
        #include <metal_stdlib>
        using namespace metal;
        uint hit(uint word, constant uint2 *patterns) {
            uint hash = (word ^ (word >> 16u)) * 0x7feb352du;
            uint slot = (hash ^ (hash >> 15u)) & (\(VKPATCH_PREFIX_TABLE_SIZE)u - 1u);
            uint2 entry = patterns[slot];
            while (entry.y != 0u && entry.x != word) {
                slot = (slot + 1u) & (\(VKPATCH_PREFIX_TABLE_SIZE)u - 1u);
                entry = patterns[slot];
            }
            return entry.y;
        }
        kernel void prefix_mask(device const uint *words [[buffer(0)]],
                                constant uint2 *patterns [[buffer(1)]],
                                device atomic_uint *result [[buffer(2)]],
                                constant uint &starts [[buffer(3)]],
                                uint i [[thread_position_in_grid]],
                                uint group [[threadgroup_position_in_grid]]) {
            uint base = i * 4u;
            if (base >= starts) return;
            uint a = words[i], hits = hit(a, patterns);
            if (base + 1u < starts) {
                uint b = words[i + 1u];
                for (uint j = 1u; j < 4u && base + j < starts; ++j) {
                    hits |= hit((a >> (j * 8u)) | (b << (32u - j * 8u)), patterns);
                }
            }
            if (hits) atomic_fetch_or_explicit(&result[group & (\(VKPATCH_PREFIX_SHARDS)u - 1u)], hits, memory_order_relaxed);
        }
        """
        guard let library = try? device.makeLibrary(source: source, options: nil),
              let function = library.makeFunction(name: "prefix_mask"),
              let pipeline = try? device.makeComputePipelineState(function: function) else { return nil }
        return (device,queue,pipeline)
    }()
    #endif
}
