import Foundation
import Dispatch

public struct Tools: Sendable, Codable, Equatable {
    public var apktool: String
    public var zipalign: String
    public var apksigner: String
    public var keytool: String
    public init(apktool: String, zipalign: String, apksigner: String, keytool: String) { self.apktool = apktool; self.zipalign = zipalign; self.apksigner = apksigner; self.keytool = keytool }
    func bundledJavaCheck(resourceURL: URL? = Bundle.main.resourceURL) -> String? {
        DesktopToolchain(resourceURL: resourceURL).javaCheck(for: self)
    }
    public static func discover(resourceURL: URL? = Bundle.main.resourceURL) -> Tools {
        DesktopToolchain(resourceURL: resourceURL).discover()
    }
}
public struct Event: Sendable {
    public enum Kind: Sendable { case stage, activity, output }
    public let step: Int
    public let total: Int
    public let message: String
    public let kind: Kind
    public let scanned: Int?
    public let matches: Int?
    public init(step: Int, total: Int, message: String, kind: Kind = .stage, scanned: Int? = nil, matches: Int? = nil) {
        self.step = step; self.total = total; self.message = message; self.kind = kind
        self.scanned = scanned; self.matches = matches
    }
}
struct LiveOutputBuffer {
    private var pending = Data()
    mutating func receive(_ data: Data, final: Bool = false) -> String? {
        pending.append(data)
        let count: Int
        if final { count = pending.count }
        else {
            let end = pending.last == 13 ? pending.index(before: pending.endIndex) : pending.endIndex
            if let last = pending[..<end].lastIndex(where: { $0 == 10 || $0 == 13 }) {
                count = pending.distance(from: pending.startIndex, to: last) + 1
            } else { return nil }
        }
        guard count > 0 else { return nil }
        let text = String(decoding: pending.prefix(count), as: UTF8.self)
        pending.removeFirst(count)
        return text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }
}
public enum Pipeline {
    public static func totalStages(analysis: Bool) -> Int { analysis ? 3 : 8 }

    /// This fast path is deliberately narrower than "no hits in DEX".
    /// Only a catalog category implemented exclusively in the manifest
    /// qualifies. No GPU result, inferred owner or missing string is used.
    static func canAnalyzeManifestOnly(profile: ApplicationProfile?, selected: Set<Patch>,
                                       analysis: Bool, universal: Bool, split: Bool) -> Bool {
        guard analysis, !universal, !split, let profile else { return false }
        if selected == [.videoIndependentInstall] { return profile == .video }
        guard selected == [.manifestPrivacy], [.vk, .video, .yandexBrowser].contains(profile) else { return false }
        let rules = Set(RuleCatalog.entries.filter { $0.patch == .manifestPrivacy }.map(\.ruleID))
        return rules == ManifestPrivacy.ruleIDs
    }
    /// Only explicitly reviewed owner-local categories qualify. The same
    /// scan plan drives the full and selective paths; no string/GPU negative
    /// result is used to exclude a class.
    static func selectiveAnalysisOwners(profile: ApplicationProfile?, selected: Set<Patch>,
                                        analysis: Bool, universal: Bool, split: Bool) -> Set<String>? {
        let reviewed: Set<Patch> = [.telemetry, .tracking, .extendedTelemetry, .reporterTelemetry,
            .videoMyTracker, .videoMyTrackerConfig, .videoVKTracker,
            .yandexMetrica, .yandexMetricaOptOut, .yandexPushAnalytics,
            .yandexMetricaContext, .yandexCrashlyticsAutoEnable, .manifestPrivacy]
        guard analysis, !universal, !split, let profile,
              [.vk, .video, .yandexBrowser].contains(profile),
              !selected.isEmpty, selected.isSubset(of: reviewed),
              selected.isSubset(of: Set(profile.patches)) else { return nil }
        let plan = Engine.ScanPlan(selected: selected, structuralOnly: false)
        guard !plan.scanPopups, !plan.scanSmartFeed, plan.candidateFlags.isEmpty,
              plan.listOwners.isEmpty, !plan.exactOwners.isEmpty,
              plan.exactOwners.count <= 4096,
              ListFilterProfile.rules.filter({ selected.contains($0.patch) }).isEmpty else { return nil }
        // Reject new catalog mechanisms until they are explicitly reviewed.
        let rules = RuleCatalog.entries.filter { selected.contains($0.patch) }
        guard rules.allSatisfy({ plan.exact.contains($0.ruleID) ||
            ($0.patch == .manifestPrivacy && ManifestPrivacy.ruleIDs.contains($0.ruleID)) }) else { return nil }
        return plan.exactOwners
    }

    struct MobileVideoSelection: Codable {
        let owners: [String]
        let flags: [String]
        let references: [String]
        var fullDEX: [String]? = nil
    }

    /// Conservative class-level superset of every current VK Video catalog
    /// transformation and diagnostic candidate. A new category requires review.
    static func mobileVideoSelection(profile: ApplicationProfile?, selected: Set<Patch>,
                                     universal: Bool, split: Bool) -> MobileVideoSelection? {
        let reviewed: Set<Patch> = [.video,.feed,.clips,.manifestPrivacy,.nativeDiagnostics,
            .measurementTelemetry,.videoSportAds,.videoBannerRequests,.videoMyTracker,
            .videoMyTrackerConfig,.videoVKTracker,.videoNetworkAds,.videoAdStats,.videoUsageStats,
            .vkMarusia,.vkClips,.installedApps,.deviceData,.videoIndependentInstall,.videoDownload]
        guard profile == .video, !universal, !split, !selected.isEmpty,
              selected.isSubset(of:reviewed), selected.isSubset(of:Set(ApplicationProfile.video.patches)) else { return nil }
        let plan = Engine.ScanPlan(selected:selected,structuralOnly:false)
        guard !plan.scanPopups,!plan.scanSmartFeed else { return nil }
        var owners = plan.exactOwners.union(plan.listOwners)
        if selected.contains(.videoDownload) { owners.formUnion(VKVideoDownload.owners) }
        owners.formUnion(ListFilterProfile.rules.filter { selected.contains($0.patch) }.flatMap(\.excluded))
        // Public class presence affects list replacement, even if a type is
        // not itself a patch target.
        var refs = Set<String>()
        if selected.contains(.vkClips) {
            refs.insert("Lcom/vk/video/channel/channelscreen/ui/entity/ChannelTabType;")
        }
        if selected.contains(.installedApps) {
            refs.formUnion(["Landroid/content/pm/PackageManager;",
                "Lcom/my/tracker/MyTrackerConfig$InstalledPackagesProvider;"])
        }
        if selected.contains(.deviceData) {
            refs.formUnion(["Landroid/os/Build;","Landroid/provider/Settings$Secure;",
                "Landroid/telephony/TelephonyManager;","Landroid/net/wifi/WifiInfo;",
                "Landroid/bluetooth/BluetoothAdapter;",
                "Lcom/google/android/gms/ads/identifier/AdvertisingIdClient$Info;",
                "Lcom/huawei/hms/ads/identifier/AdvertisingIdClient$Info;",
                "Lcom/google/android/gms/appset/AppSetIdInfo;","Landroid/adservices/adid/AdId;"])
        }
        guard owners.count <= 4096, plan.candidateFlags.count <= 4096 else { return nil }
        return .init(owners: owners.sorted(), flags: plan.candidateFlags.sorted(), references: refs.sorted(),
                     fullDEX: selected.contains(.videoDownload) ? [VKVideoDownload.payloadDEX] : nil)
    }

    public static func cleanupStaleWorkspaces(runtime: PatchRuntime = .desktop) -> CleanupResult { runtime.workspaces.sweep(base: runtime.workspaceBase) }
    static func command(_ path: String, _ args: [String], log: URL, temporaryDirectory: URL? = nil, captureOutput: Bool = true, onOutput: (String) -> Void = { _ in }) throws -> String {
        try DesktopCommandRunner().execute(path, args, log: log, temporaryDirectory: temporaryDirectory, captureOutput: captureOutput, onOutput: onOutput)
    }
    public static func run(input: URL, output: URL?, selected requested: Set<Patch>, tools: Tools, autoSelect: Bool = false, compatibleOnly: Bool = false, partialRules: Bool = false, scanWorkers: Int? = nil, arm64Only: Bool = false, nativeOptions: GISNativeOptions = [], dynamicNativeSHA: String? = nil, musicCleanup: Bool = false, musicIsolation: Bool = false, musicBlockStartup: Bool = false, musicPruning: Bool = false, musicGroupPruning: Bool = false, musicCompactOnly: Bool = false, musicMembersOnly: Bool = false, universalAds: Bool = false, approvedAdSHA: String? = nil, universalCategories: Set<UniversalModification> = [.banners], runtime: PatchRuntime = .desktop, progress: @escaping @Sendable (Event) -> Void) throws -> Report {
        try runtime.checkCancellation()
        if input.pathExtension.lowercased() == "apks" {
            guard !arm64Only, nativeOptions.isEmpty, dynamicNativeSHA == nil, !musicCleanup, !musicIsolation, !musicBlockStartup, !musicPruning, !musicGroupPruning, !musicCompactOnly, !musicMembersOnly, !universalAds, approvedAdSHA == nil else {
                throw PatchError("Оптимизация ARM64 и нативные патчи доступны для самостоятельного APK.")
            }
            return try runPackageSet(input: input, output: output, selected: requested, tools: tools,
                autoSelect: autoSelect, compatibleOnly: compatibleOnly, scanWorkers: scanWorkers, runtime: runtime, progress: progress)
        }
        func runSingleAPK(_ apk: URL) throws -> Report {
            try runAPK(input: apk, output: output, selected: requested, tools: tools,
                autoSelect: autoSelect, compatibleOnly: compatibleOnly, partialRules: partialRules, scanWorkers: scanWorkers,
                arm64Only: arm64Only, nativeOptions: nativeOptions, dynamicNativeSHA: dynamicNativeSHA, musicCleanup: musicCleanup, musicIsolation: musicIsolation, musicBlockStartup: musicBlockStartup, musicPruning: musicPruning, musicGroupPruning: musicGroupPruning, musicCompactOnly: musicCompactOnly, musicMembersOnly: musicMembersOnly, universalAds: universalAds, approvedAdSHA: approvedAdSHA, universalCategories: universalCategories, runtime: runtime, progress: progress)
        }
        if APKZipInput.matches(input) {
            progress(Event(step: 0, total: totalStages(analysis: output == nil), message: "Извлечение APK из ZIP…"))
            return try APKZipInput.withExtracted(input, runtime: runtime, use: runSingleAPK)
        }
        return try runSingleAPK(input)
    }

    private static func runAPK(input: URL, output: URL?, selected requested: Set<Patch>, tools: Tools,
                               autoSelect: Bool, compatibleOnly: Bool, partialRules: Bool = false, scanWorkers: Int?, arm64Only: Bool = false,
                               nativeOptions: GISNativeOptions = [], dynamicNativeSHA: String? = nil,
                               musicCleanup: Bool = false, musicIsolation: Bool = false, musicBlockStartup: Bool = false, musicPruning: Bool = false, musicGroupPruning: Bool = false, musicCompactOnly: Bool = false, musicMembersOnly: Bool = false, universalAds: Bool = false, approvedAdSHA: String? = nil, universalCategories: Set<UniversalModification> = [.banners], allowSplitBase: Bool = false, runtime: PatchRuntime, progress: @escaping @Sendable (Event) -> Void) throws -> Report {
        let fm = FileManager.default, analysis = output == nil, total = totalStages(analysis: analysis)
        progress(Event(step: 0, total: total, message: "Распознавание APK по манифесту…"))
        // Validate exact paths and detect case-insensitive collisions in one
        // central-directory pass; never reread the entire index just for this flag.
        let inventory = try APKArchive.read(input, requireCaseInsensitivePaths: false, detectCaseConflicts: true)
        let needsCaseSensitive = inventory.requiresCaseSensitiveWorkspace
        let identity = try APKInspector.identify(input)
        progress(Event(step: 0, total: total, message: "Структура APK: \(inventory.entries.count) файлов · \(inventory.dex.count) DEX · \(inventory.expandedSize / 1_048_576) МиБ распакованных данных.", kind: .activity))
        guard !identity.isSplit || allowSplitBase else { throw PatchError("Для split APK откройте набор APKS.") }
        let profile = ApplicationProfile(rawValue: identity.package)
        let adSHA: String?
        if universalAds {
            guard !identity.isSplit, requested.isEmpty, !autoSelect, !arm64Only, nativeOptions.isEmpty,
                  dynamicNativeSHA == nil, !musicCleanup, !musicIsolation, !musicBlockStartup, !musicPruning, !musicGroupPruning, !musicCompactOnly, !musicMembersOnly else {
                throw PatchError("Универсальный режим используется отдельно от пресетов и только для самостоятельного APK.")
            }
            progress(Event(step: 0, total: total, message: "Универсальный аудит: вычисление SHA-256 исходного APK…", kind: .activity))
            let digest: String
            do { digest = try GISNativePlan.digestFile(input) }
            catch { throw PatchError("Не удалось вычислить SHA-256 исходного APK: " + error.localizedDescription) }
            guard analysis || (!universalCategories.isEmpty && approvedAdSHA == digest) else { throw PatchError("Сначала выполните анализ этого APK. SHA-256 изменился или анализ отсутствует.") }
            adSHA = digest
        } else {
            guard profile != nil, approvedAdSHA == nil else { throw PatchError("Неподдерживаемое приложение: \(identity.package). Используйте универсальный режим.") }
            adSHA = nil
            if profile == .yandexBrowser && !analysis {
                try YandexBrowser1928364978Profile.validateModificationBuild(versionCode: identity.versionCode, strict: true)
            }
        }
        if musicMembersOnly && (!musicGroupPruning || musicCompactOnly) {
            throw PatchError("2ГИС: удаление приватных членов требует групповой изоляции и несовместимо с сокращением тел методов.")
        }
        if musicCompactOnly && !musicGroupPruning { throw PatchError("2ГИС: сокращение кода требует групповой изоляции SDK.") }
        if musicGroupPruning && !musicPruning {
            throw PatchError("2ГИС: групповое удаление требует пробного удаления SDK.")
        }
        if musicPruning {
            guard musicBlockStartup, !analysis,
                  try GISNativePlan.digestFile(input) == GISMusicPruning.sourceSHA else {
                throw PatchError("2ГИС: пробное удаление классов доступно только для точного исходного APK и полной изоляции «Звук».")
            }
        }
        if musicBlockStartup {
            guard musicIsolation, musicCleanup, identity.knownBuild, dynamicNativeSHA == nil,
                  GISNativePlan.matchesOriginal(inventory) else {
                throw PatchError("2ГИС: блокировка запуска SDK требует исходной проверенной сборки, изоляции интерфейса и отключения автозапуска.")
            }
        }
        if musicCleanup || musicIsolation {
            guard !analysis, profile == .gis, arm64Only, nativeOptions.contains(.zvukFlags) else {
                throw PatchError("2ГИС: очистка SDK требует выбранного нативного патча «Звук» и ARM64-only.")
            }
        }
        if dynamicNativeSHA != nil {
            guard !analysis, profile == .gis, arm64Only, !nativeOptions.isEmpty else {
                throw PatchError("2ГИС: динамический режим требует выбранных нативных патчей и ARM64-only APK.")
            }
        }
        let removedARM32: Set<String>
        if arm64Only && !analysis {
            guard profile == .gis else {
                throw PatchError("ARM64-оптимизация доступна только для 2ГИС.")
            }
            // An unknown APK version may reuse the exact audited library.
            // Check archive identity here and verify its full digest after decode.
            if !identity.knownBuild && dynamicNativeSHA == nil {
                try GISNativePlan(GISNativeOptions(rawValue: 63)).validateOriginal(inventory)
            }
            removedARM32 = try inventory.arm64Removal()
        } else { removedARM32 = [] }
        var nativePlan: GISNativePlan?
        if !nativeOptions.isEmpty {
            guard !analysis, profile == .gis, !removedARM32.isEmpty else {
                throw PatchError("Нативные патчи 2ГИС требуют режима «Только ARM64».")
            }
            if dynamicNativeSHA == nil {
                let plan = try GISNativePlan(nativeOptions)
                try plan.validateOriginal(inventory)
                nativePlan = plan
            } else { nativePlan = nil }
        } else { nativePlan = nil }
        let presetVersion = allowSplitBase || identity.isSplit ? nil : identity.versionCode
        let selected = profile?.selectionForOperation(requested: requested, autoSelect: autoSelect,
                                                      analysisOnly: analysis, versionCode: presetVersion) ?? requested
        if !universalAds {
            guard let profile, !selected.isEmpty, selected.isSubset(of: Set(profile.patches)) else {
                throw PatchError("Выберите подходящие модификации для приложения.")
            }
        }
        progress(Event(step: 0, total: total, message: "\(universalAds ? "Универсальный режим · " + identity.package : (profile?.title ?? identity.package)) · \(identity.versionName ?? "?") (\(identity.versionCode ?? "?"))"))
        if let output { guard input.resolvingSymlinksInPath().standardizedFileURL != output.resolvingSymlinksInPath().standardizedFileURL, output.pathExtension.lowercased() == "apk", !fm.fileExists(atPath: output.path) else { throw PatchError("Выходной APK должен иметь новое имя и не существовать.") } }
        var completed = 0
        func activity(_ message: String, scanned: Int? = nil, matches: Int? = nil) {
            progress(Event(step: completed, total: total, message: message, kind: .activity, scanned: scanned, matches: matches))
        }
        let manifestOnly = canAnalyzeManifestOnly(profile: profile, selected: selected,
            analysis: analysis, universal: universalAds, split: allowSplitBase || identity.isSplit)
        #if os(Android)
        let prepareBinaryWrite = !analysis && (profile == .vk || profile == .video) &&
            !universalAds && !allowSplitBase && !identity.isSplit
        #else
        let prepareBinaryWrite = false
        #endif
        let reviewedOwners = selectiveAnalysisOwners(profile: profile, selected: selected,
            analysis: analysis || prepareBinaryWrite, universal: universalAds, split: allowSplitBase || identity.isSplit)
        var binaryRules: BinaryRuleAudit?
        if let owners = reviewedOwners,
           let ids = BinaryRuleScanner.identities(selected: selected, owners: owners) {
            activity("DEX: предварительная проверка точных объявлений без Smali…")
            binaryRules = try BinaryRuleScanner.scan(apk: input, archive: inventory, identities: ids,
                prepareWrite: prepareBinaryWrite, cancellation: { try runtime.checkCancellation() }) { done,total in
                activity("DEX: разделы \(done)/\(total)")
            }
        }
        // Only complete declaration scans with independently classified
        // target bodies may replace Smali. Unsupported/ambiguous sites fall back.
        let binaryHits = binaryRules?.directHits
        let directAnalysis = analysis && (manifestOnly || binaryHits != nil)
        var directWriteReport: Report?
        var directWritePlan: [String:BinaryRuleAudit.WritePartition]?
        var directManifestSource: Data?
        var directManifestUpdated: Data?
        if prepareBinaryWrite, let binaryRules, let binaryHits, let profile {
            let ordered = profile.patches.filter { selected.contains($0) }
            let originalManifest = try APKInspector.readManifest(input)
            let manifestHits = selected.contains(.manifestPrivacy) ?
                try BinaryManifestPrivacy.plan(originalManifest,selected:[.manifestPrivacy]).hits : []
            let hits = (binaryHits + manifestHits).sorted { ($0.file,$0.target) < ($1.file,$1.target) }
            var candidate = Report(package:identity.package,analysisOnly:false,selected:ordered,
                hits:hits,scannedFiles:0,skippedFiles:0,versionName:identity.versionName,
                versionCode:identity.versionCode,candidates:[],compatibility:CompatibilityCatalog.assess(
                    selected:ordered,hits:hits,candidates:[],profile:profile,versionCode:identity.versionCode),strict:true)
            if partialRules { candidate.partialRuleMode = true }
            let approved = candidate.partialRuleMode == true ? Set(candidate.applicablePatches) :
                (candidate.canApply ? selected : compatibleOnly ? Set(candidate.compatiblePatches) : [])
            candidate.appliedPatches = ordered.filter { approved.contains($0) }
            if candidate.canPublish, let plan = binaryRules.writePlan(applied:approved) {
                directWriteReport = candidate
                directWritePlan = plan
                directManifestSource = originalManifest
                if approved.contains(.manifestPrivacy) {
                    directManifestUpdated = try BinaryManifestPrivacy.plan(originalManifest,selected:[.manifestPrivacy]).updated
                }
            }
        }
        let required: UInt64 = directAnalysis ? 64 * 1_048_576 :
            (analysis ? inventory.estimatedWorkspaceBytes - inventory.archiveSize * 3 : inventory.estimatedWorkspaceBytes)
        try APKArchive.checkSpace(runtime.workspaceBase.deletingLastPathComponent(), required: required)
        if let output {
            let folder = output.deletingLastPathComponent()
            guard fm.isWritableFile(atPath: folder.path),
                  (try? fm.destinationOfSymbolicLink(atPath: output.path)) == nil else {
                throw PatchError("Нет доступа к выходному каталогу или имя занято символьной ссылкой.")
            }
            try APKArchive.checkSpace(folder, required: inventory.archiveSize * 2)
        }
        let requiredTools = directAnalysis ? [runtime.unzip] :
            (analysis ? [tools.apktool, runtime.unzip] : [tools.apktool, tools.zipalign, tools.apksigner, tools.keytool, runtime.unzip])
        for path in requiredTools {
            guard runtime.isToolAvailable(path) else {
                throw PatchError("Отсутствует исполняемый инструмент: \(path.isEmpty ? "пустой путь" : path)")
            }
        }
        let workerLimit = ScanConcurrency.workers(requested: scanWorkers)
        let largestDEX = inventory.dex.compactMap { inventory.entries[$0]?.size }.max() ?? 0
        func javaJobs() -> Int {
            ScanConcurrency.adaptiveWorkers(limit: workerLimit, largestBytes: largestDEX,
                                            available: ScanConcurrency.availableMemory(), expansion: 4)
        }
        let jobs = javaJobs()
        if directAnalysis {
            activity("Быстрый анализ: только манифест и при необходимости бинарные таблицы DEX. Декомпиляция не требуется. Рабочее место: \(required / 1_048_576) МиБ.")
        } else {
            activity("Декомпиляция: до \(jobs)/\(workerLimit) потоков. Оценка рабочего места: \(required / 1_048_576) МиБ.")
        }
        activity("Проверка оставшихся рабочих каталогов…")
        let cleanup = runtime.workspaces.sweep(base: runtime.workspaceBase)
        activity("Автоочистка: удалено старых каталогов \(cleanup.removed), ошибок \(cleanup.failed).")
        let workspace = try runtime.workspaces.create(base: runtime.workspaceBase)
        defer {
            activity("Очистка временных файлов и кэша…")
            let ok = workspace.cleanup()
            activity(ok ? "Временные файлы и кэш удалены." : "Не удалось очистить рабочий каталог; повторная очистка при следующем запуске.")
            if ok && completed == total - 1 {
                completed = total
                progress(Event(step: total, total: total, message: "Все этапы завершены."))
            }
        }
        if needsCaseSensitive && !directAnalysis {
            activity("APK содержит имена, различающиеся регистром. Подготовка чувствительной к регистру рабочей области…")
        }
        let root = try workspace.processingRoot(caseSensitive: needsCaseSensitive && !directAnalysis, requiredBytes: required)
        if needsCaseSensitive && !directAnalysis {
            activity("Рабочая область проверена: имена с разным регистром сохраняются отдельно.")
        }
        let framework = root.appendingPathComponent("framework")
        let temp = root.appendingPathComponent("tmp")
        for dir in [framework, temp] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        func run(_ path: String, _ args: [String], _ step: Int, captureOutput: Bool = false) throws -> String {
            try runtime.checkCancellation()
            let tool = URL(fileURLWithPath: path).lastPathComponent
            activity("Запуск: \(tool)")
            let start = ProcessInfo.processInfo.systemUptime
            let result = try runtime.runner.execute(path, args, log: root.appendingPathComponent("step-\(step).log"), temporaryDirectory: temp, captureOutput: captureOutput) { text in
                progress(Event(step: completed, total: total, message: text, kind: .output))
            }
            try runtime.checkCancellation()
            activity("Завершён: \(tool) · \(Int(ProcessInfo.processInfo.systemUptime - start)) с")
            return result
        }
        func event(_ step: Int, _ message: String) {
            completed = step
            progress(Event(step: step, total: total, message: message))
        }
        if directAnalysis {
            // Validate the entire input just as in the normal pipeline, but
            // use the literal binary manifest directly. The shared Engine
            // still validates identity, catalog, and every selected rule.
            event(0, "Проверка CRC исходного APK…")
            activity(CPUAcceleration.description)
            _ = try run(runtime.unzip, ["-tq", input.path], -2)
            let decoded = root.appendingPathComponent("decoded", isDirectory: true)
            try fm.createDirectory(at: decoded, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            try APKInspector.readManifest(input).write(to: decoded.appendingPathComponent("AndroidManifest.xml"))
            event(1, "Структурный анализ AndroidManifest.xml…")
            var report = try Engine.inspect(root: decoded, selected: selected, analysisOnly: true,
                identity: identity, compatibleOnly: compatibleOnly, scanWorkers: scanWorkers,
                preserveResources: true) { scanned,matches,message in
                    activity(message, scanned: scanned, matches: matches)
                }
            try runtime.checkCancellation()
            if let binaryHits, let profile {
                let hits = (report.hits + binaryHits).sorted { ($0.file,$0.target) < ($1.file,$1.target) }
                report = Report(package:report.package,analysisOnly:true,selected:report.selected,hits:hits,
                    scannedFiles:report.scannedFiles,skippedFiles:report.skippedFiles,versionName:report.versionName,
                    versionCode:report.versionCode,candidates:report.candidates,
                    compatibility:CompatibilityCatalog.assess(selected:report.selected,hits:hits,candidates:report.candidates,
                        profile:profile,versionCode:report.versionCode),strict:true)
                activity("DEX: подтверждено бинарных условий \(binaryHits.count); Smali не создавались. CRC архива проверен.")
            } else {
                activity("Проверены все записи ZIP; Smali не создавались. Анализ ограничен выбранной категорией манифеста.")
            }
            report.binaryRuleAudit = binaryRules
            progress(Event(step: completed, total: total, message: report.diagnosticLines.joined(separator: "\n"), kind: .output))
            event(2, "Анализ завершён · " + report.analysisSummary)
            return report
        }
        event(0, "Проверка Java и инструментов…")
        activity(CPUAcceleration.description)
        do {
            if let check = runtime.toolchain.javaCheck(for: tools) {
                _ = try run(check, [], 0)
            }
            // Also verify the actual Apktool launcher (including custom paths).
            _ = try run(tools.apktool, ["v"], -1)
        } catch {
            throw PatchError("Не удалось запустить Java или Apktool. Проверьте совместимость инструментов с операционной системой.\n\(error.localizedDescription)")
        }
        activity("Проверка Java и Apktool пройдена.")
        #if os(Android)
        // The mobile decoder validates size and CRC of every ZIP entry,
        // including discarded resources, directories and signature files.
        // A failed decode cannot advance to inspection or publication.
        activity("Android: полная проверка CRC совмещена с декомпиляцией.")
        #else
        activity("Проверка CRC исходного APK…")
        _ = try run(runtime.unzip, ["-tq", input.path], -2)
        #endif
        let decoded = root.appendingPathComponent("decoded")
        let preserveResources = true
        activity("Быстрый режим: оригинальные ресурсы сохраняются. Манифест изменяется напрямую, без AAPT2.")
        event(0, "Декомпиляция APK…")
        var decodeArgs = ["d", "--jobs", String(jobs), "-p", framework.path, "-o", decoded.path]
        if preserveResources { decodeArgs.append("--no-res") }
        #if os(Android)
        // The mobile host can avoid writing opaque resources in a read-only
        // profile analysis. The mobile decoder still checks all entry CRCs.
        // GIS and universal audits depend on decoded native/resource files.
        if analysis && profile != .gis && !universalAds {
            decodeArgs.append("--analysis-only")
            activity("Android: анализ DEX и манифеста без распаковки неизменяемых ресурсов.")
            if let selection = mobileVideoSelection(profile:profile,selected:selected,
                    universal:universalAds,split:allowSplitBase || identity.isSplit) {
                let plan = temp.appendingPathComponent("analysis-video-selection.json")
                try JSONEncoder().encode(selection).write(to:plan,options:.atomic)
                decodeArgs += ["--analysis-plan",plan.path]
                activity("Android: анализ VK Видео с бинарным отбором классов; декомпилируются только цели и кандидаты выбранных правил.")
            } else if let owners = selectiveAnalysisOwners(profile: profile, selected: selected,
                analysis: analysis, universal: universalAds, split: allowSplitBase || identity.isSplit) {
                let plan = temp.appendingPathComponent("analysis-owners.json")
                try JSONEncoder().encode(owners.sorted()).write(to: plan, options: .atomic)
                decodeArgs += ["--analysis-owners", plan.path]
                activity("Android: точный анализ выбранных классов (до \(owners.count) имён); остальные тела не декомпилируются. Это не полный аудит всех классов.")
            }
        } else if prepareBinaryWrite &&
                    canAnalyzeManifestOnly(profile:profile,selected:selected,analysis:true,universal:false,split:false) {
            let plan = temp.appendingPathComponent("manifest-only-selection.json")
            try JSONEncoder().encode(MobileVideoSelection(owners:[],flags:[],references:[])).write(to:plan,options:.atomic)
            decodeArgs += ["--modify-plan",plan.path]
            activity("Android: только манифест; все DEX сохраняются без Smali.")
        } else if !analysis, let selection = mobileVideoSelection(profile:profile,selected:selected,
                    universal:universalAds,split:allowSplitBase || identity.isSplit) {
            let plan = temp.appendingPathComponent("modify-video-selection.json")
            try JSONEncoder().encode(selection).write(to:plan,options:.atomic)
            decodeArgs += ["--modify-plan",plan.path]
            activity("Android: бинарный отбор классов VK Видео · точные: \(selection.owners.count), группы ссылок: \(selection.references.count).")
        } else if !analysis, (profile == .vk || profile == .video),
                  let owners = selectiveAnalysisOwners(profile: profile, selected: selected,
                      analysis: true, universal: universalAds, split: allowSplitBase || identity.isSplit) {
            // Reviewed owner-local rules do not inspect any class outside
            // this set. Retain complete original DEX when no owner is present;
            // decode ALL classes in a partition containing even one owner.
            let plan = temp.appendingPathComponent("modify-owners.json")
            try JSONEncoder().encode(owners.sorted()).write(to: plan, options: .atomic)
            decodeArgs += ["--modify-owners",plan.path]
            activity("Android: выборочная декомпиляция разделов DEX по \(owners.count) целевым классам; остальные сохраняются побайтово.")
        }
        #endif
        decodeArgs.append(input.path)
        var usedSelectiveDesktop = false
        #if os(macOS)
        if let helper = runtime.toolchain.selectiveAnalysisTool(for: tools),
           runtime.isToolAvailable(helper),
           let owners = selectiveAnalysisOwners(profile: profile, selected: selected,
               analysis: analysis, universal: universalAds, split: allowSplitBase || identity.isSplit) {
            let plan = temp.appendingPathComponent("analysis-owners.txt")
            try owners.sorted().joined(separator: "\n").appending("\n").write(to: plan, atomically: true, encoding: .utf8)
            do {
                activity("macOS: выборочная декомпиляция по таблицам class_def DEX.")
                _ = try run(helper, [input.path, decoded.path, plan.path, String(jobs)], 1)
                try runtime.checkCancellation()
                guard fm.fileExists(atPath: decoded.appendingPathComponent("AndroidManifest.xml").path) else {
                    throw PatchError("Выборочный анализ не вернул манифест.")
                }
                usedSelectiveDesktop = true
            } catch {
                try runtime.checkCancellation()
                activity("Выборочный анализ недоступен для этого APK; полный путь Apktool.")
                if fm.fileExists(atPath: decoded.path) { try fm.removeItem(at: decoded) }
            }
        }
        #endif
        var usedBinaryWrite = false
        #if os(Android)
        if let plan = directWritePlan {
            let file = temp.appendingPathComponent("direct-dex-write.json")
            try JSONEncoder().encode(plan).write(to:file,options:.atomic)
            do {
                activity("Android: прямая модификация DEX без Smali; проверяется SHA-256 каждого раздела.")
                _ = try run(tools.apktool, ["d","--jobs",String(jobs),"-p",framework.path,"-o",decoded.path,
                    "--no-res","--binary-plan",file.path,input.path], 1)
                usedBinaryWrite = true
            } catch {
                try runtime.checkCancellation()
                // The host removes the incomplete project before returning.
                // Never reuse a partially written binary workspace.
                guard !fm.fileExists(atPath:decoded.path) else { throw error }
                activity("Прямой бинарный путь недоступен; выборочная декомпиляция.")
            }
        }
        #endif
        if !usedSelectiveDesktop && !usedBinaryWrite {
            _ = try run(tools.apktool, decodeArgs, 1)
        }
        if !identity.knownBuild && !removedARM32.isEmpty && dynamicNativeSHA == nil {
            activity("2ГИС: неизвестная версия APK; проверка SHA-256 исходной библиотеки…")
            _ = try GISNativePlan.verifiedSource(root: decoded)
        }
        if let dynamicNativeSHA {
            activity("2ГИС: повторная проверка динамических сигнатур и исходного SHA-256…")
            nativePlan = try GISDynamicNative.prepare(root: decoded, inventory: inventory, options: nativeOptions,
                approvedSHA: dynamicNativeSHA, temporary: root.appendingPathComponent("native-expected.so"))
            activity("2ГИС: рассчитан экспериментальный план. Совпадение сигнатур не подтверждает работу Android.")
        }
        event(1, usedBinaryWrite ? "Бинарные изменения записаны; Smali не создавались." :
            "Поиск в Smali: \(selected.count) категорий · \(RuleCatalog.entries.filter { selected.contains($0.patch) }.count) правил каталога; динамические точки подсчитываются при сканировании…")
        // The extra binary inventory is profile-independent, bounded, and
        // read-only. The ordinary structural analysis always runs in full.
        let dexGPU = analysis ? GPUDEXInventory(expected: inventory.dex.count, log: { activity($0) }) : nil
        var report: Report
        if usedBinaryWrite, let directWriteReport {
            let manifestURL = decoded.appendingPathComponent("AndroidManifest.xml")
            guard let directManifestSource,
                  try Data(contentsOf:manifestURL) == directManifestSource else {
                throw PatchError("Исходный манифест изменился после бинарного планирования.")
            }
            if let directManifestUpdated {
                try directManifestUpdated.write(to:manifestURL,options:.atomic)
                activity("Манифест: бинарные изменения записаны без AAPT2.")
            }
            report = directWriteReport
        } else if let adSHA {
            guard try GISNativePlan.digestFile(input) == adSHA else { throw PatchError("Исходный APK изменился во время декомпиляции.") }
            let expected = try UniversalAds.expected(apk: input, archive: inventory,
                retainDEX: { size in dexGPU?.eligible(size) ?? false },
                observeDEX: { name, data in dexGPU?.observe(name, data: data) })
            activity("DEX: количество классов проверено по заголовкам с полным CRC; временные копии не создавались.")
            activity("Универсальный анализ рекламы, SDK и признаков сбора данных…")
            let ads = try UniversalAds.run(root: decoded, expected: expected, identity: identity, sha: adSHA, apply: !analysis, categories: analysis ? Set(UniversalModification.allCases) : universalCategories, archive: inventory, sourceAPK: input, nativeProgress: { done,total in
                activity("Приватность: нативные библиотеки и ресурсы \(done)/\(total)")
            }) { done, total in
                activity("Универсальная реклама: \(done)/\(total) классов", scanned: done)
            }
            report = Report(package: identity.package, analysisOnly: analysis, selected: [], hits: [],
                            scannedFiles: ads.scannedFiles, skippedFiles: 0, versionName: identity.versionName,
                            versionCode: identity.versionCode, candidates: [], compatibility: [], strict: true)
            report.universalAds = ads
        } else {
            var neutralDirectories = Set<String>()
            if !analysis, (profile == .vk || profile == .video), !selected.isDisjoint(with: [.music, .video]) {
                activity("Проверка лимитов ссылок методов DEX…")
                neutralDirectories = try DEXListReferenceBudget.directories(apk: input, inventory: inventory) {
                    try runtime.checkCancellation()
                }
                if !neutralDirectories.isEmpty {
                    activity("DEX: существующий конструктор пустого списка будет использован в " + neutralDirectories.sorted().joined(separator: ", ") + ".")
                }
            }
            report = try Engine.inspect(root: decoded, selected: selected, analysisOnly: analysis, identity: identity, compatibleOnly: compatibleOnly, partialRules: partialRules, scanWorkers: scanWorkers, preserveResources: preserveResources, allowSplitBase: allowSplitBase, referenceNeutralListDirectories: neutralDirectories) { scanned, matches, message in
                activity(message, scanned: scanned, matches: matches)
            }
        }
        report.binaryRuleAudit = binaryRules
        if let dexGPU {
            if !universalAds {
                try dexGPU.scan(apk: input, archive: inventory) { try runtime.checkCancellation() }
            }
            report.gpuDEXAudit = dexGPU.result
        }
        if !allowSplitBase && (profile == .maxMessenger || (!analysis && report.canPublish)) {
            activity("Проверка сертификатов исходного APK…")
            report.sourceSigning = APKSigningAudit.read(input, tools: tools, log: root.appendingPathComponent("source-signing.log"), runtime: runtime)
        }
        if profile == .maxMessenger && !allowSplitBase {
            if analysis {
                activity("MAX: инвентаризация именованных SDK и компонентов манифеста…")
                report.maxPrivacyAudit = MAXPrivacyScanner.inspect(input, archive: inventory)
                report.maxMethodAudit = try MAXMethodAudit.inspect(input)
            }
        }
        if profile == .gis && analysis && !universalAds {
            activity("2ГИС: поиск нативных ключей конфигурации и ссылок ARM64…")
            report.gisNativeAudit = GISNativeScanner.audit(root: decoded, inventory: inventory)
            activity("2ГИС: инвентаризация классов и прямых зависимостей SDK «Звук»…")
            let music = GISMusicDEX.inventory(apk: input, archive: inventory)
            report.gisMusicInventory = music
            activity("2ГИС: поиск строковых ссылок SDK в нативных библиотеках и ресурсах…")
            let binary = GISMusicBinaryScanner.scan(root: decoded, archive: inventory, gpuLog: { activity($0) }) { done, total in
                activity("Звук: нативные файлы и ресурсы \(done)/\(total)")
            }
            report.gisMusicBinaryAudit = binary
            activity("2ГИС: разбор resources.arsc и связей идентификаторов SDK…")
            let resourceTable = GISResourceTable.audit(apk: input, archive: inventory)
            report.gisResourceAudit = resourceTable
            activity("2ГИС: поиск ID ресурсов в DEX и бинарных XML…")
            report.gisResourceReferences = GISResourceReferences.scan(apk: input, archive: inventory, root: decoded, table: resourceTable) { done, total in
                activity("Звук: ресурсы \(done)/\(total)")
            }
            activity("2ГИС: граф ссылок SDK по всем Smali-файлам…")
            report.gisMusicGraph = GISMusicGraphScanner.scan(root: decoded, inventory: music, binary: binary) { count in
                activity("Звук: проверено \(count)/\(music.dex.reduce(0) { $0 + $1.classCount }) классов")
            }
            if let audit = report.gisNativeAudit {
                activity(audit.error == nil ? "2ГИС: найдено \(audit.found)/\(audit.features.count) ключей, \(audit.referenced) со ссылками." : "2ГИС: нативная диагностика не завершена. Подробности в отчёте.")
            }
        }
        progress(Event(step: completed, total: total, message: report.diagnosticLines.joined(separator: "\n"), kind: .output))
        event(2, analysis ? "Анализ завершён · " + report.analysisSummary :
            report.canPublish ? (universalAds ? "Пересборка APK · изменено \((report.universalAds?.changedCalls ?? 0) + (report.universalAds?.startup?.changed ?? 0)) точек…" : "Пересборка APK · \(report.appliedPatches?.count ?? 0) из \(report.selected.count) категорий…") : "Совместимость не подтверждена. APK не создан.")
        try runtime.checkCancellation()
        guard let output, report.canPublish else { return report }
        let maxOriginal = profile == .maxMessenger && !allowSplitBase && !universalAds
            ? try MAXDEXVerification.snapshot(apk: input, archive: inventory, fullInventory: true) : nil
        let unsigned = root.appendingPathComponent("unsigned.apk"), aligned = root.appendingPathComponent("aligned.apk"), signed = root.appendingPathComponent("signed.apk")
        var pruneSource: GISMusicPruning.Snapshot?
        var pruneBinary: GISMusicBinaryAudit?
        if musicPruning {
            pruneSource = try GISMusicPruning.snapshot(apk: input, archive: inventory, collectMethods: true)
            pruneBinary = GISMusicBinaryScanner.scan(root: decoded, archive: inventory) { done, total in
                activity("Звук: проверка нативных файлов и ресурсов \(done)/\(total)")
            }
        }
        if !removedARM32.isEmpty {
            let directory = decoded.appendingPathComponent("lib/armeabi-v7a", isDirectory: true)
            let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw PatchError("ARM64: неверный каталог библиотек.") }
            let actual = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard Set(actual.map { "lib/armeabi-v7a/" + $0.lastPathComponent }) == removedARM32 else {
                throw PatchError("ARM64: набор декомпилированных библиотек отличается от исходного.")
            }
            for url in actual {
                let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard info.isRegularFile == true, info.isSymbolicLink != true else { throw PatchError("ARM64: небезопасный файл библиотеки.") }
            }
            try fm.removeItem(at: directory)
            let bytes = removedARM32.reduce(UInt64(0)) { $0 + (inventory.entries[$1]?.size ?? 0) }
            activity("ARM64: исключено \(removedARM32.count) библиотек ARM32 · \(bytes / 1_048_576) МиБ распакованных данных. ARM64 сохранён.")
        }
        if let nativePlan {
            activity("2ГИС: проверка SHA-256 и точечных ARM64-инструкций…")
            try nativePlan.apply(root: decoded)
            activity("2ГИС: изменено \(nativePlan.edits.count) ARM64-инструкций. SHA-256 соответствует плану.")
        }
        if musicIsolation {
            guard nativePlan?.options.contains(.zvukFlags) == true else { throw PatchError("2ГИС: нативный патч «Звук» не применён.") }
            activity("2ГИС: изоляция музыкального интерфейса и deeplink…")
            let isolated = try GISMusicIsolation.apply(root: decoded, blockStartup: musicBlockStartup)
            report.gisMusicIsolation = isolated
            activity("2ГИС: изолировано \(isolated.changedMethods + isolated.alreadyIsolated)/\(isolated.methods.count) методов «Звук».")
        }
        if musicCleanup {
            guard nativePlan?.options.contains(.zvukFlags) == true else { throw PatchError("2ГИС: нативный патч «Звук» не применён.") }
            activity("2ГИС: отключение автозапуска SDK и удаление отладочных номеров строк…")
            let cleanup = try GISMusicCleanup.apply(root: decoded)
            report.gisMusicCleanup = cleanup
            activity("2ГИС: SDK — \(cleanup.filesChanged)/\(cleanup.sdkFiles) файлов; удалено \(cleanup.debugLinesRemoved) директив .line; автозапуск: \(cleanup.initializerRemoved ? "удалён" : "отсутствовал").")
        }
        if musicPruning {
            guard let original = pruneSource, let binary = pruneBinary else { throw PatchError("2ГИС: отсутствует исходный граф.") }
            activity("2ГИС: пробное удаление пустых интерфейсов SDK после изоляции…")
            let extraRoots = musicGroupPruning ? try GISMusicGroupPruning.additionalRoots(apk: input, archive: inventory,
                candidates: Set(original.classes.filter(GISMusicGroupPruning.allowed))) : []
            let result = try GISMusicPruning.apply(root: decoded, original: original, binary: binary,
                grouped: musicGroupPruning, extraRoots: extraRoots, compactOnly: musicCompactOnly, membersOnly: musicMembersOnly) { count in
                activity("Звук: повторно проверено \(count)/\(original.classes.count) классов")
            }
            report.gisMusicPruning = result
            if let members = result.memberAudit { for line in members.lines { activity(line) } }
            if let memberRemoval = result.memberRemoval {
                for line in memberRemoval.lines { activity(line) }
            } else if let compact = result.compaction {
                activity("Звук: сокращено \(compact.methods.count) методов в \(compact.changedClasses) классах; сохранены все объявления. Экономия Smali: \(compact.smaliBytesSaved) байт.")
            } else {
                activity("Звук: удалено \(result.removed.count)/\(result.considered) классов, сохранено \(result.retained.count); групп \(result.groups?.count ?? 0).")
            }
        }
        let markerRemoved = Set(report.universalAds?.markerPruning?.removed ?? [])
        var universalOriginal = universalAds && markerRemoved.isEmpty ? try UniversalDEXStructure.snapshot(apk:input,archive:inventory,bodyPlan:report.universalAds?.bodyPlan,projectLocalEdits:true) : nil
        if !markerRemoved.isEmpty {
            guard let delta = report.universalAds?.declarationDelta,delta.added.isEmpty,delta.removed.isEmpty else {
                throw PatchError("Очистка SDK не может совмещаться с изменением членов сохранённых классов.")
            }
        }
        var markerOriginal = markerRemoved.isEmpty ? nil : try UniversalSDKUtilityClass.snapshot(apk:input,archive:inventory)
        let expectedManifest = try Data(contentsOf: decoded.appendingPathComponent("AndroidManifest.xml"))
        var unchangedDEX = Set<String>()
        let writtenBinaryDEX = usedBinaryWrite ? Set((directWritePlan ?? [:]).filter { !$0.value.methods.isEmpty }.keys) : []
        if (profile == .vk || profile == .video) && !universalAds {
            // VK/VK Video catalog edits have an exact applied hit inventory. GIS and universal modes
            // can have additional edits outside the ordinary hit inventory.
            if usedBinaryWrite {
                unchangedDEX = inventory.dex.subtracting(writtenBinaryDEX)
            } else {
                unchangedDEX = try SelectiveDEXRebuild.unchanged(dex: inventory.dex, hits: report.hits,
                    applied: Set(report.appliedPatches ?? []))
            }
            activity("DEX: пересборка \(inventory.dex.count - unchangedDEX.count)/\(inventory.dex.count); оригиналы без изменений: \(unchangedDEX.count).")
            try SelectiveDEXRebuild.stage(unchangedDEX, original: input, inventory: inventory, decoded: decoded) {
                try runtime.checkCancellation()
            }
        }
        let rawCommand = runtime.toolchain.rebuildCommand(for: tools)
        let rebuildJobs = javaJobs()
        activity("Пересборка: до \(rebuildJobs)/\(workerLimit) потоков с учётом памяти.")
        _ = try run(tools.apktool, [rawCommand, "--jobs", String(rebuildJobs), "-p", framework.path, "-o", unsigned.path, decoded.path], 3)
        guard try APKInspector.readManifest(unsigned) == expectedManifest else { throw PatchError("Пересборка изменила бинарный манифест.") }
        activity("Проверка сохранности файлов и DEX после пересборки…")
        let unsignedInventory = try APKArchive.read(unsigned, requireCaseInsensitivePaths:false)
        try SelectiveDEXRebuild.verify(unchangedDEX, apk: unsigned, original: inventory, rebuilt: unsignedInventory, decoded: decoded) {
            try runtime.checkCancellation()
        }
        try SelectiveDEXRebuild.verifyStaged(writtenBinaryDEX,apk:unsigned,rebuilt:unsignedInventory,decoded:decoded) {
            try runtime.checkCancellation()
        }
        if !writtenBinaryDEX.isEmpty { activity("DEX: \(writtenBinaryDEX.count) бинарно изменённых разделов побайтово подтверждены (unsigned).") }
        if !unchangedDEX.isEmpty { activity("DEX: \(unchangedDEX.count) оригиналов побайтово подтверждены (unsigned).") }
        try inventory.verifyRebuilt(unsignedInventory, preserveResources: preserveResources, allowManifestChange: FeatureManifest.canChangeManifest(report.appliedPatches) || report.gisMusicCleanup?.initializerRemoved == true || report.universalAds?.manifestChanged == true, removedARM32: removedARM32, nativePlan: nativePlan)
        if let original = markerOriginal {
            let rebuilt = try UniversalSDKUtilityClass.snapshot(apk:unsigned,archive:unsignedInventory)
            try UniversalSDKUtilityClass.verify(original:original,rebuilt:rebuilt,removed:markerRemoved)
            try UniversalSDKResourcePruning.verifyPreserved(original:input,rebuilt:unsigned,archive:inventory)

            activity("SDK: проверен точный состав DEX и отсутствие удалённых типов (unsigned).")
        }
        if let result = report.gisMusicPruning, let original = pruneSource {
            let rebuilt = try GISMusicPruning.snapshot(apk: unsigned, archive: unsignedInventory, collectMethods: true)
            try GISMusicPruning.verify(rebuilt, original: original, removed: Set(result.removed), grouped: result.groups != nil)
            if let removal = result.memberRemoval {
                try GISMusicMemberPruning.verify(removal, original: original, actual: rebuilt, groups: result.groups ?? [])
            } else {
                try GISMusicMembers.verify(original: original, actual: rebuilt, removed: Set(result.removed), changed: Set(result.compaction?.methods ?? []))
            }
            if let compact = result.compaction {
                try GISMusicCompaction.verify(original: original.methods, actual: rebuilt.methods, changed: compact.methods, groups: result.groups ?? [])
            }
            if result.groups != nil {
                let resourceTable = GISResourceTable.audit(apk: unsigned, archive: inventory)
                report.gisResourceAudit = resourceTable
                activity("2ГИС: повторный анализ ID ресурсов в оставшихся DEX…")
                let references = GISResourceReferences.scan(apk: unsigned, archive: unsignedInventory, root: decoded, table: resourceTable) { done, total in
                    activity("Звук: ресурсы после удаления \(done)/\(total)")
                }
                report.gisResourceReferences = references
                for line in references.lines { activity(line) }
            }
        }
        let rebuiltIdentity = try APKInspector.identify(unsigned)
        guard rebuiltIdentity == identity else { throw PatchError("После пересборки изменились пакет, версия или split-статус APK.") }
        event(3, "Пересборка завершена. Выравнивание…")
        _ = try run(tools.zipalign, ["-P", "16", "-f", "4", unsigned.path, aligned.path], 4)
        event(4, "Подготовка локального тестового ключа…")
        let key = try runtime.signingKey()
        let keyDir = key.deletingLastPathComponent()
        try fm.createDirectory(at: keyDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if !fm.fileExists(atPath: key.path) {
            let tempKey = keyDir.appendingPathComponent(UUID().uuidString + ".p12")
            defer { try? fm.removeItem(at: tempKey) }
            _ = try run(tools.keytool, ["-genkeypair", "-keystore", tempKey.path, "-storetype", "PKCS12", "-storepass", "android", "-keypass", "android", "-alias", "vkpatch", "-keyalg", "RSA", "-keysize", "2048", "-validity", "10000", "-dname", "CN=Local APK Test"], 5)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tempKey.path)
            do { try fm.moveItem(at: tempKey, to: key) } catch { if !fm.fileExists(atPath: key.path) { throw error } }
        }
        event(5, "Подпись APK…")
        _ = try run(tools.apksigner, ["sign", "--ks", key.path, "--ks-key-alias", "vkpatch", "--ks-pass", "pass:android", "--key-pass", "pass:android", "--out", signed.path, aligned.path], 6)
        event(6, "Проверка подписи и выравнивания…")
        let signingOutput = try run(tools.apksigner, ["verify", "--verbose", "--print-certs", signed.path], 7, captureOutput: true)
        // All standalone APKs get the same certificate comparison, not only MAX.
        if !allowSplitBase {
            do { report.resultSigning = try APKSigningAudit.parseVerified(signingOutput) }
            catch { report.resultSigning = .init(verified: false, currentSigners: [], error: error.localizedDescription) }
            if let resultSigning = report.resultSigning, report.sourceSigning?.sameCurrentSigners(as: resultSigning) == false {
                activity("Сертификаты исходного и итогового APK различаются. Обновить установленный оригинал этим APK нельзя; требуется совместимая подпись. Данные не удалялись.")
            }
        }
        _ = try run(tools.zipalign, ["-c", "-P", "16", "4", signed.path], 8)
        activity("Проверка CRC всех записей готового APK…")
        _ = try run(runtime.unzip, ["-tq", signed.path], 9)
        let signedInventory = try APKArchive.read(signed, requireCaseInsensitivePaths:false)
        try SelectiveDEXRebuild.verify(unchangedDEX, apk: signed, original: inventory, rebuilt: signedInventory, decoded: decoded) {
            try runtime.checkCancellation()
        }
        try SelectiveDEXRebuild.verifyStaged(writtenBinaryDEX,apk:signed,rebuilt:signedInventory,decoded:decoded) {
            try runtime.checkCancellation()
        }
        if !writtenBinaryDEX.isEmpty { activity("DEX: \(writtenBinaryDEX.count) бинарно изменённых разделов побайтово подтверждены (signed).") }
        if !unchangedDEX.isEmpty { activity("DEX: \(unchangedDEX.count) оригиналов побайтово подтверждены (signed).") }
        try inventory.verifyRebuilt(signedInventory, preserveResources: preserveResources, allowManifestChange: FeatureManifest.canChangeManifest(report.appliedPatches) || report.gisMusicCleanup?.initializerRemoved == true || report.universalAds?.manifestChanged == true, removedARM32: removedARM32, nativePlan: nativePlan)
        if let original = markerOriginal {
            let rebuilt = try UniversalSDKUtilityClass.snapshot(apk:signed,archive:signedInventory)
            try UniversalSDKUtilityClass.verify(original:original,rebuilt:rebuilt,removed:markerRemoved)
            try UniversalSDKResourcePruning.verifyPreserved(original:input,rebuilt:signed,archive:inventory)

            report.universalAds?.finalDEXStructure = .init(classes:rebuilt.classes.count,fields:rebuilt.fields.count,
                methods:rebuilt.methods.count,addedMethods:0,removedMethods:original.methods.count-rebuilt.methods.count,
                removedClasses:markerRemoved.count)
            activity("SDK: проверен точный состав DEX и отсутствие удалённых типов (signed).")
        }
        markerOriginal = nil
        if let result = report.gisMusicPruning, let original = pruneSource {
            let rebuilt = try GISMusicPruning.snapshot(apk: signed, archive: signedInventory, collectMethods: true)
            try GISMusicPruning.verify(rebuilt, original: original, removed: Set(result.removed), grouped: result.groups != nil)
            if let removal = result.memberRemoval {
                try GISMusicMemberPruning.verify(removal, original: original, actual: rebuilt, groups: result.groups ?? [])
            } else {
                try GISMusicMembers.verify(original: original, actual: rebuilt, removed: Set(result.removed), changed: Set(result.compaction?.methods ?? []))
            }
            if let compact = result.compaction {
                try GISMusicCompaction.verify(original: original.methods, actual: rebuilt.methods, changed: compact.methods, groups: result.groups ?? [])
            }
            activity("2ГИС: подтверждены классы, поля, методы, флаги, наследование и отсутствие удалённых типов в DEX.")
        }
        pruneSource = nil
        if let original = universalOriginal {
            activity("Универсальный режим: проверка объявлений подписанного DEX…")
            guard let delta = report.universalAds?.declarationDelta else {
                throw PatchError("Универсальный режим: отсутствует план изменений объявлений.")
            }
            let rebuilt = try UniversalDEXStructure.snapshot(apk:signed,archive:signedInventory,bodyPlan:report.universalAds?.bodyPlan)
            let invokePlan = report.universalAds?.invokePlan
            let bodyPlan = report.universalAds?.bodyPlan
            let verifiedStructure = try UniversalDEXStructure.verify(original:original,rebuilt:rebuilt,
                removedClasses:markerRemoved,delta:delta,invokePlan:invokePlan,bodyPlan:bodyPlan)
            report.universalAds?.finalDEXStructure = verifiedStructure
        }
        universalOriginal = nil
        if let maxOriginal {
            activity("MAX: проверка всех объявлений классов, полей, методов и выбранных тел в подписанном DEX…")
            let rebuilt = try MAXDEXVerification.snapshot(apk: signed, archive: signedInventory, fullInventory: true)
            report.maxDEXVerification = try MAXDEXVerification.verify(original: maxOriginal, rebuilt: rebuilt,
                selected: Set(report.appliedPatches ?? []))
            if let verification = report.maxDEXVerification { activity(verification.lines.joined(separator: "\n")) }
        }
        let signedManifest = try APKInspector.readManifest(signed)
        if maxOriginal != nil {
            report.maxManifestVerification = try MAXManifestVerification.verify(
                original: APKInspector.readManifest(input), rebuilt: signedManifest,
                selected: Set(report.appliedPatches ?? []))
            if let verification = report.maxManifestVerification { activity(verification.lines.joined(separator: "\n")) }
        }
        guard signedManifest == expectedManifest, try APKInspector.parse(signedManifest) == identity else { throw PatchError("Проверка итогового манифеста не пройдена.") }
        if let nativePlan {
            activity("2ГИС: проверка SHA-256 библиотеки в подписанном APK…")
            try nativePlan.verifyAPK(signed, temporary: root.appendingPathComponent("native-verify.so"))
            report.gisNativeOptions = nativePlan.options
            report.gisNativeVerification = GISNativeVerification(dynamic: nativePlan.dynamic,
                sourceSHA256: nativePlan.sourceSHA, resultSHA256: nativePlan.sha,
                instructionCount: nativePlan.edits.count)
            activity("2ГИС: итоговый SHA-256 нативной библиотеки подтверждён: \(nativePlan.sha)")
        }
        if !removedARM32.isEmpty { report.arm64Only = true }
        activity("Сохранность содержимого подтверждена. APK подписан локальным ключом; обновление оригинала с другой подписью невозможно.")
        // Publish only after verification. Move a staged file within the destination directory.
        activity("Сохранение проверенного APK…")
        let staged = output.deletingLastPathComponent().appendingPathComponent(".vkpatch-" + UUID().uuidString + ".apk")
        defer { try? fm.removeItem(at: staged) }
        try runtime.checkCancellation()
        try fm.copyItem(at: signed, to: staged)
        try runtime.checkCancellation()
        try fm.moveItem(at: staged, to: output)
        if !removedARM32.isEmpty {
            let size = ((try? fm.attributesOfItem(atPath: output.path))?[.size] as? NSNumber)?.uint64Value ?? 0
            activity("Размер ARM64 APK: \(size / 1_048_576) МиБ; исходный: \(inventory.archiveSize / 1_048_576) МиБ.")
        }
        event(7, "Готово: \(output.lastPathComponent)")
        return report
    }
    private static func runPackageSet(input: URL, output: URL?, selected: Set<Patch>, tools: Tools,
                                      autoSelect: Bool, compatibleOnly: Bool, scanWorkers: Int?, runtime: PatchRuntime,
                                      progress: @escaping @Sendable (Event) -> Void) throws -> Report {
        let fm = FileManager.default
        let total = totalStages(analysis: output == nil)
        if let output {
            guard output.isFileURL, output.pathExtension.lowercased() == "apks",
                  !fm.fileExists(atPath: output.path),
                  (try? fm.destinationOfSymbolicLink(atPath: output.path)) == nil else {
                throw PatchError("Выберите новое имя для выходного APKS.")
            }
        }
        progress(Event(step: 0, total: total, message: "Проверка состава APKS…"))
        return try APKPackageSet.withExtracted(input, workspaceBase: runtime.workspaceBase, workspaces: runtime.workspaces) { package in
            let root = package.workspace
            let staging = root.appendingPathComponent("signed-members", isDirectory: true)
            try fm.createDirectory(at: staging, withIntermediateDirectories: false)
            let baseOutput = staging.appendingPathComponent(package.base.url.lastPathComponent)
            progress(Event(step: 0, total: total, message: "Найден базовый APK и \(package.configurations.count) конфигурационных APK.", kind: .activity))
            let profile = package.presentationIdentity.profile
            let baseSelection = profile?.selectionForOperation(requested: selected, autoSelect: autoSelect,
                                                               analysisOnly: output == nil) ?? selected
            let report = try runAPK(input: package.base.url, output: output == nil ? nil : baseOutput,
                selected: baseSelection, tools: tools, autoSelect: false, compatibleOnly: compatibleOnly,
                scanWorkers: scanWorkers, allowSplitBase: !package.configurations.isEmpty, runtime: runtime) { event in
                    if output == nil || event.step < total - 1 { progress(event) }
                }
            guard let output, report.canPublish else { return report }
            func log(_ name: String, _ path: String, _ args: [String]) throws -> String {
                try runtime.checkCancellation()
                return try runtime.runner.execute(path, args, log: root.appendingPathComponent(name + ".log"), temporaryDirectory: nil, captureOutput: true, onOutput: { _ in })
            }
            func fingerprints(_ url: URL, label: String) throws -> Set<String> {
                let info = try log(label, tools.apksigner, ["verify", "--print-certs", url.path])
                let digests = Set(info.split(whereSeparator: \.isNewline).compactMap { line -> String? in
                    guard line.hasPrefix("Signer #"), let suffix = line.range(of: " certificate SHA-256 digest: ") else { return nil }
                    let value = line[suffix.upperBound...].trimmingCharacters(in: .whitespaces)
                    return value.count == 64 && value.allSatisfy(\.isHexDigit) ? value.lowercased() : nil
                })
                guard digests.count == 1 else { throw PatchError("Не удалось однозначно определить сертификат APK.") }
                return digests
            }
            let key = try runtime.signingKey()
            let sourceCerts = try package.configurations.isEmpty ? [] : fingerprints(package.base.url, label: "source-base")
            let outputCerts = try package.configurations.isEmpty ? [] : fingerprints(baseOutput, label: "signed-base")
            var members = [baseOutput]
            for (index, member) in package.configurations.enumerated() {
                progress(Event(step: total - 2, total: total,
                    message: "Конфигурационные APK: \(index + 1)/\(package.configurations.count) · \(member.url.lastPathComponent)", kind: .activity))
                guard try fingerprints(member.url, label: "source-split-\(index)") == sourceCerts else {
                    throw PatchError("Оригинальные APK в наборе подписаны разными сертификатами.")
                }
                let aligned = root.appendingPathComponent("aligned-split-\(index).apk")
                let signed = staging.appendingPathComponent(member.url.lastPathComponent)
                _ = try log("align-split-\(index)", tools.zipalign, ["-P", "16", "-f", "4", member.url.path, aligned.path])
                _ = try log("sign-split-\(index)", tools.apksigner, ["sign", "--ks", key.path,
                    "--ks-key-alias", "vkpatch", "--ks-pass", "pass:android", "--key-pass", "pass:android",
                    "--out", signed.path, aligned.path])
                guard try fingerprints(signed, label: "signed-split-\(index)") == outputCerts else {
                    throw PatchError("Переподписанные APK получили разные сертификаты.")
                }
                _ = try log("check-split-\(index)", tools.zipalign, ["-c", "-P", "16", "4", signed.path])
                try member.inventory.verifyRebuilt(APKArchive.read(signed, requireCaseInsensitivePaths: false, content: .resourceSplit), preserveResources: true)
                members.append(signed)
            }
            progress(Event(step: total - 1, total: total, message: "Упаковка APKS…"))
            let staged = output.deletingLastPathComponent().appendingPathComponent(".vkpatch-\(UUID().uuidString).apks")
            defer { try? fm.removeItem(at: staged) }
            _ = try log("pack", runtime.zip, ["-0", "-q", "-j", staged.path] + members.map(\.path))
            _ = try log("verify-package", runtime.unzip, ["-tq", staged.path])
            let packed = try APKArchive.read(staged, content: .packageSet)
            guard Set(packed.entries.keys) == Set(members.map(\.lastPathComponent)) else {
                throw PatchError("Состав собранного APKS отличается от проверенного набора.")
            }
            try runtime.checkCancellation()
            try fm.moveItem(at: staged, to: output)
            progress(Event(step: total, total: total, message: "Готово: \(output.lastPathComponent)"))
            return report
        }
    }

}
