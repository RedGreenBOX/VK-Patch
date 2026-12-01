import Foundation

/// Alternative exact identities observed in VK 62293 DEX. Keep the original
/// rule ID and body guard so strict compatibility treats alternatives as one
/// semantic rule; if both definitions match, preflight rejects ambiguity.
enum VK62293Aliases {
    static let canonical: [String: String] = [
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/aip;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/hep;)V",
        "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/aip;)V":
            "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->setCustomKeys(Lxsna/hep;)V",
        "Lcom/vk/stat/AppStartReporter;->e(Lxsna/cy3;)V":
            "Lcom/vk/stat/AppStartReporter;->e(Lxsna/zx3;)V"
    ]
    static func identities(selected: Set<Patch>) -> Set<String> {
        Set(canonical.compactMap { identity, target in
            guard let rule = PrivacyProfile.byID[target], selected.contains(rule.patch) else { return nil }
            return identity
        })
    }
}
