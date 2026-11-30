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

    static let uploadAction = "ru.ok.android.onelog.action.UPLOAD"
    static let uploadService = "Lru/ok/android/onelog/UploadService;"
    static let enqueueCall = "invoke-virtual {v0, v2, v3}, Landroid/app/job/JobScheduler;->enqueue(Landroid/app/job/JobInfo;Landroid/app/job/JobWorkItem;)I"
    static let schedulingRules: [PrivacyProfile.Rule] = [
        .init(patch: .maxOneLogScheduling, owner: "Lc2n;", signature: "d()V", action: .maxOneLogEnqueue)
    ]

    static let profilerOwner = "Lru/ok/tracer/upload/SampleUploadWorker;"
    static let profilerPrepare = "invoke-virtual {v7, v0, v2}, " + profilerOwner + "->f(Ljava/lang/Long;Ljava/lang/String;)Ljava/lang/String;"
    static let profilerSend = "invoke-virtual {v7, v1, v0}, " + profilerOwner + "->g(Ljava/io/File;Ljava/lang/String;)V"
    static let profilerRules: [PrivacyProfile.Rule] = [
        .init(patch: .maxProfilerUpload, owner: profilerOwner, signature: "e()Ltka;", action: .maxProfilerUpload)
    ]
    // Exact ordered invoke targets from 6936 classes3.dex Worker.e().
    // Retain original exception paths and existing null-result exit.
    static let profilerInvokes = [
        "Lox5;->d(Ljava/lang/String;)Ljava/lang/String;",
        "Ljava/io/File;-><init>(Ljava/lang/String;)V",
        "Ljava/io/File;->exists()Z",
        "Ljava/io/File;->getPath()Ljava/lang/String;",
        "Lska;-><init>()V",
        "Ljava/io/File;->delete()Z",
        "Lska;-><init>()V",
        "Lox5;->c(Ljava/lang/String;J)J",
        "Ljava/lang/Long;->valueOf(J)Ljava/lang/Long;",
        "Lox5;->d(Ljava/lang/String;)Ljava/lang/String;",
        "Lox5;->c(Ljava/lang/String;J)J",
        "Landroid/content/Context;->getPackageManager()Landroid/content/pm/PackageManager;",
        "Landroid/content/Context;->getPackageName()Ljava/lang/String;",
        "Lsxj;->w(Landroid/content/pm/PackageManager;Ljava/lang/String;)Landroid/content/pm/PackageInfo;",
        "Ly0n;->N(Landroid/content/pm/PackageInfo;)J",
        "Ljava/io/File;->delete()Z",
        "Lska;-><init>()V",
        profilerOwner + "->f(Ljava/lang/Long;Ljava/lang/String;)Ljava/lang/String;",
        profilerOwner + "->g(Ljava/io/File;Ljava/lang/String;)V",
        "Ljava/io/File;->exists()Z",
        "Ljava/io/File;->delete()Z",
        "Lska;-><init>()V"
    ]

    static func profilerBody(registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [".locals 7", ".registers 8"].contains(reg) else { return nil }
        // p0 is register v7 in this exact instance method. Normalize only
        // register tokens; string literals and labels retain their spelling.
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let exec = lines.indices.filter { i in
            !lines[i].isEmpty && !lines[i].hasPrefix("#") &&
                !lines[i].hasPrefix(".") && !lines[i].hasPrefix(":")
        }
        let normalized = exec.map { lines[$0].replacingOccurrences(of: #"(?<![A-Za-z0-9_])p0(?![A-Za-z0-9_])"#, with: "v7", options: .regularExpression) }
        let calls = normalized.filter { $0.hasPrefix("invoke-") }.compactMap { line -> String? in
            guard let separator = line.range(of: "}, ") else { return nil }
            return String(line[separator.upperBound...])
        }
        guard calls == profilerInvokes,
              normalized.filter({ $0.hasPrefix("invoke-") }).count == calls.count,
              ["tracer_sample_file_path", "tracer_sample_file_size", "tracer_sample_file_name", "tracer_version_code"].allSatisfy({ key in
                  normalized.filter { $0.hasPrefix("const-string ") && $0.hasSuffix(", \"" + key + "\"") }.count == 1
              }),
              let start = normalized.firstIndex(of: profilerPrepare),
              start + 3 < normalized.count,
              normalized[start+1] == "move-result-object v0",
              normalized[start+2].hasPrefix("if-eqz v0, :"),
              normalized[start+3] == profilerSend else { return nil }
        let label = String(normalized[start+2].dropFirst("if-eqz v0, ".count))
        let targets = lines.indices.filter { lines[$0] == label }
        guard targets.count == 1, let target = targets.first, target > exec[start+3],
              let targetIndex = exec.firstIndex(where: { $0 > target }),
              Array(normalized[targetIndex...]) == [
                  "new-instance v7, Lska;",
                  "invoke-direct {v7}, Lska;-><init>()V",
                  "return-object v7"
              ],
              lines.contains(where: { $0.hasPrefix(".catch ") || $0.hasPrefix(".catchall ") }) else { return nil }
        // Do not synthesize a server response. Skip the preparation request
        // and take the original null-result path; no new file deletion.
        // Leave the send method and its call intact for structural stability.
        // No labels (potential external entries) may intervene between the
        // original move-result and the conditional.
        guard !lines[(exec[start+1]+1)..<exec[start+2]].contains(where: { $0.hasPrefix(":") }),
              !lines[(exec[start]+1)..<exec[start+1]].contains(where: {
                  $0.hasPrefix(":") && !$0.hasPrefix(":try_end_")
              }) else { return nil }
        var result = code
        result[exec[start]] = "    const/4 v0, 0x0"
        result[exec[start+1]] = "    nop"
        return result
    }

    static let configOwner = "Lcom/my/tracker/MyTrackerConfig;"
    static let settingsOwner = "Lssk;"
    static let autoFields: [(String, String)] = [
        ("setTrackingLaunchEnabled", "e"),
        ("setTrackingEnvironmentEnabled", "g"),
        ("setAutotrackingPurchaseEnabled", "h"),
        ("setTrackingPreinstallEnabled", "i"),
        ("setTrackingPreinstallThirdPartyEnabled", "j")
    ]
    static let defaultsWindow = [
        "const/4 v1, 0x1",
        "iput-boolean v1, p0, Lssk;->e:Z",
        "const/4 v2, 0x0",
        "iput v2, p0, Lssk;->f:I",
        "iput-boolean v1, p0, Lssk;->g:Z",
        "iput-boolean v1, p0, Lssk;->h:Z",
        "iput-boolean v1, p0, Lssk;->i:Z",
        "iput-boolean v1, p0, Lssk;->j:Z",
        "iput-boolean v2, p0, Lssk;->k:Z",
        "const/16 v1, 0x1e"
    ]
    static let dailyCall = "invoke-static {v1, v5, v7, v4, v6}, Ldra;->i(Ldra;Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;I)V"
    static let dailyWindow = [
        "const-string v5, \"PERMISSION\"",
        "const/16 v6, 0x8",
        "const-string v7, \"permission_status\"",
        dailyCall
    ]
    static let configRules: [PrivacyProfile.Rule] = [
        .init(patch: .maxTrackerConfig, owner: settingsOwner, signature: "<init>()V", action: .maxTrackerDefaults)
    ] + autoFields.map { name, field in
        .init(patch: .maxTrackerConfig, owner: configOwner, signature: name + "(Z)" + configOwner, action: .maxTrackerSetter(field))
    }
    // The audited constructor already sets f:I to zero (SDK's default NONE).
    // Only the SDK's public setter is restricted; never spoof a location value.
    static let locationRules: [PrivacyProfile.Rule] = [
        .init(patch: .maxTrackerLocation, owner: configOwner,
              signature: "setLocationTrackingMode(I)" + configOwner, action: .maxTrackerLocation)
    ]
    static let dailyRules: [PrivacyProfile.Rule] = [
        .init(patch: .maxDailyAnalytics, owner: "Lone/me/android/DailyAnalyticsWorker;",
              signature: "e()Ltka;", action: .maxDailyPermissionEvent)
    ]

    // Only modify the exact data-producing instruction, retaining the rest
    // of the method, labels, debug metadata and original register layout.
    static func privacyBody(rule: PrivacyProfile.Rule, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let indices = code.indices.filter { !VK62209Profile.instructions([code[$0]]).isEmpty }
        let lines = indices.map { code[$0].trimmingCharacters(in: .whitespacesAndNewlines) }
        var result = code
        switch rule.action {
        case .maxTrackerDefaults:
            guard rule.owner == settingsOwner, rule.signature == "<init>()V",
                  [".locals 3", ".registers 4"].contains(reg),
                  lines.first == "invoke-direct {p0}, Ljava/lang/Object;-><init>()V",
                  lines.last == "return-void",
                  !lines.contains(where: { $0.hasPrefix(":") || $0.hasPrefix("if-") || $0.hasPrefix("goto") || $0.hasPrefix(".catch") }),
                  lines.filter({ $0.hasPrefix("return") }).count == 1 else { return nil }
            let starts = lines.indices.filter { i in
                i + defaultsWindow.count <= lines.count &&
                    Array(lines[i..<(i + defaultsWindow.count)]) == defaultsWindow
            }
            guard starts.count == 1, let start = starts.first,
                  autoFields.allSatisfy({ _, field in
                      lines.filter { $0.hasPrefix("iput-boolean ") && $0.hasSuffix(settingsOwner + "->" + field + ":Z") }.count == 1
                  }) else { return nil }
            result[indices[start]] = "    const/4 v1, 0x0"
        case let .maxTrackerSetter(field):
            guard rule.owner == configOwner, [".locals 1", ".registers 3"].contains(reg),
                  autoFields.contains(where: { $0.1 == field && rule.signature == $0.0 + "(Z)" + configOwner }),
                  lines == ["iget-object v0, p0, " + configOwner + "->a:" + settingsOwner,
                            "iput-boolean p1, v0, " + settingsOwner + "->" + field + ":Z", "return-object p0"] else { return nil }
            result.insert("    const/4 p1, 0x0", at: indices[1])
        case .maxTrackerLocation:
            guard rule.owner == configOwner, rule.signature == "setLocationTrackingMode(I)" + configOwner,
                  [".locals 1", ".registers 3"].contains(reg),
                  lines == ["iget-object v0, p0, " + configOwner + "->a:" + settingsOwner,
                            "iput p1, v0, " + settingsOwner + "->f:I", "return-object p0"] else { return nil }
            result.insert("    const/4 p1, 0x0", at: indices[1])
        case .maxOneLogEnqueue:
            // Verify dedicated intent and unused result. Preserve locks,
            // cleanup, flags, and exception handling. Never hook globally.
            guard rule.owner == "Lc2n;", rule.signature == "d()V",
                  [".locals 5", ".registers 6"].contains(reg),
                  lines.filter({ $0.hasSuffix(", \"" + uploadAction + "\"") }).count == 1,
                  lines.contains("const-string v2, \"one-log\""),
                  lines.contains("const-string v1, \"trigger\""),
                  lines.contains("const-class v1, " + uploadService),
                  lines.contains("invoke-virtual {v1, v2}, Landroid/content/Intent;->setAction(Ljava/lang/String;)Landroid/content/Intent;"),
                  ["v5", "p0"].contains(where: { register in
                      lines.contains("invoke-virtual {" + register + ", v0, v1}, Landroid/content/Intent;->setClass(Landroid/content/Context;Ljava/lang/Class;)Landroid/content/Intent;")
                  }),
                  lines.filter({ $0.contains("Landroid/app/job/JobScheduler;->enqueue(") }).count == 1,
                  let callIndex = lines.firstIndex(of: enqueueCall) else { return nil }
            let before = lines[..<callIndex].filter { !$0.hasPrefix(":") && !$0.hasPrefix(".") }
            let after = lines.dropFirst(callIndex + 1).filter { !$0.hasPrefix(":") && !$0.hasPrefix(".") }
            guard ["v5", "p0"].contains(where: { register in
                      before.last == "invoke-direct {v3, " + register + "}, Landroid/app/job/JobWorkItem;-><init>(Landroid/content/Intent;)V"
                  }),
                  after.first == "monitor-exit v1", lines.contains("monitor-enter v1"),
                  lines.contains(where: { $0.hasPrefix(".catchall ") }) else { return nil }
            result[indices[callIndex]] = "    nop"
        case .maxProfilerUpload:
            guard rule.owner == profilerOwner, rule.signature == "e()Ltka;" else { return nil }
            return profilerBody(registers: registers, code: code)
        case .maxDailyPermissionEvent:
            guard rule.owner == "Lone/me/android/DailyAnalyticsWorker;", rule.signature == "e()Ltka;",
                  [".locals 12", ".registers 13"].contains(reg),
                  lines.contains(where: { $0.hasSuffix(", \"permissions\"") }),
                  lines.contains(where: { $0.hasPrefix("return-object ") }),
                  lines.filter({ $0.hasSuffix("Ldra;->i(Ldra;Ljava/lang/String;Ljava/lang/String;Ljava/util/Map;I)V") }).count == 1 else { return nil }
            let starts = lines.indices.filter { i in
                i + dailyWindow.count <= lines.count &&
                    Array(lines[i..<(i + dailyWindow.count)]) == dailyWindow
            }
            guard starts.count == 1, let start = starts.first else { return nil }
            result[indices[start+3]] = "    nop"
        default: return nil
        }
        return result
    }

    static let diagnosticIDs = eventIDs.union(rules.map(\.id))

    /// Explain refusal without relaxing any predicate or exposing method body
    /// strings. Called only after the actual transformation has failed.
    static func rejectionReason(rule: PrivacyProfile.Rule, modifiers: [String], body: [String]) -> String {
        if modifiers.contains(where: { ["native","abstract","synchronized","declared-synchronized"].contains($0) }) {
            return "неподдерживаемые модификаторы метода"
        }
        guard let parsed = PrivacyProfile.parse(body) else {
            return "неподдерживаемая структура регистров или метаданных"
        }
        let reg = parsed.registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let instructions = VK62209Profile.instructions(parsed.code)
        let isStatic = modifiers.contains("static")
        var acceptedRegisters: [String]?
        var expectedStatic = false
        switch rule.action {
        case .maxTrackerDefaults: acceptedRegisters = [".locals 3", ".registers 4"]
        case .maxTrackerSetter, .maxTrackerLocation: acceptedRegisters = [".locals 1", ".registers 3"]
        case .maxDailyPermissionEvent: acceptedRegisters = [".locals 12", ".registers 13"]
        case .maxOneLogEnqueue: acceptedRegisters = [".locals 5", ".registers 6"]
        case .maxProfilerUpload: acceptedRegisters = [".locals 7", ".registers 8"]
        case let .guardedNoReport(flag, _): expectedStatic = flag
        default: return "структурная проверка не пройдена"
        }
        if expectedStatic != isStatic { return "не совпадает тип метода (static/instance)" }
        if let acceptedRegisters, !acceptedRegisters.contains(reg) {
            return "не совпадает ожидаемая схема регистров"
        }
        if instructions == ["return-void"] {
            return "уже пустое тело; исходный шаблон не подтверждён"
        }
        return "тело метода не соответствует точному шаблону или уже изменено"
    }

    static let rules: [PrivacyProfile.Rule] = oneLogRules + schedulingRules + configRules + locationRules + dailyRules + profilerRules + [
        .init(patch: .maxTrackerStartup, owner: tracker,
              signature: "initTracker(Ljava/lang/String;Landroid/app/Application;)V",
              action: .guardedNoReport(true, [
                "Ljava/util/concurrent/atomic/AtomicInteger;->compareAndSet(II)Z",
                "Lp6n;-><init>(Landroid/app/Application;Lssk;Lcln;Lkoc;)V",
                "Landroid/app/Application;->registerActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V"
              ]))
    ]
}
