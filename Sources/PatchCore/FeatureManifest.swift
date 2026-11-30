import Foundation

/// Dedicated Android entry points. Shared players, search and notification
/// components are intentionally outside these exact component names.
enum FeatureManifest {
    struct Rule: Hashable {
        let patch: Patch
        let element: String
        let component: String

        var id: String { "manifest:component:" + component }
        var hit: Hit { Hit(patch: patch, file: "AndroidManifest.xml", target: component, ruleID: id) }
    }

    static let rules = [
        Rule(patch: .vkMarusia, element: "activity", component: "com.vkontakte.android.activities.AssistantSendMsgActivity"),
        Rule(patch: .vkMarusia, element: "service", component: "com.vkontakte.android.AssistantVerificationService"),
        Rule(patch: .vkClips, element: "activity", component: "com.vk.clips.playlists.ui.picker.ClipsPlaylistPickerFragmentWrapperActivity"),
        Rule(patch: .vkClips, element: "activity", component: "com.vk.sharing.core.picker.ClipsAuthorPickerActivity"),
        Rule(patch: .vkClips, element: "activity", component: "com.vk.clips.edit.editor.ClipsChoosePreviewActivity"),
        Rule(patch: .gisAssistant, element: "service", component: "ru.assistant.mobile.core.assistantb2c.voicemode.presentation.notification.VoiceModeBackgroundService")
    ]

    static func canonical(_ name: String, package: String) -> String {
        if name.hasPrefix(".") { return package + name }
        if !name.contains(".") { return package + "." + name }
        return name
    }

    static let patches = Set(rules.map(\.patch))
    static func canChangeManifest(_ patches: [Patch]?) -> Bool {
        guard let patches else { return false }
        return patches.contains(.manifestPrivacy) || !Self.patches.isDisjoint(with: patches)
    }
}
