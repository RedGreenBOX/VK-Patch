import Foundation

/// Dedicated Android entry points. Shared players, search and notification
/// components are intentionally outside these exact component names.
enum FeatureManifest {
    struct Rule: Hashable {
        let patch: Patch
        let element: String
        let component: String
        let exactValue: String?

        init(patch: Patch, element: String, component: String, exactValue: String? = nil) {
            self.patch = patch; self.element = element; self.component = component; self.exactValue = exactValue
        }

        var id: String { "manifest:component:" + component }
        var hit: Hit { Hit(patch: patch, file: "AndroidManifest.xml", target: component, ruleID: id) }
    }

    static let rules = [
        Rule(patch: .vkMarusia, element: "activity", component: "com.vkontakte.android.activities.AssistantSendMsgActivity"),
        Rule(patch: .vkMarusia, element: "service", component: "com.vkontakte.android.AssistantVerificationService"),
        Rule(patch: .vkClips, element: "activity", component: "com.vk.clips.playlists.ui.picker.ClipsPlaylistPickerFragmentWrapperActivity"),
        Rule(patch: .vkClips, element: "activity", component: "com.vk.sharing.core.picker.ClipsAuthorPickerActivity"),
        Rule(patch: .vkClips, element: "activity", component: "com.vk.clips.edit.editor.ClipsChoosePreviewActivity"),
        Rule(patch: .yandexAliceSystemAssistant, element: "service", component: "com.yandex.browser.speech.alice.wakeup.AliceRealmeWakeupService"),
        Rule(patch: .yandexAliceSystemAssistant, element: "service", component: "com.yandex.browser.standalonecloud.enter.StandaloneCloudInteractionService"),
        Rule(patch: .yandexAliceSystemAssistant, element: "service", component: "com.yandex.browser.standalonecloud.StandaloneCloudInteractionSessionService"),
        Rule(patch: .gisAssistant, element: "service", component: "ru.assistant.mobile.core.assistantb2c.voicemode.presentation.notification.VoiceModeBackgroundService"),
        Rule(patch: .maxTracer, element: "meta-data", component: "ru.ok.tracer.startup.Initializer@b7b8ba75-c336-4dee-8e2a-64ef488e0218", exactValue: "ru.ok.tracer.crash.report.CrashReportInitializer"),
        Rule(patch: .maxTracer, element: "meta-data", component: "ru.ok.tracer.startup.Initializer@06f2fae1-db2b-4f87-bc14-fc15c26da3b9", exactValue: "ru.ok.tracer.performance.metrics.PerformanceMetricsInitializer"),
        Rule(patch: .maxTracerStorage, element: "meta-data", component: "ru.ok.tracer.startup.Initializer@c776f0d5-2110-4920-b53e-7b72536d8135", exactValue: "ru.ok.tracer.heap.dumps.HeapDumpInitializer"),
        Rule(patch: .maxTracerStorage, element: "meta-data", component: "ru.ok.tracer.startup.Initializer@0d46a772-bffc-4ede-ac88-5dcaf5f822c1", exactValue: "ru.ok.tracer.disk.usage.DiskUsageInitializer")
    ]

    static func canonical(_ name: String, package: String) -> String {
        if name.hasPrefix(".") { return package + name }
        if !name.contains(".") { return package + "." + name }
        return name
    }

    static let patches = Set(rules.map(\.patch)).union([.videoIndependentInstall])
    static func canChangeManifest(_ patches: [Patch]?) -> Bool {
        guard let patches else { return false }
        return patches.contains(.manifestPrivacy) || !Self.patches.isDisjoint(with: patches)
    }
}
