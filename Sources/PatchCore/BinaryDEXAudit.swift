import Foundation

/// Read-only, profile-independent instruction inventory. It never writes
/// Smali, runs Java or authorizes modifications.
public struct BinaryDEXAudit: Codable, Sendable {
    public struct Partition: Codable, Sendable {
        public let name: String
        public var classes = 0
        public var methods = 0
        public var fields = 0
        public var bodies = 0
        public var decodedBodies = 0
        public var skippedBodies = 0
        public var codeWords = 0
        public var instructions = 0
        public var payloads = 0
        public var invokes = 0
        public var dynamicInvokes = 0
        public var fieldReads = 0
        public var fieldWrites = 0
        public var opcodeCounts: [String:Int] = [:]
        public var cfgChecked: Int? = nil
        public var cfgUnsupported: Int? = nil
        public var cfgEdges: Int? = nil
        public var cfgBackwardEdges: Int? = nil
        public var cfgUnreachable: Int? = nil
        public var error: String? = nil
    }
    public let partitions: [Partition]
    public var complete: Bool {
        !partitions.isEmpty && partitions.allSatisfy {
            $0.error == nil && $0.bodies == $0.decodedBodies && $0.skippedBodies == 0
        }
    }
    public var lines: [String] {
        var result = ["Бинарный DEX · разделов: \(partitions.count), покрытие декодера: " + (complete ? "полное" : "неполное") + ". Java и Smali не использовались."]
        for p in partitions {
            result.append("  \(p.name): классов \(p.classes), методов \(p.methods), полей \(p.fields); тел \(p.decodedBodies)/\(p.bodies), пропущено \(p.skippedBodies); инструкций \(p.instructions), payload \(p.payloads).")
            result.append("    invoke \(p.invokes), динамических \(p.dynamicInvokes); чтение/запись полей \(p.fieldReads)/\(p.fieldWrites).")
            if let checked = p.cfgChecked {
                result.append("    CFG: проверено \(checked) тел; вне покрытия \(p.cfgUnsupported ?? 0); рёбер \(p.cfgEdges ?? 0), обратных \(p.cfgBackwardEdges ?? 0), недостижимых по обычным переходам инструкций \(p.cfgUnreachable ?? 0).")
            }
            if let error = p.error { result.append("    Ограничение: " + error) }
        }
        result.append("Границы стандартных инструкций DEX 035–040, индексы обычных invoke и полей; ограниченный CFG обычных переходов; исключительные рёбра, типы регистров, рефлексия и исполнение не подтверждаются. Не является разрешением на патч.")
        return result
    }

    /// Retain one CRC-checked DEX at a time; bound work across all partitions.
    public static func inspect(_ apk: URL, cancellation: @escaping () throws -> Void = {},
                               progress: (Int,Int,String) -> Void = { _,_,_ in }) throws -> BinaryDEXAudit {
        guard apk.pathExtension.lowercased() == "apk" else {
            throw PatchError("Бинарный анализ поддерживает самостоятельный APK.")
        }
        let archive = try APKArchive.read(apk, requireCaseInsensitivePaths: false)
        let names = archive.dex.sorted()
        guard !names.isEmpty, names.count <= 128 else { throw PatchError("Недопустимое количество DEX.") }
        var partitions: [Partition] = []
        var remainingWords = 150_000_000
        var remainingCFGWords = 20_000_000
        var remainingBytes: UInt64 = 512 * 1024 * 1024
        let source = APKEntryStream.Reader(apk, names: names)
        for name in names {
            try cancellation()
            var p = Partition(name: name)
            p.cfgChecked = 0; p.cfgUnsupported = 0; p.cfgEdges = 0; p.cfgBackwardEdges = 0; p.cfgUnreachable = 0
            do {
                guard let size = archive.entries[name]?.size,
                      size <= UInt64(GISMusicDEX.maxDexBytes), size <= remainingBytes else {
                    throw PatchError("Превышен бюджет бинарного анализа.")
                }
                remainingBytes -= size
                let data = try APKInspector.readDEX(source, name: name, maxBytes: GISMusicDEX.maxDexBytes, expectedSize: size)
                guard UInt64(data.count) == size else { throw PatchError("Размер DEX не совпадает.") }
                var histogram: [UInt8:Int] = [:]
                var visited = 0
                let info = try GISMusicDEX.inspect(data, name: name, visitMethod: { _, method in
                    p.methods += 1
                    if method.codeUnits > 0 { p.bodies += 1 }
                    visited += 1
                    if visited % 256 == 0 { try cancellation() }
                }, visitField: { _, _ in p.fields += 1 },
                    memberOwnerFilter: { _ in true },
                    visitDependencyCode: { _, words, methodCount, fieldCount, _, _ in
                        guard let words, words.count <= remainingWords else { p.skippedBodies += 1; return }
                        remainingWords -= words.count
                        let cfgEligible = words.count <= BinaryDEXControlFlow.maxUnits && words.count <= remainingCFGWords
                        if cfgEligible { remainingCFGWords -= words.count }
                        guard let body = UniversalSDKInvokeReview.decode(words, methodCount: methodCount, fieldCount: fieldCount, countOpcodes: true, captureOffsets: cfgEligible) else {
                            p.skippedBodies += 1; return
                        }
                        if cfgEligible, let cfg = BinaryDEXControlFlow.inspect(words,offsets:body.instructionOffsets) {
                            p.cfgChecked = (p.cfgChecked ?? 0) + 1
                            p.cfgEdges = (p.cfgEdges ?? 0) + cfg.edges
                            p.cfgBackwardEdges = (p.cfgBackwardEdges ?? 0) + cfg.backwardEdges
                            p.cfgUnreachable = (p.cfgUnreachable ?? 0) + cfg.unreachable
                        } else { p.cfgUnsupported = (p.cfgUnsupported ?? 0) + 1 }
                        p.decodedBodies += 1
                        p.codeWords += words.count
                        p.instructions += body.instructionCount
                        p.payloads += body.payloadCount
                        p.invokes += body.calls.count
                        p.dynamicInvokes += body.dynamic
                        for field in body.fields {
                            if field.write { p.fieldWrites += 1 } else { p.fieldReads += 1 }
                        }
                        for (op, count) in body.opcodeCounts { histogram[op,default:0] += count }
                    })
                p.classes = info.classCount
                p.opcodeCounts = Dictionary(uniqueKeysWithValues: histogram.map {
                    (String(format: "%02x", Int($0.key)), $0.value)
                })
            } catch {
                try cancellation()
                p.error = error.localizedDescription
            }
            partitions.append(p)
            progress(partitions.count,names.count,name)
        }
        return .init(partitions: partitions)
    }
}
