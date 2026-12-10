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
        guard data.count >= 4, !patterns.isEmpty, patterns.count <= 32 else { return nil }
        #if os(macOS) && canImport(Metal)
        return metal(data, patterns: patterns)
        #elseif os(Android)
        var mask: UInt32 = 0
        let ok = data.withUnsafeBytes { bytes in
            patterns.withUnsafeBufferPointer { keys in
                vkpatch_gles_prefix_mask(bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count,
                    keys.baseAddress, keys.count, &mask)
            }
        }
        return ok == 1 ? mask : nil
        #else
        return nil
        #endif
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
        let result = gpu(data, patterns: patterns)
        let gpuTime = ProcessInfo.processInfo.systemUptime-start
        guard let result else {
            return .init(id:"gpu",title:title,state:.notChecked,detail:"GPU недоступен или драйвер отклонил вычисления. Необязательный компонент; CPU работает без него.")
        }
        let cpuStart = ProcessInfo.processInfo.systemUptime
        let reference = cpu(data, patterns: patterns)
        let cpuTime = ProcessInfo.processInfo.systemUptime-cpuStart
        guard result == 7, result == reference else {
            return .init(id:"gpu",title:title,state:.failed,detail:"GPU не прошёл проверку результата. Используется CPU.")
        }
        return .init(id:"gpu",title:title,state:.passed,detail:String(format:"Контрольное вычисление совпало с CPU; GPU %.1f мс, CPU %.1f мс. Это тест доступности, а не замер всего APK. При аудите выбирается быстрый путь.",gpuTime*1000,cpuTime*1000))
    }

    // One session per audit. Verify a known boundary/unaligned fixture and
    // compare the first real input with the CPU. Disable if it is slower.
    final class Session {
        private(set) var usable: Bool?
        private var checked = false
        private(set) var acceleratedCalls = 0
        private let progress: (String) -> Void
        init(progress: @escaping (String) -> Void) { self.progress = progress }

        // Called before reading an optional GPU-only inventory, so unsupported
        // devices never pay for extra DEX decompression.
        func prepare() -> Bool {
            if checked { return usable != false }
            checked = true
            #if os(macOS) || os(Android)
            let (fixture,test) = GPUByteSearch.fixture()
            guard gpu(fixture, patterns: test) == 7 else {
                usable = false
                progress("GPU: недоступен или не прошёл контрольный тест; используется CPU.")
                return false
            }
            return true
            #else
            usable = false
            return false
            #endif
        }

        func mask(_ data: Data, patterns: [UInt32]) -> UInt32? {
            guard data.count >= minimumBytes, !patterns.isEmpty, patterns.count <= 32, prepare() else { return nil }
            if usable == nil {
                let start = ProcessInfo.processInfo.systemUptime
                let result = gpu(data, patterns: patterns)
                let gpuTime = ProcessInfo.processInfo.systemUptime - start
                let cpuStart = ProcessInfo.processInfo.systemUptime
                let reference = cpu(data, patterns: patterns)
                let cpuTime = ProcessInfo.processInfo.systemUptime - cpuStart
                guard result == reference, gpuTime < cpuTime else {
                    usable = false
                    progress("GPU: нет подтверждённого ускорения или расхождение; используется CPU.")
                    return reference
                }
                usable = true
                acceleratedCalls += 1
                progress(String(format: "GPU: поиск префиксов %.1f мс, CPU %.1f мс.", gpuTime*1000,cpuTime*1000))
                return result
            }
            guard let result = gpu(data, patterns: patterns) else {
                usable = false; progress("GPU: ошибка вычислений, возврат к CPU.")
                return nil
            }
            let valid = patterns.count == 32 ? UInt32.max : (UInt32(1) << patterns.count) - 1
            guard result & ~valid == 0 else { usable = false; return nil }
            acceleratedCalls += 1
            return result
        }
    }

    #if os(macOS) && canImport(Metal)
    private static let metalState: (MTLDevice, MTLCommandQueue, MTLComputePipelineState)? = {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        let source = """
        #include <metal_stdlib>
        using namespace metal;
        kernel void prefix_mask(device const uint *words [[buffer(0)]],
                                device const uint *patterns [[buffer(1)]],
                                device atomic_uint *result [[buffer(2)]],
                                constant uint2 &limits [[buffer(3)]],
                                uint i [[thread_position_in_grid]]) {
            uint base=i*4u;
            if (base>=limits.x) return;
            uint a=words[i], b=words[i+1u], hits=0u;
            for(uint j=0u;j<4u && base+j<limits.x;++j) {
                uint v=j==0u?a:((a>>(j*8u))|(b<<(32u-j*8u)));
                for(uint p=0u;p<limits.y;++p) if(v==patterns[p]) hits|=1u<<p;
            }
            if(hits) atomic_fetch_or_explicit(result,hits,memory_order_relaxed);
        }
        """
        guard let library = try? device.makeLibrary(source: source, options: nil),
              let function = library.makeFunction(name: "prefix_mask"),
              let pipeline = try? device.makeComputePipelineState(function: function) else { return nil }
        return (device,queue,pipeline)
    }()

    private static func metal(_ data: Data, patterns: [UInt32]) -> UInt32? {
        guard let (device,queue,pipeline) = metalState,
              let input = device.makeBuffer(length: chunkBytes+8, options: .storageModeShared),
              let output = device.makeBuffer(length: 4, options: .storageModeShared),
              let keys = patterns.withUnsafeBufferPointer({ p in
                  device.makeBuffer(bytes: p.baseAddress!, length: p.count*4, options: .storageModeShared)
              }) else { return nil }
        output.contents().storeBytes(of: UInt32(0), as: UInt32.self)
        var offset = 0
        let all = patterns.count == 32 ? UInt32.max : (UInt32(1) << patterns.count) - 1
        while offset < data.count-3 {
            let starts = min(chunkBytes,data.count-3-offset)
            let copied = starts+3
            let padded = ((copied+3) & ~3)+4
            _ = data.withUnsafeBytes { bytes in
                memcpy(input.contents(),bytes.baseAddress!.advanced(by: offset),copied)
            }
            memset(input.contents().advanced(by: copied),0,padded-copied)
            guard let command = queue.makeCommandBuffer(),let encoder = command.makeComputeCommandEncoder() else { return nil }
            var limits = SIMD2<UInt32>(UInt32(starts),UInt32(patterns.count))
            encoder.setComputePipelineState(pipeline)
            encoder.setBuffer(input,offset:0,index:0)
            encoder.setBuffer(keys,offset:0,index:1)
            encoder.setBuffer(output,offset:0,index:2)
            encoder.setBytes(&limits,length:MemoryLayout<SIMD2<UInt32>>.stride,index:3)
            encoder.dispatchThreads(MTLSize(width:(starts+3)/4,height:1,depth:1),
                threadsPerThreadgroup: MTLSize(width:min(64,pipeline.maxTotalThreadsPerThreadgroup),height:1,depth:1))
            encoder.endEncoding()
            command.commit(); command.waitUntilCompleted()
            guard command.status == .completed else { return nil }
            offset += starts
            if output.contents().load(as: UInt32.self) == all { break }
        }
        return output.contents().load(as: UInt32.self)
    }
    #endif
}
