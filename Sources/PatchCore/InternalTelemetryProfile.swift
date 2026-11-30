import Foundation

/// Exact method and invocation identities verified in the attached 62209 APK.
/// Do not match arbitrary event names, network clients, or contact operations.
enum InternalTelemetryProfile {
    static let u2 = "Lio/appmetrica/analytics/impl/U2;"
    static let kd = "Lio/appmetrica/analytics/impl/kd;"
    static let mb = "Lio/appmetrica/analytics/impl/mb;"
    static let js = "Lio/appmetrica/analytics/internal/js/AppMetricaJsInterface;"
    static let contacts = "Lxsna/ojn;"
    static let giEvent = "Lio/appmetrica/analytics/impl/Gi;->a(Lio/appmetrica/analytics/impl/b6;Lio/appmetrica/analytics/impl/Ph;ILjava/util/Map;)V"
    static let giPacket = "Lio/appmetrica/analytics/impl/Gi;->a(Lio/appmetrica/analytics/impl/Fh;)V"
    static let rules: [PrivacyProfile.Rule] = {
        var result: [PrivacyProfile.Rule] = []
        func add(_ owner: String, _ signature: String, _ marker: String, patch: Patch = .reporterTelemetry, isStatic: Bool = false, extra: [String] = []) {
            result.append(.init(patch: patch, owner: owner, signature: signature, action: .guardedNoReport(isStatic, [marker] + extra)))
        }
        // classes11.dex: U2 is a concrete reporter, not the public facade.
        add(u2, "reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;)V", u2 + "->reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;Z)V")
        for signature in [
            "reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;Z)V",
            "reportECommerce(Lio/appmetrica/analytics/ecommerce/ECommerceEvent;)V",
            "reportRevenue(Lio/appmetrica/analytics/Revenue;)V",
            "reportUnhandledException(Ljava/lang/Throwable;)V",
            "reportUserProfile(Lio/appmetrica/analytics/profile/UserProfile;)V"
        ] { add(u2, signature, giPacket) }
        for signature in [
            "reportError(Lio/appmetrica/analytics/plugins/PluginErrorDetails;Ljava/lang/String;)V",
            "reportError(Ljava/lang/String;Ljava/lang/String;Lio/appmetrica/analytics/plugins/PluginErrorDetails;)V",
            "reportError(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V",
            "reportError(Ljava/lang/String;Ljava/lang/Throwable;)V",
            "reportEvent(Lio/appmetrica/analytics/ModuleEvent;)V",
            "reportEvent(Ljava/lang/String;)V",
            "reportEvent(Ljava/lang/String;Ljava/lang/String;)V",
            "reportEvent(Ljava/lang/String;Ljava/util/Map;)V",
            "reportUnhandledException(Lio/appmetrica/analytics/plugins/PluginErrorDetails;)V",
            "sendEventsBuffer()V"
        ] { add(u2, signature, giEvent) }
        add(u2, "reportAnr(Ljava/util/Map;)V", u2 + "->a(Lio/appmetrica/analytics/impl/V;)V")
        add(u2, "reportError(Ljava/lang/String;Ljava/lang/String;)V", u2 + "->reportError(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V")
        // Internal module reporter and its queued-event dispatch.
        add(kd, "reportError(Ljava/lang/String;Ljava/lang/String;)V", "Lio/appmetrica/analytics/impl/ak;->reportError(Ljava/lang/String;Ljava/lang/String;)V")
        add(kd, "reportError(Ljava/lang/String;Ljava/lang/Throwable;)V", "Lio/appmetrica/analytics/impl/ak;->a(Lio/appmetrica/analytics/impl/cb;)V")
        for signature in [
            "reportEvent(ILjava/lang/String;Ljava/lang/String;)V",
            "reportEvent(Ljava/lang/String;)V",
            "reportEvent(Ljava/lang/String;Ljava/lang/String;)V",
            "reportEvent(Ljava/lang/String;Ljava/util/Map;)V"
        ] {
            add(kd, signature, "Lio/appmetrica/analytics/impl/ak;->a(Lio/appmetrica/analytics/impl/cb;)V",
                extra: ["Lio/appmetrica/analytics/ModuleEvent$Builder;->build()Lio/appmetrica/analytics/ModuleEvent;"])
        }
        add(mb, "reportAdRevenue(Lio/appmetrica/analytics/modulesapi/internal/client/adrevenue/ModuleAdRevenue;)V",
            "Lio/appmetrica/analytics/ModulesFacade;->reportAdRevenue(Lio/appmetrica/analytics/AdRevenue;Ljava/lang/Boolean;)V")
        add(mb, "reportEvent(Lio/appmetrica/analytics/modulesapi/internal/common/InternalModuleEvent;)V",
            "Lio/appmetrica/analytics/ModulesFacade;->reportEvent(Lio/appmetrica/analytics/ModuleEvent;)V")
        add(js, "reportEvent(Ljava/lang/String;Ljava/lang/String;)V", "Lio/appmetrica/analytics/impl/u1;->d(Ljava/lang/String;Ljava/lang/String;)V")
        // classes.dex: only the contact-sync interface's dedicated statistical event producers.
        add(contacts, "a()V", "Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalClick;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalClick$EventType;)V", patch: .contactStats, isStatic: true,
            extra: ["Lxsna/fff;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeClick;)V", "Lxsna/fs7;->n()Lxsna/oqy0;"])
        add(contacts, "b()V", "Lcom/vk/stat/scheme/SchemeStat$TypeMessagingSyncContactsClickItem;-><init>(Lcom/vk/stat/scheme/SchemeStat$TypeMessagingSyncContactsClickItem$EventType;)V", patch: .contactStats, isStatic: true,
            extra: ["Lxsna/fff;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeClick;)V", "Lxsna/fs7;->n()Lxsna/oqy0;"])
        add(contacts, "c(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalAction;)V",
            "Lcom/vk/stat/scheme/SchemeStat$TypeAction$a;->b(Lcom/vk/stat/scheme/SchemeStat$EventItem;Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeAction$b;I)Lcom/vk/stat/scheme/SchemeStat$TypeAction;",
            patch: .contactStats, isStatic: true, extra: ["Lxsna/orp0;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeAction;)V", "Lxsna/fs7;->n()Lxsna/oqy0;"])
        return result
    }()
}
