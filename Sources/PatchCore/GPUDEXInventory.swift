import Foundation

/// Shared, non-authoritative raw DEX literal inventory. All profiles use the
/// same scanner. No structural rule, coverage counter, or publication gate
/// depends on this report. Literal presence is not a class or call reference.
public struct GPUDEXAudit: Codable, Sendable {
    public struct Partition: Codable, Sendable {
        public let name: String
        public let bytes: UInt64
        public let backend: String
        public let markers: [String]
    }
    public let expected: Int
    public let partitions: [Partition]
    public let reason: String?
    public var lines: [String] {
        let gpu = partitions.filter { $0.backend == "GPU" }.count
        let bytes = partitions.reduce(UInt64(0)) { $0 + $1.bytes }
        var result = ["DEX · дополнительная GPU-инвентаризация: \(partitions.count)/\(expected) разделов; GPU \(gpu), CPU \(partitions.count-gpu) · \(bytes / 1_048_576) МиБ."]
        for part in partitions {
            result.append("  " + part.name + " · " + part.backend + " · " +
                (part.markers.isEmpty ? "нет подтверждённых литералов" : part.markers.joined(separator: ", ")))
        }
        if let reason { result.append("  Ограничение: " + reason) }
        result.append("Строковые совпадения, не доказательство вызовов. Не участвует в выборе, удалении или допуске патчей.")
        return result
    }
}

final class GPUDEXInventory {
    // Limit additional decompression for known profiles and retain a bounded
    // native-memory budget on Android. The universal mode reuses existing data.
    static let maxPartition = 32 * 1024 * 1024
    static let maxTotal = 96 * 1024 * 1024
    // Distinct interior 4-byte fragments reduce collisions among Lcom/ paths.
    // These are only diagnostic literals, not a second catalog of patch rules.
    struct Marker {
        let literal: String
        let fragment: String
    }
    static let markers = [
        Marker(literal:"Lcom/google/android/gms/ads/",fragment:"/ads"),
        Marker(literal:"Lcom/google/firebase/analytics/",fragment:"fire"),
        Marker(literal:"Lcom/google/firebase/crashlytics/",fragment:"cras"),
        Marker(literal:"Lcom/google/android/gms/measurement/",fragment:"meas"),
        Marker(literal:"Lcom/my/tracker/",fragment:"trac"),
        Marker(literal:"Lio/appmetrica/analytics/",fragment:"metr"),
        Marker(literal:"Lcom/yandex/metrica/",fragment:"yand"),
        Marker(literal:"Lcom/yandex/mobile/ads/",fragment:"mobi"),
        Marker(literal:"Lcom/applovin/",fragment:"appl"),
        Marker(literal:"Lcom/appsflyer/",fragment:"flye"),
        Marker(literal:"Lcom/facebook/ads/",fragment:"face"),
        Marker(literal:"Lcom/ironsource/",fragment:"iron"),
        Marker(literal:"Lcom/bytedance/sdk/openadsdk/",fragment:"byte"),
        Marker(literal:"Landroid/content/pm/PackageManager;",fragment:"Pack"),
        Marker(literal:"Landroid/telephony/TelephonyManager;",fragment:"Tele"),
        Marker(literal:"Landroid/provider/Settings$Secure;",fragment:"Secu"),
        Marker(literal:"Landroid/location/Location;",fragment:"Loca"),
        Marker(literal:"Lcom/zvuk/",fragment:"zvuk")
    ]
    private static let patterns: [UInt32] = markers.map { GPUByteSearch.word(Data($0.fragment.utf8))! }
    private let expected: Int
    private let session: GPUByteSearch.Session
    private var partitions: [GPUDEXAudit.Partition] = []
    private var bytes = 0
    private var skipped = false
    private var errors = 0
    private let log: (String) -> Void

    init(expected: Int, log: @escaping (String) -> Void) {
        self.expected = expected
        self.log = log
        self.session = GPUByteSearch.Session(progress: log)
    }

    /// The CPU confirms the full literal before reporting a positive. A GPU
    /// miss cannot affect the main structural analysis or modification.
    static func confirmed(_ data: Data, mask: UInt32?) -> [String] {
        markers.enumerated().compactMap { index, marker in
            guard mask.map({ $0 & (UInt32(1) << index) != 0 }) ?? true,
                  data.range(of: Data(marker.literal.utf8)) != nil else { return nil }
            return marker.literal
        }
    }

    func eligible(_ size: UInt64) -> Bool {
        guard size >= UInt64(GPUByteSearch.minimumBytes), size <= UInt64(Self.maxPartition),
              size <= UInt64(Self.maxTotal - bytes), session.usable != false else {
            skipped = true
            return false
        }
        return session.prepare()
    }

    /// Called with the already CRC-checked data during universal inventory.
    func observe(_ name: String, data: Data) {
        guard eligible(UInt64(data.count)) else { return }
        let before = session.acceleratedCalls
        let mask = session.mask(data, patterns: Self.patterns)
        let usedGPU = session.acceleratedCalls > before
        let found = Self.confirmed(data, mask: mask)
        bytes += data.count
        partitions.append(.init(name:name, bytes:UInt64(data.count),
                                backend:usedGPU ? "GPU" : "CPU", markers:found))
        log("DEX · инвентаризация \(partitions.count)/\(expected): " + name +
            " · " + (usedGPU ? "GPU" : "CPU") + " · литералов \(found.count).")
    }

    /// Known profiles do not otherwise read raw DEX at this stage. Read only
    /// eligible partitions and stop if hardware/calibration is not worthwhile.
    /// No mmap scratch file or full-APK buffer is introduced.
    func scan(apk: URL, archive: APKArchive, cancellation: () throws -> Void) throws {
        let names = archive.dex.sorted()
        let source = APKEntryStream.Reader(apk, names: names)
        for name in names {
            try cancellation()
            guard let size = archive.entries[name]?.size, eligible(size) else { continue }
            do {
                var data = Data()
                data.reserveCapacity(Int(size))
                try source.extract(name: name, limit: size, exactSize: size) { data.append($0) }
                try cancellation()
                observe(name,data:data)
            } catch {
                try cancellation()
                errors += 1
                skipped = true
                // Optional evidence only. The mandatory CRC/decode path is
                // independent, and is never bypassed by this inventory.
                log("DEX · дополнительная инвентаризация недоступна: " + name)
            }
        }
    }

    var result: GPUDEXAudit {
        let reason: String?
        if session.usable == false {
            reason = "GPU недоступен, медленнее CPU или не прошёл проверку; основной анализ продолжен на CPU."
        } else if errors > 0 {
            reason = "Некоторые разделы не прочитаны дополнительным проходом: \(errors)."
        } else if skipped || partitions.count != expected {
            reason = "Малые или слишком большие разделы пропущены; дополнительный бюджет 96 МиБ."
        } else { reason = nil }
        return .init(expected:expected, partitions:partitions, reason:reason)
    }
}
