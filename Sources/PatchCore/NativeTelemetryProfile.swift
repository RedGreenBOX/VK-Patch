import Foundation

/// Exact method identities and invoke targets from APK 62209.
/// Native binaries, initialization of shared trackers and network transport are not modified.
enum NativeTelemetryProfile {
    static let metrics = "Lorg/webrtc/Metrics;"
    static let breakpad = "Lorg/webrtc/BreakpadBridge;"
    static let measurement = "Lcom/google/android/gms/measurement/AppMeasurement;"
    static let tracker = "Lcom/vk/metrics/eventtracking/VkMainTracker;"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .nativeDiagnostics, owner: metrics, signature: "enable()V",
              action: .guardedNoReport(true, [metrics + "->nativeEnable()V"])),
        .init(patch: .nativeDiagnostics, owner: breakpad, signature: "initBreakpad(Ljava/lang/String;)V",
              action: .guardedNoReport(true, [breakpad + "->nativeInitBreakpad(Ljava/lang/String;)V"])),
        .init(patch: .measurementTelemetry, owner: measurement, signature: "beginAdUnitExposure(Ljava/lang/String;)V",
              action: .guardedNoReport(false, ["Lxsna/uzg1;->b(Ljava/lang/String;)V"])),
        .init(patch: .measurementTelemetry, owner: measurement, signature: "endAdUnitExposure(Ljava/lang/String;)V",
              action: .guardedNoReport(false, ["Lxsna/uzg1;->c(Ljava/lang/String;)V"])),
        .init(patch: .measurementTelemetry, owner: measurement, signature: "logEventInternal(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;)V",
              action: .guardedNoReport(false, ["Lxsna/uzg1;->a(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;)V"])),
        .init(patch: .vkEventTracking, owner: tracker, signature: "k(Lcom/vk/metrics/eventtracking/Event;)V",
              action: .guardedNoReport(false, ["Lxsna/bdb1;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V",
                                              tracker + "->m(Lxsna/egz;)V"]))
    ]
}
