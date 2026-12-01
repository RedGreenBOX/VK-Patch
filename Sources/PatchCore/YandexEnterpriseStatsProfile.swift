import Foundation

/// Only remove two Chromium histogram recordings. Do not change the
/// managed-device determination or the result returned to its callers.
enum YandexEnterpriseStatsProfile {
    static let owner = "Limh;"
    static let signature = "b()Ljava/lang/Object;"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexEnterpriseStats, owner: owner, signature: signature, action: .yandexEnterpriseStats)
    ]

    // Terminal sequence at code-unit offsets 0x150...0x16b in classes2.dex.
    static let tail = [
        "invoke-static {}, Landroid/os/SystemClock;->elapsedRealtime()J",
        "move-result-wide v6",
        "const-string v11, \"EnterpriseCheck.IsRunningOnManagedProfileDuration\"",
        "sub-long/2addr v6, v0",
        "invoke-static {v6, v7, v11}, Lznw;->J(JLjava/lang/String;)V",
        "const-string v11, \"EnterpriseCheck.SystemCallCount\"",
        "invoke-static {v2, v11}, Lznw;->z(ILjava/lang/String;)V",
        "new-instance v11, Lhmh;",
        "invoke-direct {v11}, Ljava/lang/Object;-><init>()V",
        "iput-boolean v5, v11, Lhmh;->a:Z",
        "iput-boolean v3, v11, Lhmh;->b:Z",
        "invoke-static {}, Lapr;->a()V",
        "return-object v11"
    ]

    static func transform(registers: String, code: [String]) -> [String]? {
        guard [".locals 11", ".registers 12"].contains(registers.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let ix = lines.indices.filter { !lines[$0].isEmpty && !lines[$0].hasPrefix(".") &&
            !lines[$0].hasPrefix(":") && !lines[$0].hasPrefix("#") }
        let ins = ix.map {
            lines[$0].replacingOccurrences(of: #"(?<=[{ ,])p0(?=\s*[,}]|$)"#, with: "v11", options: .regularExpression)
                .replacingOccurrences(of: "const-string/jumbo ", with: "const-string ")
        }
        guard ins.count >= tail.count, Array(ins.suffix(tail.count)) == tail,
              ins.filter({ $0.contains("Landroid/app/admin/DevicePolicyManager;->isProfileOwnerApp(Ljava/lang/String;)Z") }).count == 2,
              ins.filter({ $0.contains("Landroid/app/admin/DevicePolicyManager;->isDeviceOwnerApp(Ljava/lang/String;)Z") }).count == 2,
              ins.filter({ $0.contains("Landroid/content/pm/PackageManager;->getInstalledPackages(I)Ljava/util/List;") }).count == 1,
              ins.filter({ $0.contains("EnterpriseCheck.IsRunningOnManagedProfileDuration") }).count == 1,
              ins.filter({ $0.contains("EnterpriseCheck.SystemCallCount") }).count == 1,
              ins.filter({ $0.hasSuffix("Lznw;->J(JLjava/lang/String;)V") }).count == 1,
              ins.filter({ $0.hasSuffix("Lznw;->z(ILjava/lang/String;)V") }).count == 1 else { return nil }
        let start = ix.count - tail.count
        // Do not change an instruction reached directly from a different branch.
        guard !lines[ix[start]...ix[start + 12]].contains(where: { $0.hasPrefix(":") || $0.hasPrefix(".catch") }) else { return nil }
        var result = code
        result[ix[start + 4]] = "    nop"
        result[ix[start + 6]] = "    nop"
        return result
    }
}
