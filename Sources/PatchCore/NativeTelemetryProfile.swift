import Foundation

/// Exact method identities and invoke targets from APK 62209.
/// Native binaries, initialization of shared trackers and network transport are not modified.
enum NativeTelemetryProfile {
    static let metrics = "Lorg/webrtc/Metrics;"
    static let breakpad = "Lorg/webrtc/BreakpadBridge;"
    static let measurement = "Lcom/google/android/gms/measurement/AppMeasurement;"
    static let tracker = "Lcom/vk/metrics/eventtracking/VkMainTracker;"

    /// Identify the named SDK operation with the complete forwarding body.
    static func isMeasurementForwarder(rule: PrivacyProfile.Rule, instructions: [String]) -> Bool {
        guard rule.patch == .measurementTelemetry, rule.owner == measurement,
              instructions.count == 3, instructions[0].hasPrefix("iget-object v0, p0, " + measurement + "->"),
              instructions[0].hasSuffix(";"), instructions[2] == "return-void" else { return false }
        let args: String
        let target: String
        switch rule.signature {
        case "beginAdUnitExposure(Ljava/lang/String;)V": (args, target) = ("v0, p1", "b(Ljava/lang/String;)V")
        case "endAdUnitExposure(Ljava/lang/String;)V": (args, target) = ("v0, p1", "c(Ljava/lang/String;)V")
        case "logEventInternal(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;)V":
            (args, target) = ("v0, p1, p2, p3", "a(Ljava/lang/String;Ljava/lang/String;Landroid/os/Bundle;)V")
        default: return false
        }
        let prefix = "invoke-interface {\(args)}, L"
        let suffix = ";->" + target
        let call = instructions[1]
        return call.hasPrefix(prefix) && call.hasSuffix(suffix) &&
            call.dropFirst(prefix.count).dropLast(suffix.count).contains("/")
    }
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
