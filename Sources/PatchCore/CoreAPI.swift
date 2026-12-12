import Foundation

/// Versioned, UI-independent request. Missing optional fields use Pipeline defaults.
public struct CoreRunRequest: Codable, Sendable {
    public var input: String
    public var output: String?
    public var selected: Set<Patch>
    public var tools: Tools
    public var autoSelect: Bool?
    public var compatibleOnly: Bool?
    public var partialRules: Bool?
    public var scanWorkers: Int?
    public var arm64Only: Bool?
    public var nativeOptions: GISNativeOptions?
    public var nativeOptionIDs: Set<String>?
    public var dynamicNativeSHA: String?
    public var musicCleanup: Bool?
    public var musicIsolation: Bool?
    public var musicBlockStartup: Bool?
    public var musicPruning: Bool?
    public var musicGroupPruning: Bool?
    public var musicCompactOnly: Bool?
    public var musicMembersOnly: Bool?
    public var binaryDEXOnly: Bool?
    public var universalAds: Bool?
    public var approvedAdSHA: String?
    public var universalCategories: Set<UniversalModification>?

    public init(input: String, output: String? = nil, selected: Set<Patch> = [], tools: Tools) {
        self.input = input; self.output = output; self.selected = selected; self.tools = tools
    }
}

public enum CoreAPI {
    public static let version = 1

    public struct Request: Codable, Sendable {
        public var version: Int
        public var operation: String
        public var input: String?
        public var run: CoreRunRequest?
        public var selection: SelectionRequest?
        public var releaseMetadata: String?
        public init(operation: String, input: String? = nil, run: CoreRunRequest? = nil, version: Int = CoreAPI.version, selection: SelectionRequest? = nil) {
            self.version = version; self.operation = operation; self.input = input; self.run = run; self.selection = selection
        }
    }

    public struct Response: Codable, Sendable {
        public let version: Int
        public let ok: Bool
        public let error: String?
        public let identity: APKIdentity?
        public let report: Report?
        public let profiles: [Profile]?
        public var tools: Tools? = nil
        public var selected: [Patch]? = nil
        public var preview: Preview? = nil
        public var cleanup: Cleanup? = nil
        public var summary: ReportSummary? = nil
        public var checks: [ToolCheck]? = nil
        public var knownBuild: Bool? = nil
        public var release: StudioRelease? = nil
    }

    /// Display-ready values computed by the same policy as the macOS studio.
    public struct ReportSummary: Codable, Sendable {
        public let analysisSummary: String
        public let canApply: Bool
        public let canPublish: Bool
        public let compatiblePatches: [Patch]
        public let excludedPatches: [Patch]
        public let signingLines: [String]
        public let diagnosticLines: [String]
        public let diagnosticLineCount: Int
        public let compatibility: [CompatibilitySummary]
        public let universal: UniversalSummary?
        public let gisDynamicSHA: String?
        public init(_ report: Report) {
            analysisSummary = report.analysisSummary
            canApply = report.canApply
            canPublish = report.canPublish
            compatiblePatches = report.compatiblePatches
            excludedPatches = report.excludedPatches
            signingLines = report.signingLines
            let diagnostics = report.diagnosticLines
            diagnosticLines = Array(diagnostics.prefix(500))
            diagnosticLineCount = diagnostics.count
            let hits = Dictionary(grouping: report.hits, by: \.patch)
            let candidates = Dictionary(grouping: report.candidates, by: \.patch)
            let compatible = Set(report.compatiblePatches)
            let applied = Set(report.appliedPatches ?? [])
            compatibility = report.compatibility.map {
                CompatibilitySummary($0, hits: hits[$0.patch] ?? [], candidates: candidates[$0.patch] ?? [],
                    compatible: compatible.contains($0.patch), applied: applied.contains($0.patch))
            }
            universal = report.universalAds.map { UniversalSummary($0, analysisOnly: report.analysisOnly) }
            gisDynamicSHA = report.analysisOnly && report.gisNativeAudit?.dynamicEligible == true ? report.gisNativeAudit?.sha256 : nil
        }
    }

    public struct CompatibilitySummary: Codable, Sendable {
        public let id: Patch
        public let title: String
        public let status: String
        public let ready: Bool
        public let compatible: Bool
        public let applied: Bool
        public let expected: Int
        public let matched: Int
        public let candidateCount: Int
        public let lines: [String]
        public let lineCount: Int

        init(_ value: Compatibility, hits: [Hit], candidates: [Hit], compatible: Bool, applied: Bool) {
            id = value.patch
            title = value.patch.title
            status = value.status
            ready = value.ready
            self.compatible = compatible
            self.applied = applied
            expected = value.expected
            matched = value.matched
            candidateCount = value.candidateCount
            let maxLines = 100
            lineCount = value.missingRules.count + value.ambiguousRules.count + value.unexpectedRules.count + hits.count + candidates.count
            var details: [String] = []
            func add(_ items: [String], prefix: String) {
                details += items.prefix(max(0, maxLines - details.count)).map { prefix + $0 }
            }
            add(value.missingRules, prefix: "Не найдено: ")
            add(value.ambiguousRules, prefix: "Неоднозначно: ")
            add(value.unexpectedRules, prefix: "Неожиданно: ")
            details += hits.prefix(max(0, maxLines - details.count)).map { "Совпадение: " + $0.file + " · " + $0.target }
            details += candidates.prefix(max(0, maxLines - details.count)).map {
                ($0.rejectedRuleID == nil ? "Кандидат: " : "Отклонено: ") + $0.file + " · " + $0.target
            }
            lines = details
        }
    }

    public struct UniversalSummary: Codable, Sendable {
        public struct Category: Codable, Sendable {
            public let id: UniversalModification
            public let title: String
            public let detail: String
            public let available: Int
            public let changed: Int
        }
        public let categories: [Category]
        public let approvedSHA: String?
        public let reviewCalls: Int
        public let sdkNames: [String]
        public let privacyFindings: Int?
        init(_ ads: UniversalAdReport, analysisOnly: Bool) {
            categories = (ads.modifications ?? []).map {
                Category(id: $0.category, title: $0.category.title, detail: $0.category.detail,
                    available: $0.available, changed: $0.changed)
            }
            approvedSHA = analysisOnly && ads.canApply ? ads.sourceSHA256 : nil
            reviewCalls = ads.reviewCalls
            sdkNames = ads.sdkNames
            privacyFindings = ads.privacy?.total
        }
    }

    private final class CheckCollector: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [ToolCheck] = []
        func append(_ item: ToolCheck) {
            lock.lock(); defer { lock.unlock() }; items.append(item)
        }
        func snapshot() -> [ToolCheck] {
            lock.lock(); defer { lock.unlock() }; return items
        }
    }

    public struct SelectionRequest: Codable, Sendable {
        public var package: String
        public var action: String
        public var selected: Set<Patch>
        public var patch: Patch?
        public var enabled: Bool?
        public var versionCode: String?
        public var standaloneAPK: Bool?
        public init(package: String, action: String, selected: Set<Patch> = [], patch: Patch? = nil,
                    enabled: Bool? = nil, versionCode: String? = nil, standaloneAPK: Bool? = nil) {
            self.package = package; self.action = action; self.selected = selected; self.patch = patch; self.enabled = enabled
            self.versionCode = versionCode
            self.standaloneAPK = standaloneAPK
        }
    }

    public struct Preview: Codable, Sendable {
        public let icon: Data?
        public let canRemoveARM32: Bool
        public let hasSupportedNativeLibrary: Bool
        init(_ value: APKPresentation) {
            icon = value.icons.first { $0.count <= 2 * 1024 * 1024 }
            canRemoveARM32 = value.canRemoveARM32
            hasSupportedNativeLibrary = value.hasSupportedNativeLibrary
        }
    }

    public struct Cleanup: Codable, Sendable {
        public let removed: Int
        public let failed: Int
    }

    public struct Profile: Codable, Sendable {
        public let package: String
        public let title: String
        public let patches: [Rule]
        public let recommended: [Patch]
        public let allCompatible: [Patch]

        init(_ profile: ApplicationProfile, standaloneAPK: Bool = false) {
            package = profile.rawValue
            title = profile.title
            patches = profile.patches.map { Rule(id: $0, title: $0.title, detail: $0.detail) }
            recommended = profile.recommended(standaloneAPK: standaloneAPK).sorted { $0.rawValue < $1.rawValue }
            allCompatible = profile.allCompatibleSelection(standaloneAPK: standaloneAPK).sorted { $0.rawValue < $1.rawValue }
        }
    }

    public struct Rule: Codable, Sendable {
        public let id: Patch
        public let title: String
        public let detail: String
    }

    public struct Progress: Codable, Sendable {
        public let kind: String
        public let step: Int
        public let total: Int
        public let message: String
        public let scanned: Int?
        public let matches: Int?

        public init(_ event: Event) {
            switch event.kind {
            case .stage: kind = "stage"
            case .activity: kind = "activity"
            case .output: kind = "output"
            }
            step = event.step; total = event.total; message = event.message
            scanned = event.scanned; matches = event.matches
        }
    }

    static func nativeOptions(ids: Set<String>?) throws -> GISNativeOptions {
        let options: [String: GISNativeOptions] = [
            "adStories": .adStories, "saluteFlag": .saluteFlag,
            "brandedBanners": .brandedBanners, "zvukFlags": .zvukFlags,
            "commercialMarkers": .commercialMarkers, "navigationAds": .navigationAds
        ]
        var result: GISNativeOptions = []
        for id in ids ?? [] {
            guard let option = options[id] else { throw PatchError("Unknown native option: " + id) }
            result.insert(option)
        }
        return result
    }

    public static func run(_ r: CoreRunRequest, runtime: PatchRuntime = .desktop,
                           progress: @escaping @Sendable (Event) -> Void) throws -> Report {
        guard !r.input.isEmpty, !r.input.contains("\0"), r.output.map({ !$0.isEmpty && !$0.contains("\0") }) ?? true else {
            throw PatchError("Invalid input or output path")
        }
        if r.binaryDEXOnly == true {
            guard r.output == nil else { throw PatchError("Бинарный анализ не модифицирует APK.") }
            let input = URL(fileURLWithPath: r.input)
            progress(Event(step: 0, total: 3, message: "Бинарный анализ DEX без Smali…"))
            let identity = try APKInspector.identify(input)
            guard !identity.isSplit else { throw PatchError("Бинарный анализ поддерживает самостоятельный APK.") }
            progress(Event(step: 1, total: 3, message: "Чтение таблиц и инструкций DEX…"))
            let audit = try BinaryDEXAudit.inspect(input, cancellation: { try runtime.checkCancellation() }) { done,total,name in
                progress(Event(step: 1, total: 3, message: "DEX \(done)/\(total) · " + name, kind: .activity))
            }
            var report = Report(package: identity.package, analysisOnly: true, selected: [], hits: [],
                scannedFiles: audit.partitions.filter { $0.error == nil }.count,
                skippedFiles: audit.partitions.filter { $0.error != nil || $0.skippedBodies > 0 }.count,
                versionName: identity.versionName, versionCode: identity.versionCode, candidates: [], compatibility: [], strict: true)
            report.binaryDEXAudit = audit
            progress(Event(step: 2, total: 3, message: audit.lines.joined(separator: "\n"), kind: .output))
            try runtime.checkCancellation()
            progress(Event(step: 3, total: 3, message: report.analysisSummary))
            return report
        }
        guard r.nativeOptions == nil || r.nativeOptionIDs == nil else { throw PatchError("Use one native options representation") }
        let requestedNative = try r.nativeOptions ?? nativeOptions(ids: r.nativeOptionIDs)
        return try Pipeline.run(input: URL(fileURLWithPath: r.input), output: r.output.map { URL(fileURLWithPath: $0) },
            selected: r.selected, tools: r.tools, autoSelect: r.autoSelect ?? false,
            compatibleOnly: r.compatibleOnly ?? false, partialRules: r.partialRules ?? false, scanWorkers: r.scanWorkers, arm64Only: r.arm64Only ?? false,
            nativeOptions: requestedNative, dynamicNativeSHA: r.dynamicNativeSHA,
            musicCleanup: r.musicCleanup ?? false, musicIsolation: r.musicIsolation ?? false,
            musicBlockStartup: r.musicBlockStartup ?? false, musicPruning: r.musicPruning ?? false,
            musicGroupPruning: r.musicGroupPruning ?? false, musicCompactOnly: r.musicCompactOnly ?? false,
            musicMembersOnly: r.musicMembersOnly ?? false, universalAds: r.universalAds ?? false,
            approvedAdSHA: r.approvedAdSHA, universalCategories: r.universalCategories ?? [.banners],
            runtime: runtime, progress: progress)
    }

    public static func execute(_ request: Request, runtime: PatchRuntime = .desktop,
                               progress: @escaping @Sendable (Progress) -> Void = { _ in }) throws -> Response {
        try runtime.checkCancellation()
        guard request.version == version else { throw PatchError("Unsupported core API version") }
        var identity: APKIdentity?, report: Report?, profiles: [Profile]?, tools: Tools?
        var selected: [Patch]?, preview: Preview?, cleanup: Cleanup?
        var checks: [ToolCheck]?
        var release: StudioRelease?
        switch request.operation {
        case "androidRelease":
            guard let metadata = request.releaseMetadata, metadata.utf8.count <= 512 * 1024 else { throw PatchError("Invalid release metadata") }
            release = try StudioRelease.parse(Data(metadata.utf8), platform: .android)
        case "selection":
            guard let change = request.selection, let profile = ApplicationProfile(rawValue: change.package),
                  change.selected.isSubset(of: Set(profile.patches)) else { throw PatchError("Invalid patch selection") }
            let result: Set<Patch>
            let standalone = change.standaloneAPK ?? (change.versionCode != nil)
            switch change.action {
            case "recommended": result = profile.recommended(standaloneAPK: standalone)
            case "all": result = profile.allCompatibleSelection(standaloneAPK: standalone)
            case "clear": result = []
            case "set":
                guard let patch = change.patch, profile.patches.contains(patch), let enabled = change.enabled else {
                    throw PatchError("Invalid patch selection action")
                }
                result = StudioPatchSelection.setting(patch, enabled: enabled, in: change.selected)
            default: throw PatchError("Unknown patch selection action")
            }
            selected = result.sorted { $0.rawValue < $1.rawValue }
        case "preview":
            guard let input = request.input, !input.isEmpty, !input.contains("\0") else { throw PatchError("Missing or invalid input path") }
            let url = URL(fileURLWithPath: input)
            let tools = runtime.toolchain.discover()
            if url.pathExtension.lowercased() == "apks" {
                let (info, value) = try APKPresentation.preparePackageSet(url, tools: tools, runtime: runtime)
                identity = info
                preview = value.map(Preview.init)
            } else if APKZipInput.matches(url) {
                let (info, value) = try APKPresentation.prepareWrappedAPK(url, tools: tools, runtime: runtime)
                identity = info
                preview = value.map(Preview.init)
            } else {
                let info = try APKInspector.identify(url)
                identity = info
                preview = try? Preview(APKPresentation(input: url, identity: info, tools: tools, runtime: runtime))
            }
            if let identity, let profile = identity.profile {
                profiles = [Profile(profile, standaloneAPK: url.pathExtension.lowercased() != "apks")]
            }
        case "cleanup":
            let result = Pipeline.cleanupStaleWorkspaces(runtime: runtime)
            cleanup = Cleanup(removed: result.removed, failed: result.failed)
        case "archiveCheck":
            guard let input = request.input, !input.isEmpty, !input.contains("\0"),
                  runtime.isToolAvailable(runtime.unzip) else { throw PatchError("ZIP verification tool unavailable") }
            let url = URL(fileURLWithPath: input)
            let workspace = try runtime.workspaces.create(base: runtime.workspaceBase)
            defer { _ = workspace.cleanup() }
            func check(_ archive: URL) throws {
                _ = try APKArchive.read(archive, requireCaseInsensitivePaths: false,
                    content: archive.pathExtension.lowercased() == "apks" ? .packageSet : .resourceSplit)
                _ = try runtime.runner.execute(runtime.unzip, ["-tq", archive.path],
                    log: workspace.root.appendingPathComponent("archive-check.log"), temporaryDirectory: workspace.root,
                    captureOutput: false) { text in
                        progress(Progress(Event(step: 0, total: 1, message: text, kind: .output)))
                    }
            }
            if APKZipInput.matches(url) { try APKZipInput.withExtracted(url, runtime: runtime, use: check) }
            else { try check(url) }
            try runtime.checkCancellation()
            progress(Progress(Event(step: 1, total: 1, message: "Проверка CRC завершена.")))
        case "gpuCheck":
            checks = [GPUByteSearch.check()]
        case "diagnose":
            let collector = CheckCollector()
            try Pipeline.diagnose(tools: runtime.toolchain.discover(), runtime: runtime) { collector.append($0) }
            checks = collector.snapshot()
        case "tools":
            tools = runtime.toolchain.discover()
        case "identify":
            guard let input = request.input, !input.isEmpty, !input.contains("\0") else { throw PatchError("Missing or invalid input path") }
            let url = URL(fileURLWithPath: input)
            identity = try APKInspector.identify(url, runtime: runtime)
        case "profiles":
            profiles = ApplicationProfile.allCases.map { Profile($0) }
        case "run":
            guard let runRequest = request.run else { throw PatchError("Missing run request") }
            report = try run(runRequest, runtime: runtime) { progress(Progress($0)) }
        default: throw PatchError("Unknown core API operation")
        }
        return Response(version: version, ok: true, error: nil, identity: identity, report: report, profiles: profiles, tools: tools, selected: selected, preview: preview, cleanup: cleanup, summary: report.map(ReportSummary.init), checks: checks, knownBuild: identity?.knownBuild, release: release)
    }

    public static func executeJSON(_ data: Data, runtime: PatchRuntime = .desktop,
                                   progress: @escaping @Sendable (Progress) -> Void = { _ in }) -> Data {
        let response: Response
        do {
            response = try execute(JSONDecoder().decode(Request.self, from: data), runtime: runtime, progress: progress)
        } catch {
            response = Response(version: version, ok: false, error: error.localizedDescription,
                                identity: nil, report: nil, profiles: nil)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(response)) ?? Data("{\"version\":1,\"ok\":false,\"error\":\"Response encoding failed\"}".utf8)
    }
}
