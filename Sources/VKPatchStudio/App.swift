#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PatchCore

@main @MainActor struct VKPatchStudioApp: App {
    @StateObject private var model = Model()
    var body: some Scene {
        Window("VK Patch Studio", id: "main") {
            ContentView(model: model).frame(minWidth: 760, minHeight: 520)
                .preferredColorScheme(model.preferences.appearance.scheme)
        }
        .defaultSize(width: 940, height: 620)
        .windowResizability(.contentMinSize)
        Settings {
            StudioSettingsView(model: model)
                .preferredColorScheme(model.preferences.appearance.scheme)
        }
    }
}
@MainActor final class Model: ObservableObject {
    @Published var input: URL?
    @Published var identity: APKIdentity?
    @Published var applicationIcon: NSImage?
    @Published var apkPresentation: APKPresentation?
    private var presentationTask: Task<Void, Never>?
    @Published var selected = Set<Patch>()
    @Published var universalAdMode = false
    @Published var universalCategories: Set<UniversalModification> = []
    var canUseUniversalAds: Bool { identity?.isSplit == false && input?.pathExtension.lowercased() == "apk" }
    var approvedAdSHA: String? {
        guard let report, report.analysisOnly, let ads = report.universalAds, ads.canApply else { return nil }
        let available = Set((ads.modifications ?? []).filter { $0.available > 0 }.map(\.category))
        guard !universalCategories.isEmpty, universalCategories.isSubset(of: available) else { return nil }
        return ads.sourceSHA256
    }
    @Published var gisARM64Only = false
    @Published var gisDynamicNative = false
    @Published private(set) var gisDynamicSHA: String?
    var gisFixedARM64: Bool { identity?.knownBuild == true || apkPresentation?.hasSupportedNativeLibrary == true }
    var gisCanUseARM64: Bool { apkPresentation?.canRemoveARM32 == true && (gisFixedARM64 || gisDynamicSHA != nil) }
    @Published var gisAdStories = false
    @Published var gisSaluteFlag = false
    @Published var gisBrandedBanners = false
    @Published var gisZvukFlags = false
    @Published var gisMusicCleanup = false
    @Published var gisMusicIsolation = false
    @Published var gisMusicBlockStartup = false
    @Published var gisMusicPruning = false
    @Published var gisMusicGroupPruning = false
    @Published var gisMusicCompactOnly = false
    @Published var gisMusicMembersOnly = false
    @Published var gisCommercialMarkers = false
    @Published var gisNavigationAds = false
    var profile: ApplicationProfile? { identity?.profile }
    var availablePatches: [Patch] { profile?.patches ?? [] }
    @Published var preferences = StudioPreferences.load() {
        didSet { preferences.save() }
    }
    var tools: Tools { preferences.tools }
    @Published var checkingTools = false
    @Published var toolChecks: [ToolCheck] = []
    @Published var toolCheckError: String?
    @Published var aapt2Check: AAPT2Check?
    func diagnoseAAPT2() {
        guard !busy, !checkingTools else { return }
        let snapshot = tools
        checkingTools = true
        aapt2Check = nil
        Task {
            let result = await Task.detached(priority: .utility) { Pipeline.checkAAPT2(tools: snapshot) }.value
            aapt2Check = result
            checkingTools = false
        }
    }
    func diagnoseTools() {
        guard !busy, !checkingTools else { return }
        let snapshot = tools
        checkingTools = true; toolChecks = []; toolCheckError = nil
        let (events, continuation) = AsyncStream<ToolCheck>.makeStream()
        Task {
            let consumer = Task { for await check in events { toolChecks.append(check) } }
            do {
                try await Task.detached(priority: .utility) {
                    defer { continuation.finish() }
                    try Pipeline.diagnose(tools: snapshot) { continuation.yield($0) }
                }.value
            } catch { toolCheckError = error.localizedDescription }
            await consumer.value
            checkingTools = false
        }
    }
    func resetToolChecks() {
        toolChecks = []; toolCheckError = nil; aapt2Check = nil
    }
    @Published var busy = false
    @Published var step = 0
    @Published var total = 0
    @Published var status = "Выберите исходный APK."
    @Published var report: Report?
    @Published var output: URL?
    @Published var failed = false
    @Published var activity = ""
    @Published var operationJournal = OperationJournal()
    @Published var scanned: Int?
    @Published var matches: Int?
    @Published var startedAt: Date?
    @Published var lastMessageAt: Date?
    @Published var endedAt: Date?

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
    func exportLog() {
        let panel = NSSavePanel(); panel.nameFieldStringValue = "vkpatch-log.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try operationJournal.text.write(to: url, atomically: true, encoding: .utf8) }
        catch { failed = true; status = error.localizedDescription }
    }
    init() {
        Task {
            let result = await Task.detached(priority: .utility) { Pipeline.cleanupStaleWorkspaces() }.value
            if !busy, input == nil, result.removed > 0 {
                status = "Автоочистка: удалено старых рабочих каталогов \(result.removed). Выберите APK."
            }
        }
    }
    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["apk", "apks"].map { UTType(filenameExtension: $0) ?? .data }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        load(url)
    }
    func load(_ url: URL) {
        guard !busy, !checkingTools else { return }
        gisDynamicNative = false; gisDynamicSHA = nil; gisMusicCleanup = false; gisMusicIsolation = false; gisMusicBlockStartup = false; gisMusicPruning = false; gisMusicGroupPruning = false; gisMusicCompactOnly = false; gisMusicMembersOnly = false
        gisARM64Only = false; gisAdStories = false; gisSaluteFlag = false; gisBrandedBanners = false; gisZvukFlags = false; gisCommercialMarkers = false; gisNavigationAds = false
        presentationTask?.cancel()
        input = url; identity = nil; selected = []; report = nil; output = nil; universalAdMode = false; universalCategories = []
        applicationIcon = nil; apkPresentation = nil
        step = 0; total = 0; failed = false; activity = ""; operationJournal = OperationJournal()
        scanned = nil; matches = nil; startedAt = nil; endedAt = nil; lastMessageAt = nil
        busy = true; status = "Распознавание APK…"
        Task {
            defer { busy = false }
            do {
                let isPackageSet = url.pathExtension.lowercased() == "apks"
                let settings = tools
                let (info, packagePreview) = try await Task.detached(priority: .userInitiated) { () throws -> (APKIdentity, APKPresentation?) in
                    if isPackageSet { return try APKPresentation.preparePackageSet(url, tools: settings) }
                    return (try APKInspector.identify(url), nil)
                }.value
                identity = info
                if isPackageSet {
                    apkPresentation = packagePreview
                    applicationIcon = packagePreview?.icons.lazy.compactMap { NSImage(data: $0) }.first
                } else {
                    presentationTask = Task {
                        let preview = await Task.detached(priority: .utility) {
                            try? APKPresentation(input: url, identity: info, tools: settings)
                        }.value
                        guard !Task.isCancelled, self.input == url else { return }
                        self.apkPresentation = preview
                        self.applicationIcon = preview?.icons.lazy.compactMap { NSImage(data: $0) }.first
                    }
                }
                if let profile = info.profile {
                    selected = profile.recommended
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
    func start(analysis: Bool, chooseDestination: Bool = false, compatibleOnly: Bool = false) {
        guard let input, !busy, !checkingTools else { return }
        let universal = universalAdMode
        guard universal ? canUseUniversalAds : (profile != nil && !selected.isEmpty) else { return }
        let adApproval = universal && !analysis ? approvedAdSHA : nil
        let chosenUniversalCategories = universalCategories
        if universal && !analysis && adApproval == nil {
            status = "Сначала выполните анализ APK и проверьте найденные рекламные вызовы."
            return
        }
        if analysis {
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
                let panel = NSSavePanel()
                let fileExtension = input.pathExtension.lowercased()
                panel.allowedContentTypes = [UTType(filenameExtension: fileExtension) ?? .data]
                panel.directoryURL = input.deletingLastPathComponent()
                panel.nameFieldStringValue = suggested?.lastPathComponent ?? input.deletingPathExtension().lastPathComponent + "-patched." + fileExtension
                guard panel.runModal() == .OK, let url = panel.url else { return }
                destination = url
            }
        }
        let settings = tools, patches = universal ? Set<Patch>() : selected, target = destination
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
                    return try Pipeline.run(input: input, output: target, selected: patches, tools: settings, compatibleOnly: compatibleOnly, scanWorkers: workers, arm64Only: arm64Only, nativeOptions: nativeOptions, dynamicNativeSHA: dynamicNativeSHA, musicCleanup: musicCleanup, musicIsolation: musicIsolation, musicBlockStartup: musicBlockStartup, musicPruning: musicPruning, musicGroupPruning: musicGroupPruning, musicCompactOnly: musicCompactOnly, musicMembersOnly: musicMembersOnly, universalAds: universal, approvedAdSHA: adApproval, universalCategories: chosenUniversalCategories) { event in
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
                    if revealResult, let target { NSWorkspace.shared.activateFileViewerSelecting([target]) }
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
    func exportReport() {
        guard let report else { return }
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]; panel.nameFieldStringValue = "vkpatch-report.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; try encoder.encode(report).write(to: url, options: .atomic) }
        catch { failed = true; status = error.localizedDescription }
    }
}
struct ContentView: View {
    @ObservedObject var model: Model
    @State private var showTools = false
    @State private var showAndroid = false
    @State private var showPatches = false
    @State private var showReport = false
    @State private var dropTarget = false
    @State private var focusJournal = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var ready: Bool { !model.busy && !model.checkingTools && (model.universalAdMode ? model.canUseUniversalAds : model.profile != nil && !model.selected.isEmpty) }
    private var readyToModify: Bool { ready && (!model.universalAdMode || model.approvedAdSHA != nil) }
    private var hasInput: Bool { model.input != nil }
    private var workspaceAnimation: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.32) }
    private var panelState: Int { model.universalAdMode && model.canUseUniversalAds ? 2 : model.profile != nil ? 1 : 0 }
    private var summaryState: Bool { model.report != nil && !model.busy }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 10)
            // The window, header and footer never change identity. After
            // selection the workspace stays mounted through every log event.
            ZStack {
                // Persistent surfaces: do not insert an AppKit view mid-transition.
                workspace
                    .opacity(hasInput ? 1 : 0)
                    .offset(y: !hasInput && !reduceMotion ? 12 : 0)
                    .allowsHitTesting(hasInput)
                    .accessibilityHidden(!hasInput)
                    .zIndex(1)
                welcome
                    .opacity(hasInput ? 0 : 1)
                    .offset(y: hasInput && !reduceMotion ? -8 : 0)
                    .allowsHitTesting(!hasInput)
                    .accessibilityHidden(hasInput)
                    .zIndex(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(workspaceAnimation, value: hasInput)
            StudioSeparator()
                .padding(.horizontal, 22)
            footer.fixedSize(horizontal: false, vertical: true)
        }
        .background { StudioBackdrop() }
        .onChange(of: model.input) { _ in focusJournal = false }
        .sheet(isPresented: $showTools) { StudioSettingsView(model: model, isSheet: true) }
        .sheet(isPresented: $showPatches) { patchesSheet }
        .sheet(isPresented: $showReport) { reportSheet }
        .sheet(isPresented: $showAndroid) { GISAndroidSheet() }
    }

    private var welcome: some View {
        VStack(spacing: 18) {
            sourceCard(isWelcome: true)
            HStack(spacing: 18) {
                Label("Локальная обработка", systemImage: "lock.shield")
                Label("Проверка целостности", systemImage: "checkmark.seal")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: 520)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var workspace: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                ZStack {
                    if focusJournal {
                        contextBar.transition(.opacity)
                    } else {
                        sourceCard(isWelcome: false).transition(.opacity)
                    }
                }
                .frame(height: 62)
                .padding(.horizontal, 6)
                .animation(workspaceAnimation, value: focusJournal)
                StudioSeparator()
                    .padding(.horizontal, 16)

                // Reserve the same row for idle, running and completed states.
                // The journal never jumps down when the report becomes ready.
                workspaceSummary
                    .frame(height: 78)
                    .padding(.horizontal, 6)
                StudioSeparator()
                    .padding(.horizontal, 16)

                HStack(alignment: .top, spacing: 0) {
                    if !focusJournal {
                        ScrollView {
                            ZStack(alignment: .top) {
                            if panelState == 2 {
                                universalPanel.transition(.opacity)
                            } else if panelState == 1 {
                                presets.transition(.opacity)
                            } else {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Модификации").font(.headline)
                                    if model.busy { ProgressView().controlSize(.small) }
                                    Text(model.failed ? "Откройте поддерживаемый APK или APKS." : "Распознаём приложение и доступные правила.")
                                        .font(.caption).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .transition(.opacity)
                            }
                            }
                            .animation(workspaceAnimation, value: panelState)
                        }
                        .frame(width: min(310, max(240, (geometry.size.width - 32) * 0.32)))
                        .accessibilityLabel("Модификации")
                        .transition(.opacity)
                        StudioSeparator(vertical: true)
                            .padding(.vertical, 14)
                            .transition(.opacity)
                    }
                    journal.layoutPriority(1)
                }
                .frame(maxHeight: .infinity)
                .animation(workspaceAnimation, value: focusJournal)
            }
            .modifier(StudioWorkspaceSurface())
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    private var workspaceSummary: some View {
        ZStack {
            if let report = model.report, !model.busy {
                result(report).transition(.opacity)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: model.failed ? "exclamationmark.triangle.fill" : model.busy ? "gearshape.2" : "checkmark.shield")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(model.failed ? Color.orange : StudioPalette.blue)
                        .frame(width: 30)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(model.failed ? "Требуется внимание" : model.startedAt != nil && model.busy ? "Выполняется обработка" : model.profile != nil ? "Готово к обработке" : "Подготовка APK")
                            .font(.subheadline.weight(.semibold))
                        Text(model.status)
                            .font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.tail).help(model.status)
                    }
                    Spacer(minLength: 4)
                    if model.busy { ProgressView().controlSize(.small) }
                }
                .padding(10).frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .animation(workspaceAnimation, value: summaryState)
    }

    private var contextBar: some View {
        HStack(spacing: 10) {
            applicationGlyph(size: 31)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.profile?.title ?? "Исходный APK").font(.subheadline.weight(.semibold))
                Text("\(model.identity?.versionName ?? "—") · сборка \(model.identity?.versionCode ?? "—") · \(model.selected.count)/\(model.availablePatches.count) категорий")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            }
            Spacer(minLength: 4)
        }.padding(9)
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                StudioWordmark()
                Text("Локальная модификация Android · " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Dev"))
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            LiveIndicator(active: model.busy)
            Button { showAndroid = true } label: {
                Label("Диагностика Android", systemImage: "iphone.and.arrow.forward").labelStyle(.iconOnly)
            }.help("Проверка установленного 2ГИС на Android").accessibilityLabel("Диагностика Android").disabled(model.busy || model.checkingTools)
            if hasInput {
                Button { focusJournal.toggle() } label: {
                    Label(focusJournal ? "Показать панель" : "Развернуть журнал",
                          systemImage: focusJournal ? "sidebar.left" : "arrow.up.left.and.arrow.down.right")
                        .labelStyle(.iconOnly)
                }.help(focusJournal ? "Показать выбор APK и патчей" : "Развернуть журнал")
                    .keyboardShortcut("l", modifiers: [.command, .shift])
            }
            if #available(macOS 14.0, *) {
                SettingsLink { Image(systemName: "gearshape").font(.system(size: 16, weight: .medium)) }
                    .help("Настройки").accessibilityLabel("Настройки")
            } else {
                Button { showTools = true } label: { Image(systemName: "gearshape").font(.system(size: 16, weight: .medium)) }
                    .help("Настройки").accessibilityLabel("Настройки")
            }
        }
    }

    @ViewBuilder private func applicationGlyph(size: CGFloat) -> some View {
        if let icon = model.applicationIcon {
            Image(nsImage: icon)
                .resizable().scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.21))
                .accessibilityHidden(true)
                .transition(.opacity)
        } else {
            StudioGlyph(symbol: model.identity != nil && model.profile == nil && !model.canUseUniversalAds ? "exclamationmark.triangle.fill" : "doc.zipper",
                        color: model.identity != nil && model.profile == nil && !model.canUseUniversalAds ? .orange : StudioPalette.blue, size: size)
        }
    }

    private func sourceCard(isWelcome: Bool) -> some View {
        Group {
            if isWelcome {
                VStack(spacing: 12) {
                    StudioGlyph(symbol: "doc.zipper", size: 60)
                    Text("Выберите или перетащите APK или APKS").font(.title2.weight(.semibold))
                    Text("ВКонтакте, VK Видео, 2ГИС и MAX").font(.callout).foregroundStyle(.secondary)
                    Button("Открыть файл…") { model.choose() }
                        .buttonStyle(StudioPrimaryStyle()).disabled(model.busy || model.checkingTools)
                }
                .padding(22)
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: 12) {
                    applicationGlyph(size: 40)
                        .animation(workspaceAnimation, value: model.applicationIcon != nil)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.identity?.profile?.title ?? model.identity?.package ?? (model.busy ? "Распознавание…" : "Исходный файл"))
                            .font(.headline).lineLimit(1)
                        Text([model.identity?.versionName, model.identity?.versionCode.map { "сборка \($0)" },
                              model.input?.lastPathComponent].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            .lineLimit(1).truncationMode(.middle).help(model.input?.path ?? "")
                    }
                    Spacer(minLength: 8)
                    Button("Заменить файл…") { model.choose() }
                        .buttonStyle(.bordered).disabled(model.busy || model.checkingTools)
                }
            }
        }
        .padding(12)
        .background {
            if isWelcome {
                let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
                if reduceTransparency { shape.fill(Color(nsColor: .controlBackgroundColor)) }
                else { shape.fill(.ultraThinMaterial) }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(dropTarget ? Color.accentColor : Color.clear, lineWidth: 2))
        .dropDestination(for: URL.self) { urls, _ in
            guard !model.busy, !model.checkingTools, urls.count == 1, let url = urls.first, url.isFileURL,
                  ["apk", "apks"].contains(url.pathExtension.lowercased()) else { return false }
            model.load(url)
            return true
        } isTargeted: { dropTarget = $0 && !model.busy && !model.checkingTools }
    }

    private var universalPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Реклама и приватность", systemImage: "magnifyingglass").font(.headline)
            Text("Без привязки к пакету и версии APK").font(.caption).foregroundStyle(.secondary)
            if model.profile != nil {
                Button("Вернуться к пресетам") { model.universalAdMode = false; model.universalCategories = []; model.report = nil; model.output = nil }
                    .buttonStyle(.bordered).disabled(model.busy || model.checkingTools)
            }
            Divider()
            Label("Рекламные SDK", systemImage: "checkmark.shield").font(.subheadline)
            Text("AdMob, AppLovin, Meta, Yandex, Unity и другие. Подтверждённые вызовы отключаются по выбранным категориям; остальные точки показываются для проверки.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Аналитика, телеметрия, статистика, микрофон, ассистенты, VPN, другие приложения, идентификаторы, геолокация и прочие API.")
                .font(.caption).foregroundStyle(.secondary)
            if let ads = model.report?.universalAds {
                Divider()
                if let audit = ads.privacy {
                    Text("Признаки: \(audit.categories.filter { $0.total > 0 }.count)/\(audit.categories.count) категорий · \(audit.total) находок")
                        .font(.caption.monospacedDigit())
                    Text("Признаки не доказывают фактическую слежку. Отключаются только точные вызовы из каталога.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let categories = ads.modifications {
                    Text("Выбор отключения").font(.subheadline.weight(.semibold))
                    ForEach(categories) { item in
                        VStack(alignment: .leading, spacing: 3) {
                            Toggle(isOn: Binding(get: { model.universalCategories.contains(item.category) }, set: { enabled in
                                if enabled { model.universalCategories.insert(item.category) }
                                else { model.universalCategories.remove(item.category) }
                            })) {
                                Text(item.category.title + " · " + String(item.available)).font(.caption)
                            }.disabled(item.available == 0 || model.busy || model.report?.analysisOnly != true)
                            Text(item.category.detail).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    let selectedCount = categories.filter { model.universalCategories.contains($0.category) }.reduce(0) { $0 + $1.available }
                    Text("Выбрано вызовов: \(selectedCount) · для проверки: \(ads.reviewCalls)").font(.caption.monospacedDigit())
                }
                else { Text("Найдено: \(ads.patchableCalls) · для проверки: \(ads.reviewCalls)").font(.caption.monospacedDigit()) }
                if !ads.sdkNames.isEmpty { Text(ads.sdkNames.joined(separator: ", ")).font(.caption2).foregroundStyle(.secondary) }
                if ads.changedCalls > 0 { Text("Отключено: \(ads.changedCalls)").font(.caption) }
                Button("Подробности анализа") { showReport = true }.buttonStyle(.bordered)
            } else {
                Text("1. Анализ APK\n2. Просмотр найденных точек\n3. Модификация и подпись").font(.caption)
            }
            Text("Экспериментально. Возможны пустые места и ожидание callback. Не изменяет rewarded, покупки или проверки подписи. Нативная и серверная реклама не гарантируется.")
                .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
    }

    private var presets: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Модификации").font(.headline)
                Spacer()
                Text("\(model.selected.count) из \(model.availablePatches.count) выбрано")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            VStack(spacing: 6) {
                preset("Рекомендуемые", icon: "checkmark.shield",
                       detail: "Подбор для этого приложения",
                       active: model.selected == model.profile?.recommended) {
                    model.selected = model.profile?.recommended ?? []
                }
                preset("Все патчи", icon: "square.stack.3d.up",
                       detail: "Расширенная обработка",
                       active: model.selected == Set(model.availablePatches)) {
                    model.selected = Set(model.availablePatches)
                }
                preset("Настроить", icon: "slider.horizontal.3",
                       detail: "Выбор отдельных правил",
                       active: model.selected != model.profile?.recommended && model.selected != Set(model.availablePatches)) {
                    showPatches = true
                }
            }.disabled(model.busy || model.checkingTools)
            if model.canUseUniversalAds {
                Button { model.universalAdMode = true; model.universalCategories = []; model.report = nil; model.output = nil } label: {
                    Label("Универсальный аудит приватности", systemImage: "magnifyingglass")
                }.buttonStyle(.bordered).disabled(model.busy || model.checkingTools)
            }
            if model.gisCanUseARM64 {
                Divider()
                Toggle("Только ARM64", isOn: $model.gisARM64Only)
                    .toggleStyle(.switch).font(.caption)
                    .disabled(model.busy || model.checkingTools)
                Text("Экспериментально: исключить ARM32. Только для 64-битных устройств. Исходный APK сохранится.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if model.gisARM64Only && model.gisDynamicSHA != nil {
                    Toggle("Динамические нативные патчи (экспериментально)", isOn: $model.gisDynamicNative)
                        .toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                    Text("Требуются 22/22 уникальных сигнатур и повторная проверка исходного SHA-256. Возможны сбои на Android.")
                        .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                }
                if model.gisARM64Only && (model.apkPresentation?.hasSupportedNativeLibrary == true || model.gisDynamicNative) {
                    Divider()
                    Text("Нативные патчи · экспериментально").font(.caption.weight(.semibold))
                    Toggle("Отключить рекламные и FMCG-истории", isOn: $model.gisAdStories).toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                    Toggle("Отключить доступность Салюта и его интеграцию", isOn: $model.gisSaluteFlag).toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                    Toggle("Отключить баннеры, саморекламу и e-commerce рекламу", isOn: $model.gisBrandedBanners).toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                    Toggle("Отключить коммерческие метки, окраску и рекламу по краям карты", isOn: $model.gisCommercialMarkers).toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                    Toggle("Отключить брендированную рекламу в навигации", isOn: $model.gisNavigationAds).toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                    Toggle("Отключить интеграцию и промо «Звук» (без удаления SDK)", isOn: $model.gisZvukFlags).toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                    if model.gisZvukFlags {
                        Toggle("Изолировать музыкальный интерфейс и ссылки", isOn: $model.gisMusicIsolation)
                            .toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                        Text("Экспериментально: четыре метода «Звук»; объявления JNI и инициализация сохраняются. Android не проверен.")
                            .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                        Toggle("Отключить автозапуск и очистить отладочные строки SDK", isOn: $model.gisMusicCleanup)
                            .toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                        Text("Экспериментально: классы, сервис и ресурсы остаются. Возможны сбои при прямом запуске плеера.")
                            .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                        if model.gisMusicIsolation && model.gisMusicCleanup && model.identity?.knownBuild == true && !model.gisDynamicNative {
                            Toggle("Не запускать SDK и плеер", isOn: $model.gisMusicBlockStartup)
                                .toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                            Text("Экспериментально: только исследованная сборка. JNI не получает ложное уведомление об успехе. Возможен сбой или ожидание инициализации.")
                                .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                            if model.gisMusicBlockStartup {
                                Toggle("Пробное удаление пустых интерфейсов SDK (до 9)", isOn: $model.gisMusicPruning)
                                    .toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                                Text("Требуется точный исходный APK. Ссылки проверяются повторно. Экономия минимальна, Android не проверен.")
                                    .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                                if model.gisMusicPruning {
                                    Toggle("Расширенное удаление групп SDK (до 128 классов)", isOn: $model.gisMusicGroupPruning)
                                        .toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools)
                                    Text("Заменяет режим 9 интерфейсов. Группы до 64 классов; сохраняются внешние и динамические зависимости, обнаруженные статически. Возможны сбои Android.")
                                        .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                                    if model.gisMusicGroupPruning {
                                        Toggle("Вместо удаления — сокращать тела методов", isOn: $model.gisMusicCompactOnly)
                                            .toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools || model.gisMusicMembersOnly)
                                        Toggle("Вместо удаления классов — удалить приватные члены", isOn: $model.gisMusicMembersOnly)
                                            .toggleStyle(.switch).font(.caption).disabled(model.busy || model.checkingTools || model.gisMusicCompactOnly)
                                        Text("До 64 простых приватных полей и методов без прямых ссылок. Сохраняются классы и конструкторы; Android не проверен.")
                                            .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                                        Text("Только void-методы из изолированных групп, до 512 замен. Все классы и сигнатуры сохраняются. Экспериментально.")
                                            .font(.caption2).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                    Text("Шесть экспериментальных опций применяются при сборке. SDK не удаляется полностью.")
                        .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }.padding(12)
    }

    private func preset(_ title: String, icon: String, detail: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(active ? StudioPalette.blue : Color.secondary)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                if active { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor).font(.caption) }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(7)
                .background(active ? StudioPalette.blue.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "terminal.fill").foregroundStyle(StudioPalette.blue)
                Text("Журнал выполнения").font(.headline)
                Spacer(minLength: 4)
                if model.busy { ProgressView().controlSize(.small) }
                Button { model.exportLog() } label: { Image(systemName: "square.and.arrow.down") }
                    .help("Сохранить полный журнал").accessibilityLabel("Сохранить полный журнал").disabled(model.operationJournal.lines.isEmpty)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.operationJournal.text, forType: .string)
                } label: { Image(systemName: "doc.on.doc") }
                    .help("Копировать полный журнал").accessibilityLabel("Копировать полный журнал").disabled(model.operationJournal.lines.isEmpty)
            }
            HStack(spacing: 8) {
                metric("Файлов", model.scanned.map { $0.formatted() } ?? "—")
                metric("Совпадений", model.matches.map { $0.formatted() } ?? "—")
                metric("Этапов", model.total > 0 ? "\(model.step)/\(model.total)" : "—")
                VStack(alignment: .leading, spacing: 2) {
                    elapsedView.font(.subheadline.weight(.semibold)).monospacedDigit()
                    Text("Время").font(.caption2).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            StudioJournalView(lines: model.operationJournal.lines, active: model.busy && model.startedAt != nil && model.endedAt == nil, follow: $model.preferences.followJournal,
                              animate: model.preferences.animateJournal, showTimestamps: model.preferences.journalTimestamps)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor).opacity(reduceTransparency ? 1 : 0.38))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .layoutPriority(10)
        }.padding(10).frame(maxHeight: .infinity)
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func result(_ report: Report) -> some View {
        HStack(spacing: 12) {
            Image(systemName: model.output == nil ? "doc.text.magnifyingglass" : "checkmark.circle.fill")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(model.output == nil ? StudioPalette.blue : Color.green)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.output == nil ? "Итог анализа" : "APK готов").font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(report.analysisSummary)
                    .font(.caption).monospacedDigit().lineLimit(1).help(report.analysisSummary)
                Text("Файлов: \(report.scannedFiles) · Пропущено: \(report.skippedFiles) · Кандидатов: \(report.candidates.count)")
                    .font(.caption2).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                if let audit = report.gisNativeAudit {
                    Text(audit.error == nil ? "ARM64: \(audit.found)/\(audit.features.count) ключей · \(audit.referenced) со ссылками" : "ARM64: диагностика не завершена")
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let output = model.output {
                Button("Показать APK") { NSWorkspace.shared.activateFileViewerSelecting([output]) }
                    .buttonStyle(.borderedProminent)
            } else if !report.canApply, !report.compatiblePatches.isEmpty, Set(report.selected) == model.selected {
                Button("Только совместимые") { model.start(analysis: false, compatibleOnly: true) }.disabled(!ready)
            }
            Button("Подробности") { showReport = true }
        }.padding(10).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var progressColor: Color {
        if model.failed { return .red }
        if model.total > 0 && model.step == model.total { return .green }
        if !model.busy && model.total > 0 && model.step < model.total { return .orange }
        return StudioPalette.blue
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(hasInput ? "Сборка APK" : model.status).font(.subheadline.weight(.medium))
                        .foregroundStyle(!hasInput && model.failed ? Color.red : Color.primary)
                        .lineLimit(1).truncationMode(.tail).textSelection(.enabled).help(model.status)
                    Text(model.preferences.destination == .besideSource ? "Сохранение рядом с исходным, без перезаписи." : "Перед сборкой можно выбрать место сохранения.")
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Button { model.start(analysis: true) } label: {
                    Label("Анализ APK", systemImage: "magnifyingglass")
                }.buttonStyle(.bordered).disabled(!ready)
                Menu {
                    Button("Требовать совпадения всех категорий") { model.start(analysis: false) }
                    Button("Сохранить APK в другом месте…") { model.start(analysis: false, chooseDestination: true, compatibleOnly: true) }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).fixedSize().disabled(!readyToModify)
                    .help("Дополнительные действия")
                Button {
                    model.start(analysis: false, compatibleOnly: true)
                } label: {
                    Label(model.busy ? "Обработка…" : "Модифицировать APK", systemImage: "wand.and.stars")
                        .frame(width: 165)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                }.buttonStyle(StudioPrimaryStyle()).disabled(!readyToModify)
            }
            // Identical progress layout in all phases, including idle.
            let done = min(max(model.step, 0), model.total)
            let total = model.total
            HStack {
                Text(total > 0 ? "Выполнено \(done) из \(total)" : "Ожидание запуска").font(.caption.weight(.semibold))
                if total > 0 {
                    Text("·  Осталось \(total - done)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(total > 0 ? "\(done * 100 / total)%" : "—")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(total > 0 ? progressColor : Color.secondary)
            }.monospacedDigit().frame(height: 17)
            StageTrack(done: done, total: total > 0 ? total : 8, active: model.busy && total > 0, tint: total > 0 ? progressColor : .secondary)
            HStack(spacing: 8) {
                if model.busy && done < total { Text("Этап \(done + 1) из \(total)") }
                Text(model.activity.isEmpty ? model.status : model.activity).lineLimit(1).truncationMode(.middle)
                    .help(model.activity.isEmpty ? model.status : model.activity)
                Spacer(minLength: 0)
            }.font(.caption2).foregroundStyle(.secondary).monospacedDigit().frame(height: 14)
        }.padding(.horizontal, 22).padding(.vertical, 12)
    }

    @ViewBuilder private var elapsedView: some View {
        if let start = model.startedAt {
            TimelineView(.periodic(from: start, by: 1)) { context in
                let end = model.endedAt ?? context.date
                let seconds = max(0, Int(end.timeIntervalSince(start)))
                Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                    .help(model.busy ? "Последний вывод \(max(0, Int(end.timeIntervalSince(model.lastMessageAt ?? start)))) с назад" : "Время обработки")
            }
        } else {
            Text("—")
        }
    }

    private var patchesSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Выбор модификаций").font(.title2.bold())
                Spacer()
                Text("\(model.selected.count) / \(model.availablePatches.count)").monospacedDigit().foregroundStyle(.secondary)
            }
            HStack {
                Button("Все") { model.selected = Set(model.availablePatches) }
                Button("Рекомендуемые") { model.selected = model.profile?.recommended ?? [] }
                Button("Снять все") { model.selected.removeAll() }
                Spacer()
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(model.availablePatches) { patch in
                        Toggle(isOn: Binding(get: { model.selected.contains(patch) }, set: { enabled in
                            if enabled { model.selected.insert(patch) } else { model.selected.remove(patch) }
                        })) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(patch.title).font(.subheadline.weight(.medium))
                                Text(patch.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.toggleStyle(.checkbox)
                    }
                }.padding(4)
            }.frame(height: 340)
            HStack {
                Text("Патчи экспериментальные. Строгая проверка обязательна.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Готово") { showPatches = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 620)
    }

    private var reportSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Отчёт совместимости").font(.title2.bold())
            if let report = model.report {
                Text(report.analysisSummary).font(.subheadline.monospacedDigit())
                Text("Файлов: \(report.scannedFiles) · Пропущено: \(report.skippedFiles) · Кандидатов: \(report.candidates.count)")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                if let applied = report.appliedPatches {
                    Text("Применено: \(applied.count)/\(report.selected.count) · Исключено: \(report.excludedPatches.count)")
                        .font(.caption).foregroundStyle(report.excludedPatches.isEmpty ? Color.secondary : Color.orange)
                    if !report.excludedPatches.isEmpty {
                        Text(report.excludedPatches.map(\.title).joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let members = report.gisMusicPruning?.memberAudit {
                    Text("SDK: \(members.declaredFields) полей · \(members.declaredMethods) методов · \(members.constructors) конструкторов")
                        .font(.caption).foregroundStyle(Color.secondary)
                    Text("Без прямой ссылки: \(members.privateFieldsWithoutMemberReference) приватных полей · \(members.privateMethodsWithoutMemberReference) методов")
                        .font(.caption2).foregroundStyle(Color.secondary)
                }
                if let pruning = report.gisMusicPruning {
                    if let removal = pruning.memberRemoval {
                        Text("Звук: удалено \(removal.fields.count) полей · \(removal.methods.count) методов")
                            .font(.caption).foregroundStyle(Color.secondary)
                    } else if let compact = pruning.compaction {
                        Text("Звук: сокращено \(compact.methods.count) методов · \(compact.changedClasses) классов · сохранены все объявления")
                            .font(.caption).foregroundStyle(Color.secondary)
                    } else {
                        Text("Удаление классов «Звук»: \(pruning.removed.count)/\(pruning.considered) · сохранено \(pruning.retained.count) · групп \(pruning.groups?.count ?? 0)")
                            .font(.caption).foregroundStyle(Color.secondary)
                    }
                }
                if let isolation = report.gisMusicIsolation {
                    Text("Изоляция «Звук»: \(isolation.changedMethods + isolation.alreadyIsolated)/\(isolation.methods.count) методов")
                        .font(.caption).foregroundStyle(Color.secondary)
                }
                if let cleanup = report.gisMusicCleanup {
                    Text("Звук: \(cleanup.filesChanged)/\(cleanup.sdkFiles) файлов · удалено \(cleanup.debugLinesRemoved) директив .line · автозапуск \(cleanup.initializerRemoved ? "удалён" : "отсутствовал")")
                        .font(.caption).foregroundStyle(Color.secondary)
                }
                if let verification = report.gisNativeVerification {
                    Text("ARM64: \(verification.instructionCount) инструкций · \(verification.dynamic ? "динамический" : "фиксированный") план · SHA-256 проверен")
                        .font(.caption).foregroundStyle(Color.secondary)
                    Text("SHA-256 результата: " + verification.resultSHA256)
                        .font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if let ads = report.universalAds {
                            ForEach(Array(ads.lines.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.caption2).textSelection(.enabled)
                            }
                            if let audit = ads.privacy {
                                DisclosureGroup("Приватность: \(audit.categories.filter { $0.total > 0 }.count)/\(audit.categories.count) категорий") {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("Нативные строки: \(audit.nativeScanned)/\(audit.nativeExpected) библиотек").font(.caption2)
                                        if !audit.nativeSkipped.isEmpty {
                                            DisclosureGroup("Не проверены: \(audit.nativeSkipped.count)") {
                                                ForEach(audit.nativeSkipped, id: \.self) { path in Text(path).font(.caption2).textSelection(.enabled) }
                                            }
                                        }
                                        ForEach(audit.categories) { category in
                                            DisclosureGroup(category.category.title + " · " + String(category.total)) {
                                                ForEach(category.counts) { count in
                                                    Text("\(count.kind.title): \(count.count)").font(.caption2)
                                                }
                                                ForEach(category.examples) { evidence in
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(evidence.kind.title + " · " + evidence.explanation).font(.caption2)
                                                        Text(evidence.file + ":" + String(evidence.line)).font(.caption2).foregroundStyle(.secondary)
                                                        Text(evidence.target).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                                }
                                            }.font(.caption)
                                        }
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            ForEach(ads.findings) { finding in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text((finding.modification?.title ?? "Требует проверки") + " · " + finding.sdk)
                                        .font(.caption.weight(.medium))
                                    Text(finding.file + ":" + String(finding.line)).font(.caption2).foregroundStyle(.secondary)
                                    Text(finding.target).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        if !report.signingLines.isEmpty {
                            DisclosureGroup("Подпись APK и совместимость") {
                                ForEach(Array(report.signingLines.enumerated()), id: \.offset) { _, line in
                                    Text(line).font(.caption2).textSelection(.enabled)
                                }
                            }.font(.subheadline)
                        }
                        if let verification = report.maxDEXVerification {
                            ForEach(Array(verification.lines.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.caption2).textSelection(.enabled)
                            }
                        }
                        if let methods = report.maxMethodAudit {
                            DisclosureGroup("MAX: объявления DEX") {
                                ForEach(Array(methods.lines.enumerated()), id: \.offset) { _, line in
                                    Text(line).font(.caption2).textSelection(.enabled)
                                }
                            }.font(.subheadline)
                        }
                        if let maxAudit = report.maxPrivacyAudit {
                            DisclosureGroup("MAX: диагностика SDK") {
                                ForEach(Array(maxAudit.lines.enumerated()), id: \.offset) { _, line in
                                    Text(line).font(.caption2).textSelection(.enabled)
                                }
                            }.font(.subheadline)
                        }
                        if let music = report.gisMusicInventory {
                            DisclosureGroup("SDK «Звук»: \(music.sdkClasses) классов · \(music.externalEdges) внешних связей") {
                                VStack(alignment: .leading, spacing: 5) {
                                    ForEach(music.dex) { dex in
                                        DisclosureGroup("\(dex.name): \(dex.sdkClasses)/\(dex.classCount)") {
                                            Text("Классы интеграции: \(dex.integrationClasses) · внешние связи: \(dex.externalEdges)")
                                                .font(.caption2)
                                            if let refs = dex.memberReferences {
                                                Text("SDK: \(refs.sdkMethodIDs) method_id · \(refs.sdkFieldIDs) field_id")
                                                    .font(.caption2)
                                                Text("Внешние сигнатуры: \(refs.externalMethodSignatures) методов · \(refs.externalFieldSignatures) полей")
                                                    .font(.caption2)
                                            }
                                            ForEach(Array(dex.examples.enumerated()), id: \.offset) { _, edge in
                                                Text(edge).font(.caption2).textSelection(.enabled)
                                            }
                                        }.font(.caption)
                                    }
                                    ForEach(Array(music.manifestComponents.enumerated()), id: \.offset) { _, component in
                                        Text(component).font(.caption2).textSelection(.enabled)
                                    }
                                    if let error = music.error { Text(error).font(.caption2).foregroundStyle(Color.orange) }
                                    Text("Неполный граф: JNI, рефлексия, вызовы и ресурсы могут содержать другие зависимости.")
                                        .font(.caption2).foregroundStyle(Color.secondary)
                                }
                            }.font(.subheadline)
                        }
                        if let binary = report.gisMusicBinaryAudit {
                            DisclosureGroup("SDK: JNI, нативные строки и ресурсы") {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(Array(binary.lines.enumerated()), id: \.offset) { _, line in
                                        Text(line).font(.caption2).textSelection(.enabled)
                                    }
                                    ForEach(binary.nativeEvidence + binary.resourceEvidence) { file in
                                        DisclosureGroup(file.path) {
                                            ForEach(file.sdkClasses + file.integrationClasses + file.jniSymbols, id: \.self) { name in
                                                Text(name).font(.caption2).textSelection(.enabled)
                                            }
                                        }.font(.caption2)
                                    }
                                    DisclosureGroup("Имена ресурсов zvuk_: \(binary.resourceNames.count)") {
                                        ForEach(binary.resourceNames, id: \.self) { name in
                                            Text(name).font(.caption2).textSelection(.enabled)
                                        }
                                    }
                                }
                            }.font(.subheadline)
                        }
                        if let resources = report.gisResourceAudit {
                            DisclosureGroup("Таблица ресурсов «Звук»: \(resources.sdkResources.count) ID") {
                                VStack(alignment: .leading, spacing: 5) {
                                    ForEach(Array(resources.lines.enumerated()), id: \.offset) { _, line in
                                        Text(line).font(.caption2).textSelection(.enabled)
                                    }
                                    ForEach(resources.kinds) { kind in
                                        Text("\(kind.name): \(kind.count)").font(.caption2)
                                    }
                                    DisclosureGroup("Идентификаторы и файлы") {
                                        ForEach(resources.sdkResources) { resource in
                                            DisclosureGroup("0x" + String(resource.id, radix: 16) + " · " + resource.name) {
                                                Text("\(resource.type) · вариантов \(resource.variants) · " + (resource.tableProtected ? "защищён таблицей" : "не подтверждён для удаления"))
                                                    .font(.caption2)
                                                ForEach(resource.files, id: \.self) { path in
                                                    Text(path).font(.caption2).textSelection(.enabled)
                                                }
                                            }.font(.caption2)
                                        }
                                    }
                                    Text("Требуется проверка ссылок из DEX, XML и нативного кода. Ресурсы сохраняются без изменений.")
                                        .font(.caption2).foregroundStyle(Color.secondary)
                                }
                            }.font(.subheadline)
                        }
                        if let references = report.gisResourceReferences {
                            DisclosureGroup("Ссылки на ресурсы SDK: \(references.protectedIDs.count) защищённых ID") {
                                VStack(alignment: .leading, spacing: 5) {
                                    ForEach(Array(references.lines.enumerated()), id: \.offset) { _, line in
                                        Text(line).font(.caption2).textSelection(.enabled)
                                    }
                                    DisclosureGroup("DEX и XML") {
                                        ForEach(references.dex + references.xml) { file in
                                            Text("\(file.path): \(file.ids.count) ID").font(.caption2)
                                        }
                                    }
                                    DisclosureGroup("ID без обнаруженной ссылки") {
                                        ForEach(references.remainingIDs, id: \.self) { id in
                                            Text("0x" + String(id, radix: 16)).font(.caption2).textSelection(.enabled)
                                        }
                                    }
                                }
                            }.font(.subheadline)
                        }
                        if let graph = report.gisMusicGraph {
                            DisclosureGroup("Граф SDK: \(graph.scannedClasses)/\(graph.expectedClasses) классов") {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(Array(graph.lines.enumerated()), id: \.offset) { _, line in
                                        Text(line).font(.caption2).textSelection(.enabled)
                                    }
                                    DisclosureGroup("Примеры внешних зависимостей") {
                                        ForEach(Array(graph.examples.enumerated()), id: \.offset) { _, edge in
                                            Text(edge).font(.caption2).textSelection(.enabled)
                                        }
                                    }
                                    if !graph.candidateExamples.isEmpty {
                                        DisclosureGroup("Кандидаты только для ручной проверки") {
                                            ForEach(graph.candidateExamples, id: \.self) { name in
                                                Text(name).font(.caption2).textSelection(.enabled)
                                            }
                                        }
                                    }
                                }
                            }.font(.subheadline)
                        }
                        if let audit = report.gisNativeAudit {
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 5) {
                                    if let sha = audit.sha256 {
                                        Text("SHA-256: " + sha).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                                    }
                                    if let error = audit.error {
                                        Text(error).font(.caption).foregroundStyle(Color.orange)
                                    } else {
                                        Text(audit.knownLibrary ? "Известная библиотека: \(audit.matchedInstructions)/\(audit.expectedInstructions) инструкций" : (audit.dynamicEligible ? "Доступен экспериментальный динамический режим" : "Неизвестная библиотека: только диагностика"))
                                            .font(.caption).foregroundStyle(audit.knownLibrary ? Color.green : Color.orange)
                                        Text("Найдено: \(audit.found)/\(audit.features.count) ключей · Со ссылками: \(audit.referenced)")
                                            .font(.caption).monospacedDigit()
                                        if let signatures = audit.signatures {
                                            DisclosureGroup("Сигнатуры: \(audit.uniqueSignatures)/\(signatures.count) однозначных") {
                                                ForEach(signatures) { site in
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text("Исходное смещение: 0x" + String(site.originalOffset, radix: 16))
                                                            .font(.caption2).textSelection(.enabled)
                                                        Text(site.offsets.isEmpty ? "Не найдено" : site.offsets.count > 1 ? "Неоднозначно (2 или более)" : "Один кандидат")
                                                            .font(.caption2).foregroundStyle(site.unique ? Color.secondary : Color.orange)
                                                        ForEach(site.offsets, id: \.self) { offset in
                                                            Text("Кандидат: 0x" + String(offset, radix: 16))
                                                                .font(.caption2).textSelection(.enabled)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        if let matches = audit.relocationSignatures {
                                            DisclosureGroup("Маскированные сигнатуры: \(audit.uniqueRelocations)/\(matches.count)") {
                                                Text("Кандидаты с проверкой контекста перехода; не разрешают запись.").font(.caption2)
                                                ForEach(matches) { site in
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text("Исходное: 0x" + String(site.originalOffset, radix: 16)).font(.caption2)
                                                        Text(site.searchLimited ? "Лимит поиска" : site.offsets.isEmpty ? "Не найдено" : site.unique ? "Один кандидат" : "Неоднозначно (2 или более)")
                                                            .font(.caption2).foregroundStyle(site.unique ? Color.secondary : Color.orange)
                                                        ForEach(site.offsets, id: \.self) { offset in
                                                            Text("Кандидат: 0x" + String(offset, radix: 16)).font(.caption2).textSelection(.enabled)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        if let proposal = audit.proposal {
                                            DisclosureGroup("План-кандидат: \(proposal.resolved)/\(proposal.expected) · \(proposal.completeGroups)/\(proposal.groups.count) групп") {
                                                Text("JSON-план только для диагностики. При сборке выполняется новый поиск по исходному SHA-256.").font(.caption2)
                                                ForEach(proposal.groups) { group in
                                                    DisclosureGroup("\(group.title) · \(group.changes.count)/\(group.expected)") {
                                                        ForEach(group.changes) { change in
                                                            Text("0x" + String(change.offset, radix: 16) + ": " + String(change.oldWord, radix: 16) + " → " + String(change.newWord, radix: 16))
                                                                .font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                                                        }
                                                        ForEach(group.unresolved, id: \.self) { offset in
                                                            Text("Не подтверждено: 0x" + String(offset, radix: 16))
                                                                .font(.caption2).foregroundStyle(Color.orange)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        ForEach(audit.features) { feature in
                                            DisclosureGroup {
                                                ForEach(feature.anchors, id: \.self) { offset in
                                                    Text("Строка: 0x" + String(offset, radix: 16)).font(.caption2).textSelection(.enabled)
                                                }
                                                ForEach(Array(feature.references.enumerated()), id: \.offset) { _, reference in
                                                    Text("ADRP 0x" + String(reference.adrpOffset, radix: 16) + " → ADD 0x" + String(reference.addOffset, radix: 16))
                                                        .font(.caption2).textSelection(.enabled)
                                                }
                                                if feature.truncated { Text("Достигнут лимит диагностики").font(.caption2) }
                                            } label: {
                                                Text("\(feature.key) · \(feature.anchors.count)/\(feature.references.count)")
                                                    .font(.caption2)
                                            }
                                        }
                                    }
                                    Text("Кандидаты не подтверждают работоспособность Android.").font(.caption2).foregroundStyle(Color.secondary)
                                    DisclosureGroup("Файлы SDK: \(audit.sdkCandidates.count)" + (audit.sdkInventoryTruncated ? "+" : "")) {
                                        Text("Поиск по именам; не доказательство отсутствия зависимостей.").font(.caption2)
                                        ForEach(audit.sdkCandidates, id: \.self) { path in
                                            Text(path).font(.caption2).textSelection(.enabled)
                                        }
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            } label: {
                                Text("Нативная диагностика 2ГИС").font(.subheadline.weight(.semibold))
                            }
                        }
                        ForEach(report.compatibility) { item in
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.status).font(.caption).foregroundStyle(.secondary)
                                    ForEach(Array(report.candidates.filter { $0.patch == item.patch }.enumerated()), id: \.offset) { _, hit in
                                        Text("Кандидат · \(hit.file): \(hit.target)")
                                            .font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                                    }
                                    ForEach(item.missingRules, id: \.self) { Text("Нет: \($0)").font(.caption2).textSelection(.enabled) }
                                    ForEach(item.ambiguousRules, id: \.self) { Text("Дубликат: \($0)").font(.caption2).textSelection(.enabled) }
                                    ForEach(item.unexpectedRules, id: \.self) { Text("Неожиданно: \($0)").font(.caption2).textSelection(.enabled) }
                                    ForEach(Array(report.hits.filter { $0.patch == item.patch }.enumerated()), id: \.offset) { _, hit in
                                        Text("\(hit.file): \(hit.target)").font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            } label: {
                                HStack {
                                    Text(item.patch.title)
                                    Spacer()
                                    Text("\(item.matched)/\(item.expected)").monospacedDigit()
                                        .foregroundStyle(item.ready ? Color.green : Color.orange)
                                }.font(.subheadline)
                            }
                        }
                    }.padding(4)
                }.frame(height: 340)
            }
            HStack {
                Button("Сохранить JSON…") { model.exportReport() }
                Spacer()
                Button("Закрыть") { showReport = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 660)
    }


}


#else
import Foundation
@main struct UnsupportedPlatform { static func main() { print("GUI доступен на macOS 13 или новее. Для проверки ядра: swift test") } }
#endif
