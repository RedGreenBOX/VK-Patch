import Foundation

/// Dedicated analytics dispatch boundaries found in the supplied VK 62209 DEX.
/// Never replace the shared task executor, authentication flow or conditional
/// user-property deletion; only the exact event/ad-impression operations.
enum AnalyticsDispatchProfile {
    static let google = "Lcom/google/android/gms/internal/measurement/"
    static let service = google + "zzcc;"
    static let tracker = "Lcom/vk/metrics/eventtracking/VkMainTracker;"
    static let event = "Lcom/vk/metrics/eventtracking/Event;"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .measurementDispatch, owner: google + "zzds;", signature: "zza()V",
              action: .guardedNoReport(false, [
                google + "zzef;->zze(" + google + "zzef;)" + service,
                service + "->logEvent(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;ZZJ)V"
              ])),
        .init(patch: .measurementDispatch, owner: google + "zzcy;", signature: "zza()V",
              action: .guardedNoReport(false, [
                google + "zzef;->zze(" + google + "zzef;)" + service,
                service + "->beginAdUnitExposure(Ljava/lang/String;J)V"
              ])),
        .init(patch: .measurementDispatch, owner: google + "zzcz;", signature: "zza()V",
              action: .guardedNoReport(false, [
                google + "zzef;->zze(" + google + "zzef;)" + service,
                service + "->endAdUnitExposure(Ljava/lang/String;J)V"
              ])),
        .init(patch: .vkTrackerDispatch, owner: tracker, signature: "v(" + event + ")V",
              action: .guardedNoReport(false, [
                event + "->a()Ljava/util/Set;",
                tracker + "->p()Ljava/util/List;",
                "Lxsna/on41;->k(" + event + ")V",
                "Ljava/util/Set;->containsAll(Ljava/util/Collection;)Z"
              ]))
    ]
}
