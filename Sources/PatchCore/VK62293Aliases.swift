import Foundation

/// Alternative exact identities observed in VK 62293 and 62555 DEX. Keep the original
/// rule ID and body guard so strict compatibility treats alternatives as one
/// semantic rule; if both definitions match, preflight rejects ambiguity.
enum VK62293Aliases {
    static let canonical: [String: String] = [
        "Lxsna/lrp;->n(Ljava/lang/String;Lxsna/qwv;Lcom/vk/dto/common/id/UserId;)Z":
            "Lxsna/fqp;->n(Ljava/lang/String;Lxsna/fwv;Lcom/vk/dto/common/id/UserId;)Z",
        "Lxsna/lrp;->c(Ljava/lang/String;Lxsna/imm0;)Lxsna/pqz0;":
            "Lxsna/fqp;->c(Ljava/lang/String;Lxsna/yim0;)Lxsna/fkz0;",
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/sfp;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/hep;)V",
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/sfp;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/hep;)V",
        "Lcom/vk/stat/AppStartReporter;->e(Lxsna/hx3;)V":
            "Lcom/vk/stat/AppStartReporter;->e(Lxsna/zx3;)V",
        "Lxsna/bln;->a()V":
            "Lxsna/ojn;->a()V",
        "Lxsna/bln;->b()V":
            "Lxsna/ojn;->b()V",
        "Lxsna/bln;->c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V":
            "Lxsna/ojn;->c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V",
        "Lxsna/irp;->c(Ljava/util/ArrayList;)V":
            "Lxsna/cqp;->c(Ljava/util/ArrayList;)V",
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/aip;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/hep;)V",
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/aip;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/hep;)V",
        "Lcom/vk/stat/AppStartReporter;->e(Lxsna/cy3;)V":
            "Lcom/vk/stat/AppStartReporter;->e(Lxsna/zx3;)V",
        "Lxsna/lpn;->a()V": "Lxsna/ojn;->a()V",
        "Lxsna/lpn;->b()V": "Lxsna/ojn;->b()V",
        "Lxsna/lpn;->c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V":
            "Lxsna/ojn;->c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V",
        "Lxsna/qtp;->c(Ljava/util/ArrayList;)V": "Lxsna/cqp;->c(Ljava/util/ArrayList;)V",
        "Lxsna/stp;->o(Ljava/lang/String;Lxsna/g0w;Lcom/vk/dto/common/id/UserId;)Z":
            "Lxsna/fqp;->n(Ljava/lang/String;Lxsna/fwv;Lcom/vk/dto/common/id/UserId;)Z",
        "Lxsna/stp;->c(Ljava/lang/String;Lxsna/rqm0;)Lxsna/szz0;":
            "Lxsna/fqp;->c(Ljava/lang/String;Lxsna/yim0;)Lxsna/fkz0;"
    ]
    static let contactMarkers: [String: String] = [
        "Lxsna/fff;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeClick;)V":
            "Lxsna/wkf;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeClick;)V",
        "Lxsna/orp0;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeAction;)V":
            "Lxsna/k1q0;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeAction;)V",
        "Lxsna/fs7;->n()Lxsna/oqy0;": "Lxsna/qu7;->n()Lxsna/a6z0;"
    ]
    static func identities(selected: Set<Patch>) -> Set<String> {
        Set(canonical.compactMap { identity, target in
            guard let rule = PrivacyProfile.byID[target], selected.contains(rule.patch) else { return nil }
            return identity
        })
    }
}
