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
            throw PatchError("Android не подтвердил установку. Проверьте подпись, версию, ABI и свободное место. Данные не очищались.")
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
    public let limitations: [String]

    public static func compare(original: GISAndroidReport, candidate: GISAndroidReport) throws -> Self {
        guard original.label == "original", candidate.label == "candidate",
              original.package == candidate.package, ApplicationProfile(rawValue: original.package) != nil else {
            throw PatchError("Для сравнения нужны два отчёта одного приложения.")
        }
        let keys = Set(original.errors.keys).union(candidate.errors.keys)
        var limitations = ["Метки оригинала и модификации задаёт пользователь; подпись установленного APK не проверяется.",
                           "Сравниваются только наблюдаемые события, не функциональность, скорость или энергопотребление."]
        let same = original.versionCode == candidate.versionCode && original.versionName == candidate.versionName &&
            original.androidSDK == candidate.androidSDK && original.abis == candidate.abis &&
            original.seconds == candidate.seconds && original.alreadyRunning == candidate.alreadyRunning &&
            !original.logTailSaturated && !candidate.logTailSaturated &&
            original.conclusion != "incomplete" && candidate.conclusion != "incomplete"
        if !same { limitations.append("Условия запуска или версии различаются либо наблюдение неполное.") }
        return .init(original: original, candidate: candidate, comparableConditions: same,
                     errorDeltas: Dictionary(uniqueKeysWithValues: keys.sorted().map { ($0,(candidate.errors[$0] ?? 0)-(original.errors[$0] ?? 0)) }),
                     anrDelta: candidate.anrEvents-original.anrEvents,
                     crashDelta: candidate.crashEvents-original.crashEvents, limitations: limitations)
    }
}
