import Foundation

/// Platform-independent application session. Native frontends supply file selection and result presentation.
@MainActor open class StudioSession {
    public var input: URL? { willSet { stateWillChange() } }
    public var identity: APKIdentity? { willSet { stateWillChange() } }
    public var apkPresentation: APKPresentation? {
        willSet { stateWillChange() }
        didSet { presentationDidChange() }
    }
    private var presentationTask: Task<Void, Never>?
    public var selected = Set<Patch>() { willSet { stateWillChange() } }
    public var universalAdMode = false { willSet { stateWillChange() } }
    public var universalCategories: Set<UniversalModification> = [] { willSet { stateWillChange() } }
    public var canUseUniversalAds: Bool {
        guard identity?.isSplit == false, let input else { return false }
        return input.pathExtension.lowercased() == "apk" || APKZipInput.matches(input)
    }
    public var approvedAdSHA: String? {
        guard let report, report.analysisOnly, let ads = report.universalAds, ads.canApply else { return nil }
        let available = Set((ads.modifications ?? []).filter { $0.available > 0 }.map(\.category))
        guard !universalCategories.isEmpty, universalCategories.isSubset(of: available) else { return nil }
        return ads.sourceSHA256
    }
    public var gisARM64Only = false { willSet { stateWillChange() } }
    public var gisDynamicNative = false { willSet { stateWillChange() } }
    public private(set) var gisDynamicSHA: String? { willSet { stateWillChange() } }
    public var gisFixedARM64: Bool { identity?.knownBuild == true || apkPresentation?.hasSupportedNativeLibrary == true }
    public var gisCanUseARM64: Bool { apkPresentation?.canRemoveARM32 == true && (gisFixedARM64 || gisDynamicSHA != nil) }
    public var gisAdStories = false { willSet { stateWillChange() } }
    public var gisSaluteFlag = false { willSet { stateWillChange() } }
    public var gisBrandedBanners = false { willSet { stateWillChange() } }
    public var gisZvukFlags = false { willSet { stateWillChange() } }
    public var gisMusicCleanup = false { willSet { stateWillChange() } }
    public var gisMusicIsolation = false { willSet { stateWillChange() } }
    public var gisMusicBlockStartup = false { willSet { stateWillChange() } }
    public var gisMusicPruning = false { willSet { stateWillChange() } }
    public var gisMusicGroupPruning = false { willSet { stateWillChange() } }
    public var gisMusicCompactOnly = false { willSet { stateWillChange() } }
    public var gisMusicMembersOnly = false { willSet { stateWillChange() } }
    public var gisCommercialMarkers = false { willSet { stateWillChange() } }
    public var gisNavigationAds = false { willSet { stateWillChange() } }
    public var profile: ApplicationProfile? { identity?.profile }
    public var availablePatches: [Patch] { profile?.patches ?? [] }
    private var presetVersionCode: String? { canUseUniversalAds ? identity?.versionCode : nil }
    public var recommendedSelection: Set<Patch> { profile?.recommended(versionCode: presetVersionCode) ?? [] }
    public var allCompatibleSelection: Set<Patch> { profile?.allCompatibleSelection(versionCode: presetVersionCode) ?? [] }
    public var preferences: StudioPreferences {
        willSet { stateWillChange() }
        didSet { if let preferenceDefaults { preferences.save(defaults: preferenceDefaults) } }
    }
    public var tools: Tools { preferences.customTools ?? runtime.toolchain.discover() }
    public var locked: Bool { busy || checkingTools }
    public var ready: Bool { !locked && (universalAdMode ? canUseUniversalAds : profile != nil && !selected.isEmpty) }
    public var readyToModify: Bool { ready && (!universalAdMode || approvedAdSHA != nil) }
    public var selectedUniversalCallCount: Int {
        (report?.universalAds?.modifications ?? []).filter { universalCategories.contains($0.category) }.reduce(0) { $0 + $1.available }
    }
    public var passedToolCount: Int { toolChecks.filter { $0.state == .passed }.count }
    public func selectRecommended() { selected = recommendedSelection }
    public func selectAllCompatible() { selected = allCompatibleSelection }
    public func clearSelection() { selected.removeAll() }
    public func setPatch(_ patch: Patch, enabled: Bool) {
        selected = StudioPatchSelection.setting(patch, enabled: enabled, in: selected)
    }
    public func setUniversalMode(_ enabled: Bool) {
        universalAdMode = enabled; universalCategories = []; report = nil; output = nil
    }
    public func setUniversalCategory(_ category: UniversalModification, enabled: Bool) {
        if enabled { universalCategories.insert(category) }
        else { universalCategories.remove(category) }
    }
    public func resetPreferences() { preferences = StudioPreferences(); resetToolChecks() }
    public func setCustomToolsEnabled(_ enabled: Bool) {
        preferences.customTools = enabled ? runtime.toolchain.discover() : nil
        resetToolChecks()
    }
    public func setToolPath(_ keyPath: WritableKeyPath<Tools, String>, value: String) {
        preferences.customTools?[keyPath: keyPath] = value
        resetToolChecks()
    }
    public var cleaning = false { willSet { stateWillChange() } }
    public var cleanupMessage: String? { willSet { stateWillChange() } }
    public func cleanWorkspaces() {
        guard !locked, !cleaning else { return }
        cleaning = true
        let runtime = self.runtime
        Task {
            let result = await Task.detached(priority: .utility) { Pipeline.cleanupStaleWorkspaces(runtime: runtime) }.value
            cleanupMessage = "Удалено: \(result.removed) · Ошибок: \(result.failed)"
            cleaning = false
        }
    }
    public var checkingTools = false { willSet { stateWillChange() } }
    public var toolChecks: [ToolCheck] = [] { willSet { stateWillChange() } }
    public var toolCheckError: String? { willSet { stateWillChange() } }
    public var aapt2Check: AAPT2Check? { willSet { stateWillChange() } }
    public func diagnoseAAPT2() {
        guard !busy, !checkingTools else { return }
        let snapshot = tools, runtime = self.runtime
        checkingTools = true
        aapt2Check = nil
        Task {
            let result = await Task.detached(priority: .utility) { Pipeline.checkAAPT2(tools: snapshot, runtime: runtime) }.value
            aapt2Check = result
            checkingTools = false
        }
    }
    public func diagnoseTools() {
        guard !busy, !checkingTools else { return }
        let snapshot = tools, runtime = self.runtime
        checkingTools = true; toolChecks = []; toolCheckError = nil
        let (events, continuation) = AsyncStream<ToolCheck>.makeStream()
        Task {
            let consumer = Task { for await check in events { toolChecks.append(check) } }
            do {
                try await Task.detached(priority: .utility) {
                    defer { continuation.finish() }
                    try Pipeline.diagnose(tools: snapshot, runtime: runtime) { continuation.yield($0) }
                }.value
            } catch { toolCheckError = error.localizedDescription }
            await consumer.value
            checkingTools = false
        }
    }
    public func resetToolChecks() {
        toolChecks = []; toolCheckError = nil; aapt2Check = nil
    }
    public var busy = false { willSet { stateWillChange() } }
    public var step = 0 { willSet { stateWillChange() } }
    public var total = 0 { willSet { stateWillChange() } }
    public var status = "Выберите исходный APK." { willSet { stateWillChange() } }
    public var report: Report? { willSet { stateWillChange() } }
    public var output: URL? { willSet { stateWillChange() } }
    public var failed = false { willSet { stateWillChange() } }
    public var activity = "" { willSet { stateWillChange() } }
    public var operationJournal = OperationJournal() { willSet { stateWillChange() } }
    public var scanned: Int? { willSet { stateWillChange() } }
    public var matches: Int? { willSet { stateWillChange() } }
    public var startedAt: Date? { willSet { stateWillChange() } }
    public var lastMessageAt: Date? { willSet { stateWillChange() } }
    public var endedAt: Date? { willSet { stateWillChange() } }

    private func appendLog(_ text: String, level: JournalLine.Level = .info) {
        operationJournal.append(text, level: level)
    }

    private func accept(_ event: Event) {
        lastMessageAt = Date()
        switch event.kind {
        case .stage:
            step = max(step, event.step); total = event.total
            status = event.message; activity = ""; appendLog(event.message, level: event.step == event.total ? .success : .stage)
        case .activity:
            activity = event.message
            if let n = event.scanned { scanned = n }
            if let n = event.matches { matches = n }
            appendLog(event.message)
        case .output:
            appendLog(event.message)
            if let line = event.message.split(separator: "\n").last { activity = String(line) }
        }
    }
    public func exportLog(to url: URL) {
        do { try operationJournal.text.write(to: url, atomically: true, encoding: .utf8) }
        catch { failed = true; status = error.localizedDescription }
    }
    /// Frontends may observe state changes without depending on Combine or SwiftUI.
    open func stateWillChange() {}
    /// A native frontend can cache a decoded platform image when preview bytes change.
    open func presentationDidChange() {}

    private let runtime: PatchRuntime
    private let preferenceDefaults: UserDefaults?
    public init(cleanupStaleWorkspaces: Bool = true, runtime: PatchRuntime = .desktop,
                preferences: StudioPreferences? = nil, preferenceDefaults: UserDefaults? = .standard) {
        self.runtime = runtime
        self.preferenceDefaults = preferenceDefaults
        self.preferences = preferences ?? preferenceDefaults.map { StudioPreferences.load(defaults: $0) } ?? StudioPreferences()
        guard cleanupStaleWorkspaces else { return }
        Task {
            let result = await Task.detached(priority: .utility) { Pipeline.cleanupStaleWorkspaces(runtime: runtime) }.value
            if !busy, input == nil, result.removed > 0 {
                status = "Автоочистка: удалено старых рабочих каталогов \(result.removed). Выберите APK."
            }
        }
    }
    public func load(_ url: URL) {
        guard !busy, !checkingTools else { return }
        gisDynamicNative = false; gisDynamicSHA = nil; gisMusicCleanup = false; gisMusicIsolation = false; gisMusicBlockStartup = false; gisMusicPruning = false; gisMusicGroupPruning = false; gisMusicCompactOnly = false; gisMusicMembersOnly = false
        gisARM64Only = false; gisAdStories = false; gisSaluteFlag = false; gisBrandedBanners = false; gisZvukFlags = false; gisCommercialMarkers = false; gisNavigationAds = false
        presentationTask?.cancel()
        input = url; identity = nil; selected = []; report = nil; output = nil; universalAdMode = false; universalCategories = []
        apkPresentation = nil
        step = 0; total = 0; failed = false; activity = ""; operationJournal = OperationJournal()
        scanned = nil; matches = nil; startedAt = nil; endedAt = nil; lastMessageAt = nil
        busy = true; status = "Распознавание APK…"
        Task {
            defer { busy = false }
            do {
                let isPackageSet = url.pathExtension.lowercased() == "apks"
                let wrappedAPK = APKZipInput.matches(url)
                let settings = tools, runtime = self.runtime
                let (info, packagePreview) = try await Task.detached(priority: .userInitiated) { () throws -> (APKIdentity, APKPresentation?) in
                    if isPackageSet { return try APKPresentation.preparePackageSet(url, tools: settings, runtime: runtime) }
                    if wrappedAPK { return try APKPresentation.prepareWrappedAPK(url, tools: settings, runtime: runtime) }
                    return (try APKInspector.identify(url), nil)
                }.value
                identity = info
                if isPackageSet || wrappedAPK {
                    apkPresentation = packagePreview
                } else {
                    presentationTask = Task {
                        let preview = await Task.detached(priority: .utility) {
                            try? APKPresentation(input: url, identity: info, tools: settings, runtime: runtime)
                        }.value
                        guard !Task.isCancelled, self.input == url else { return }
                        self.apkPresentation = preview
                    }
                }
                if let profile = info.profile {
                    selectRecommended()
                    status = "\(profile.title) распознано. Выберите модификации или запустите анализ."
                } else if !info.isSplit && !isPackageSet {
                    universalAdMode = true
                    status = "Универсальный режим: \(info.package). Сначала выполните анализ приватности."
                } else {
                    failed = true
                    status = "Для неизвестных split-приложений нужен самостоятельный APK."
                }
            } catch {
                failed = true; status = error.localizedDescription
            }
        }
    }
    public var canAnalyzeDEX: Bool { !locked && input?.pathExtension.lowercased() == "apk" && identity?.isSplit == false }

    public func start(analysis: Bool, chooseDestination: Bool = false, compatibleOnly: Bool = false,
                      binaryDEXOnly: Bool = false, selectDestination: (URL, URL?) -> URL?, reveal: @escaping (URL) -> Void = { _ in }) {
        guard let input, !busy, !checkingTools else { return }
        let universal = universalAdMode && !binaryDEXOnly
        guard binaryDEXOnly ? (analysis && canAnalyzeDEX) : (universal ? canUseUniversalAds : (profile != nil && !selected.isEmpty)) else { return }
        let adApproval = universal && !analysis ? approvedAdSHA : nil
        let chosenUniversalCategories = universalCategories
        if universal && !analysis && adApproval == nil {
            status = "Сначала выполните анализ APK и проверьте найденные рекламные вызовы."
            return
        }
        if analysis && !binaryDEXOnly {
            gisDynamicNative = false
            gisDynamicSHA = nil
            if !gisFixedARM64 { gisARM64Only = false }
        }
        if !universal && !analysis && profile == .gis && gisARM64Only && !gisCanUseARM64 {
            failed = true; status = "2ГИС: выполните анализ совместимости ARM64."
            return
        }
        if !universal && !analysis && profile == .gis && gisARM64Only && !gisFixedARM64 && !gisDynamicNative {
            failed = true; status = "2ГИС: подтвердите экспериментальный динамический режим."
            return
        }
        var destination: URL? = nil
        if !analysis {
            let suggested = OutputNaming.next(to: input)
            if !chooseDestination, preferences.destination == .besideSource, let suggested,
               FileManager.default.isWritableFile(atPath: suggested.deletingLastPathComponent().path) {
                destination = suggested
            } else {
                guard let url = selectDestination(input, suggested) else { return }
                destination = url
            }
        }
        let settings = tools, patches = universal ? Set<Patch>() : selected, target = destination
        let runtime = self.runtime
        let arm64Only = !universal && profile == .gis && gisCanUseARM64 && gisARM64Only && !analysis
        var requestedNative: GISNativeOptions = []
        if arm64Only && (apkPresentation?.hasSupportedNativeLibrary == true || gisDynamicNative) {
            if gisAdStories { requestedNative.insert(.adStories) }
            if gisSaluteFlag { requestedNative.insert(.saluteFlag) }
            if gisBrandedBanners { requestedNative.insert(.brandedBanners) }
            if gisZvukFlags { requestedNative.insert(.zvukFlags) }
            if gisCommercialMarkers { requestedNative.insert(.commercialMarkers) }
            if gisNavigationAds { requestedNative.insert(.navigationAds) }
        }
        let nativeOptions = requestedNative
        let musicCleanup = arm64Only && nativeOptions.contains(.zvukFlags) && gisMusicCleanup
        let musicIsolation = arm64Only && nativeOptions.contains(.zvukFlags) && gisMusicIsolation
        let musicBlockStartup = musicIsolation && musicCleanup && identity?.knownBuild == true && !gisDynamicNative && gisMusicBlockStartup
        let musicPruning = musicBlockStartup && gisMusicPruning
        let musicGroupPruning = musicPruning && gisMusicGroupPruning
        let musicMembersOnly = musicGroupPruning && gisMusicMembersOnly
        let musicCompactOnly = musicGroupPruning && gisMusicCompactOnly && !musicMembersOnly
        let dynamicNativeSHA = arm64Only && gisDynamicNative ? gisDynamicSHA : nil
        if arm64Only && gisDynamicNative && (dynamicNativeSHA == nil || nativeOptions.isEmpty) {
            failed = true; status = "2ГИС: нужен полный анализ и хотя бы одна нативная категория."
            return
        }
        let workers: Int? = preferences.workers == 0 ? nil : preferences.workers
        let revealResult = preferences.revealResult
        busy = true; failed = false; step = 0; total = Pipeline.totalStages(analysis: analysis); report = nil; output = nil; status = "Запуск…"
        activity = ""; operationJournal = OperationJournal(); scanned = nil; matches = nil
        if let target { appendLog("Результат: " + target.path) }
        startedAt = Date(); lastMessageAt = Date(); endedAt = nil
        let (events, continuation) = AsyncStream<Event>.makeStream()
        let consumer = Task { for await event in events { accept(event) } }
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    defer { continuation.finish() }
                    if binaryDEXOnly {
                        var request = CoreRunRequest(input: input.path, tools: settings)
                        request.binaryDEXOnly = true
                        return try CoreAPI.run(request, runtime: runtime) { continuation.yield($0) }
                    }
                    return try Pipeline.run(input: input, output: target, selected: patches, tools: settings, compatibleOnly: compatibleOnly, scanWorkers: workers, arm64Only: arm64Only, nativeOptions: nativeOptions, dynamicNativeSHA: dynamicNativeSHA, musicCleanup: musicCleanup, musicIsolation: musicIsolation, musicBlockStartup: musicBlockStartup, musicPruning: musicPruning, musicGroupPruning: musicGroupPruning, musicCompactOnly: musicCompactOnly, musicMembersOnly: musicMembersOnly, universalAds: universal, approvedAdSHA: adApproval, universalCategories: chosenUniversalCategories, runtime: runtime) { event in
                        continuation.yield(event)
                    }
                }.value
                await consumer.value
                report = result
                if analysis {
                    if universal {
                        let found = Set((result.universalAds?.modifications ?? []).filter { $0.available > 0 }.map(\.category))
                        universalCategories = chosenUniversalCategories.intersection(found)
                        if chosenUniversalCategories.isEmpty && found.contains(.banners) { universalCategories.insert(.banners) }
                    }
                    if let audit = result.gisNativeAudit, audit.dynamicEligible {
                        gisDynamicSHA = audit.sha256
                    }
                    status = "Анализ завершён · " + result.analysisSummary
                }
                else if !result.canPublish { status = universal ? "APK не создан: нет подтверждённых рекламных вызовов." : "APK не создан: \(result.compatiblePatches.count) из \(result.selected.count) категорий совместимы. Подробности в журнале." }
                else {
                    output = target
                    if revealResult, let target { reveal(target) }
                    status = result.excludedPatches.isEmpty ? "APK собран, подписан и проверен." :
                        "APK собран частично: \(result.appliedPatches?.count ?? 0)/\(result.selected.count) категорий. Исключено: \(result.excludedPatches.count)."
                }
                if (analysis || result.canPublish) && step < total {
                    status += " Очистка не завершена полностью."
                }
            } catch { await consumer.value; failed = true; status = error.localizedDescription; appendLog(status, level: .error) }
            if !failed { appendLog(status, level: step == total && (analysis || output != nil) ? .success : .warning) }
            endedAt = Date(); busy = false
        }
    }
    public func exportReport(to url: URL) {
        guard let report else { return }
        do { let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; try encoder.encode(report).write(to: url, options: .atomic) }
        catch { failed = true; status = error.localizedDescription }
    }
}
