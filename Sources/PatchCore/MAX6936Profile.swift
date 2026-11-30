import Foundation

/// Confirmed from original MAX 26.42.0 (6936), not copied from WhiteMAX.
/// Only named telemetry entry points. Do not patch authentication, transport,
/// device attestation, package checks or certificate validation.
enum MAX6936Profile {
    private static let tracker = "Lcom/my/tracker/MyTracker;"
    static let eventIDs: Set<String> = Set([
        "flush()V", "trackEvent(Ljava/lang/String;)V",
        "trackEvent(Ljava/lang/String;Ljava/util/Map;)V"
    ].map { tracker + "->" + $0 })
    static let eventAlternatives: [String: [String: String]] = [
        tracker + "->flush()V": [
            VKVideo57043Profile.trackerEngine + "->a()V": "Lp6n;->c(Lr95;)V"
        ],
        tracker + "->trackEvent(Ljava/lang/String;Ljava/util/Map;)V": [
            VKVideo57043Profile.trackerEngine + "->a(Ljava/lang/String;Ljava/util/Map;)V": "Lp6n;->c(Lr95;)V"
        ]
    ]
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .maxTrackerStartup, owner: tracker,
              signature: "initTracker(Ljava/lang/String;Landroid/app/Application;)V",
              action: .guardedNoReport(true, [
                "Ljava/util/concurrent/atomic/AtomicInteger;->compareAndSet(II)Z",
                "Lp6n;-><init>(Landroid/app/Application;Lssk;Lcln;Lkoc;)V",
                "Landroid/app/Application;->registerActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V"
              ]))
    ]
}
