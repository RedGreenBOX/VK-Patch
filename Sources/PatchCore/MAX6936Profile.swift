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
    // 6936 has an obfuscated OneLog implementation; 6856 uses named
    // OneLogImpl. Keep existing queue cleanup/flush and transports intact.
    static let oneLogRules: [PrivacyProfile.Rule] = [
        .init(patch: .maxOneLog, owner: "Lru/ok/android/onelog/GlobalOneLogAppender;",
              signature: "a(Lpid;)V", action: .guardedNoReport(false, ["Lnid;->a(Lpid;)V"])),
        .init(patch: .maxOneLog, owner: "Lnid;", signature: "a(Lpid;)V",
              action: .guardedNoReport(false, ["Lpid;->b()Ljava/lang/String;",
                  "Lzo4;->f(Ljava/lang/String;)Lzo4;", "Lzo4;->a(Lpid;)V"])),
        .init(patch: .maxOneLog, owner: "Lzo4;", signature: "a(Lpid;)V",
              action: .guardedNoReport(false, ["Lzo4;->h()Lc2n;", "Lc2n;->a(Lpid;)V"]))
    ]

    static let rules: [PrivacyProfile.Rule] = oneLogRules + [
        .init(patch: .maxTrackerStartup, owner: tracker,
              signature: "initTracker(Ljava/lang/String;Landroid/app/Application;)V",
              action: .guardedNoReport(true, [
                "Ljava/util/concurrent/atomic/AtomicInteger;->compareAndSet(II)Z",
                "Lp6n;-><init>(Landroid/app/Application;Lssk;Lcln;Lkoc;)V",
                "Landroid/app/Application;->registerActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V"
              ]))
    ]
}
