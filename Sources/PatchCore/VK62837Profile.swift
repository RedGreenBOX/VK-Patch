import Foundation

/// Guarded alternatives verified against VK 10.2 (62837).
enum VK62837Profile {
    static let aliases = [
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/ehp;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/hep;)V",
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/ehp;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/hep;)V",
        "Lcom/vk/stat/AppStartReporter;->e(Lxsna/pw3;)V": "Lcom/vk/stat/AppStartReporter;->e(Lxsna/zx3;)V",
        "Lxsna/non;->a()V": "Lxsna/ojn;->a()V",
        "Lxsna/non;->b()V": "Lxsna/ojn;->b()V",
        "Lxsna/non;->c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V":
            "Lxsna/ojn;->c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V",
        "Lxsna/msp;->c(Ljava/util/ArrayList;)V": "Lxsna/cqp;->c(Ljava/util/ArrayList;)V",
        "Lxsna/osp;->o(Ljava/lang/String;Lxsna/k0w;Lcom/vk/dto/common/id/UserId;)Z":
            "Lxsna/fqp;->n(Ljava/lang/String;Lxsna/fwv;Lcom/vk/dto/common/id/UserId;)Z",
        "Lxsna/osp;->c(Ljava/lang/String;Lxsna/xrm0;)Lxsna/gzz0;":
            "Lxsna/fqp;->c(Ljava/lang/String;Lxsna/yim0;)Lxsna/fkz0;"
    ]

    static func invokeAlternative(for patch: Patch, owner: String, marker: String) -> String? {
        switch patch {
        case .contactStats where owner == "Lxsna/non;":
            if marker == "Lxsna/fs7;->n()Lxsna/oqy0;" { return "Lxsna/fr7;->b()Lxsna/z4z0;" }
            return marker.replacingOccurrences(of: "Lxsna/fff;->", with: "Lxsna/ojf;->")
                .replacingOccurrences(of: "Lxsna/orp0;->", with: "Lxsna/h2q0;->")
        case .vkEventTracking where owner == NativeTelemetryProfile.tracker:
            if marker == "Lxsna/bdb1;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" {
                return "Lxsna/l0c1;-><init>(Lcom/vk/metrics/eventtracking/Event;Lcom/vk/metrics/eventtracking/VkMainTracker;)V"
            }
            return marker.replacingOccurrences(of: "->m(Lxsna/egz;)V", with: "->m(Lxsna/klz;)V")
        case .vkTrackerDispatch where owner == NativeTelemetryProfile.tracker:
            return marker.replacingOccurrences(of: "Lxsna/on41;->", with: "Lxsna/k651;->")
        default:
            return nil
        }
    }
}
