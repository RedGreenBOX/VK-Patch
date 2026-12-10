import Foundation

public struct AndroidInstallReceipt: Codable, Sendable {
    public let package: String
    public let versionCode: String
    public let sourceSHA256: String
}

public enum AndroidAPKInstall {
    private static let invalid = PatchError("Установка: нужен самостоятельный APK выбранного приложения с подтверждённой версией.")

    static func validate(_ details: APKInspector.ManifestDetails, profile: ApplicationProfile) throws {
        guard details.identity.profile == profile, !details.identity.isSplit,
              details.splitName == nil, !details.isFeatureSplit, !details.dependsOnSplit,
              details.versionCodeMajor == 0,
              let version = details.identity.versionCode, !version.isEmpty else { throw invalid }
    }

    // Only report known package-manager failure codes; don't expose arbitrary
    // device output or infer a signature conflict from a generic refusal.
    static func failure(_ output: String) -> String? {
        let codes: [(String, String)] = [
            ("INSTALL_FAILED_UPDATE_INCOMPATIBLE", "Несовместимая подпись или история сертификатов уже установленного пакета."),
            ("INSTALL_FAILED_SHARED_USER_INCOMPATIBLE", "Несовместимая подпись общего UID."),
            ("INSTALL_FAILED_CONFLICTING_PROVIDER", "Конфликт authority зарегистрированного ContentProvider."),
            ("INSTALL_FAILED_DUPLICATE_PERMISSION", "Другое приложение уже объявило несовместимое разрешение."),
            ("INSTALL_FAILED_ALREADY_EXISTS", "Пакет уже установлен."),
            ("INSTALL_FAILED_VERSION_DOWNGRADE", "Версия ниже установленной."),
            ("INSTALL_FAILED_MISSING_SPLIT", "Отсутствует обязательный split APK."),
            ("INSTALL_FAILED_NO_MATCHING_ABIS", "Нет библиотек для архитектуры устройства."),
            ("INSTALL_FAILED_INSUFFICIENT_STORAGE", "Недостаточно места."),
            ("INSTALL_FAILED_INVALID_APK", "Android отклонил структуру APK."),
            ("INSTALL_PARSE_FAILED_NO_CERTIFICATES", "Android не подтвердил сертификаты APK.")
        ]
        for (code, message) in codes where output.contains(code) {
            return code + ": " + message + " Данные не очищались."
        }
        return nil
    }

    static func arguments(serial: String, path: String) -> [String] {
        // Android enforces signature compatibility and version policy.
        // Never uninstall, clear data, grant permissions or request downgrade.
        ["-s",serial,"install","-r","--user","0",path]
    }

    public static func install(adb: String, serial: String, apk: URL, profile: ApplicationProfile,
                               runner: GISAndroidCheck.Runner = GISAndroidCheck.command) throws -> AndroidInstallReceipt {
        guard apk.isFileURL, apk.pathExtension.lowercased() == "apk",
              try GISAndroidCheck.devices(adb: adb, runner: runner).contains(where: { $0.id == serial }) else {
            throw PatchError("Выберите APK и авторизованное устройство.")
        }
        let info = try apk.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let size = info.fileSize, size > 0, size <= 2 * 1024 * 1024 * 1024 else { throw invalid }
        // Snapshot the user-selected file so inspection and install refer to
        // the same private copy. No device action before validation.
        let workspace = try Workspace()
        defer { workspace.cleanup() }
        let copy = workspace.root.appendingPathComponent("install.apk")
        try FileManager.default.copyItem(at: apk, to: copy)
        let archive = try APKArchive.read(copy, requireCaseInsensitivePaths: false)
        guard archive.archiveSize == UInt64(size) else { throw invalid }
        let details = try APKInspector.details(APKInspector.readManifest(copy))
        try validate(details, profile: profile)
        let sha = try GISNativePlan.digestFile(copy)
        let response = try runner(adb, arguments(serial: serial, path: copy.path))
        guard response.split(whereSeparator: \.isNewline).contains(where: { $0.trimmingCharacters(in: .whitespaces) == "Success" }),
              !response.contains("Failure") else {
            throw PatchError(failure(response) ?? "Android не подтвердил установку. Проверьте подпись, версию, ABI и свободное место. Данные не очищались.")
        }
        return .init(package: details.identity.package, versionCode: details.identity.versionCode!, sourceSHA256: sha)
    }
}

public struct AndroidRunComparison: Codable, Sendable {
    public let original: GISAndroidReport
    public let candidate: GISAndroidReport
    public let comparableConditions: Bool
    public let errorDeltas: [String: Int]
    public let anrDelta: Int
    public let crashDelta: Int
    public let launchDeltaMilliseconds: Int?
    public let averagePSSDeltaKiB: Double?
    public let averageCPUDeltaPercentagePoints: Double?
    public let networkReceivedDeltaBytes: Int64?
    public let networkSentDeltaBytes: Int64?
    public let backgroundReceivedDeltaBytes: Int64?
    public let backgroundSentDeltaBytes: Int64?
    public let limitations: [String]

    public static func compare(original: GISAndroidReport, candidate: GISAndroidReport) throws -> Self {
        guard original.label == "original", candidate.label == "candidate",
              original.package == candidate.package, ApplicationProfile(rawValue: original.package) != nil else {
            throw PatchError("Для сравнения нужны два отчёта одного приложения.")
        }
        let keys = Set(original.errors.keys).union(candidate.errors.keys)
        var limitations = ["Метки оригинала и модификации задаёт пользователь; подпись установленного APK не проверяется.",
                           "PSS и CPU — выборочные показания Android основного процесса; CPU может превышать 100% на нескольких ядрах. Не измеряется энергопотребление."]
        let same = original.versionCode == candidate.versionCode && original.versionName == candidate.versionName &&
            original.androidSDK == candidate.androidSDK && original.abis == candidate.abis &&
            original.seconds == candidate.seconds && original.alreadyRunning == candidate.alreadyRunning &&
            (original.lifecycle != nil) == (candidate.lifecycle != nil) &&
            (original.performance != nil) == (candidate.performance != nil) &&
            (original.network != nil) == (candidate.network != nil) &&
            !original.logTailSaturated && !candidate.logTailSaturated &&
            original.conclusion != "incomplete" && candidate.conclusion != "incomplete"
        if !same { limitations.append("Условия запуска или версии различаются либо наблюдение неполное.") }
        // Avoid implying comparable performance for failed or incomplete runs.
        let performanceComparable = same && original.conclusion == "no_failure_observed" && candidate.conclusion == "no_failure_observed"
        func delta<T: SignedNumeric>(_ a: T?, _ b: T?) -> T? {
            guard performanceComparable, let a, let b else { return nil }
            return b-a
        }
        let oldP = original.performance, newP = candidate.performance
        let pssComparable = (oldP?.pssKiB.count ?? 0) >= 2 && oldP?.pssKiB.count == newP?.pssKiB.count
        let cpuComparable = (oldP?.cpuPercent.count ?? 0) >= 2 && oldP?.cpuPercent.count == newP?.cpuPercent.count
        limitations.append("Разницы производительности отображаются только для завершённых сопоставимых запусков; память и CPU требуют не менее двух одинаковых по числу замеров. Это не контролируемый бенчмарк.")
        let oldN = original.network, newN = candidate.network
        func close(_ a: Double?, _ b: Double?) -> Bool {
            guard let a, let b, a > 0, b > 0 else { return false }
            return abs(a-b) <= max(1,min(a,b)*0.1)
        }
        let comparableNetwork = close(oldN?.observationSeconds,newN?.observationSeconds)
        let comparableBackground = close(oldN?.backgroundSeconds,newN?.backgroundSeconds)
        limitations.append("Сетевые разницы только при близкой длительности интервала; сетевые условия и содержимое пользовательского сеанса не контролируются.")
        return .init(original: original, candidate: candidate, comparableConditions: same,
                     errorDeltas: Dictionary(uniqueKeysWithValues: keys.sorted().map { ($0,(candidate.errors[$0] ?? 0)-(original.errors[$0] ?? 0)) }),
                     anrDelta: candidate.anrEvents-original.anrEvents,
                     crashDelta: candidate.crashEvents-original.crashEvents,
                     launchDeltaMilliseconds: delta(oldP?.launchTotalMilliseconds,newP?.launchTotalMilliseconds),
                     averagePSSDeltaKiB: pssComparable ? delta(oldP?.averagePSSKiB,newP?.averagePSSKiB) : nil,
                     averageCPUDeltaPercentagePoints: cpuComparable ? delta(oldP?.averageCPUPercent,newP?.averageCPUPercent) : nil,
                     networkReceivedDeltaBytes: comparableNetwork ? delta(oldN?.launchAndObservation?.receivedBytes,newN?.launchAndObservation?.receivedBytes) : nil,
                     networkSentDeltaBytes: comparableNetwork ? delta(oldN?.launchAndObservation?.sentBytes,newN?.launchAndObservation?.sentBytes) : nil,
                     backgroundReceivedDeltaBytes: comparableBackground ? delta(oldN?.background?.receivedBytes,newN?.background?.receivedBytes) : nil,
                     backgroundSentDeltaBytes: comparableBackground ? delta(oldN?.background?.sentBytes,newN?.background?.sentBytes) : nil,
                     limitations: limitations)
    }
}
