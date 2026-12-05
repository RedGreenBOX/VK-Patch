import Foundation

/// Exact reference alternatives verified in VK 10.1 (62555).
/// Keep the existing semantic rule, method identity, staticness and all other
/// body guards. No arbitrary obfuscated name or method-prefix matching.
enum VK62555Guards {
    static let alternatives: [String: String] = [
        "Lxsna/fff;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeClick;)V":
            "Lxsna/hif;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeClick;)V",
        "Lxsna/orp0;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeAction;)V":
            "Lxsna/zvp0;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeAction;)V",
        "Lxsna/fs7;->n()Lxsna/oqy0;":
            "Lxsna/nr7;->n()Lxsna/ywy0;",
        "Lxsna/uzg1;->b(Ljava/lang/String;)V":
            "Lxsna/z4h1;->b(Ljava/lang/String;)V",
        "Lxsna/uzg1;->c(Ljava/lang/String;)V":
            "Lxsna/z4h1;->c(Ljava/lang/String;)V",
        "Lxsna/uzg1;->a(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;)V":
            "Lxsna/z4h1;->a(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;)V",
        "Lxsna/bdb1;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V":
            "Lxsna/ggh0;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V",
        "Lcom/vk/metrics/eventtracking/VkMainTracker;->m(Lxsna/egz;)V":
            "Lcom/vk/metrics/eventtracking/VkMainTracker;->m(Lxsna/ngz;)V",
        "Lxsna/on41;->k(Lcom/vk/metrics/eventtracking/Event;)V":
            "Lxsna/iu41;->k(Lcom/vk/metrics/eventtracking/Event;)V"
    ]

    static func matches(rule: PrivacyProfile.Rule, owner: String, marker: String, reference: String) -> Bool {
        guard alternatives[marker] == reference else { return false }
        switch rule.patch {
        case .contactStats:
            return owner == "Lxsna/bln;" && rule.owner == InternalTelemetryProfile.contacts
        case .measurementTelemetry:
            return owner == NativeTelemetryProfile.measurement && rule.owner == owner
        case .vkEventTracking, .vkTrackerDispatch:
            return owner == NativeTelemetryProfile.tracker && rule.owner == owner
        default:
            return false
        }
    }
}
