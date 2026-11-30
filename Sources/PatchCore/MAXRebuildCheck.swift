import Foundation

/// Strict, local regression workflow for the supplied standalone MAX build.
/// Never installs an APK or modifies a device. No account data is collected.
public enum MAXRebuildCheck {
    public static func selection(_ names: String) throws -> Set<Patch> {
        let parts = names.split(separator: ",", omittingEmptySubsequences: false)
        let allowed = Set(ApplicationProfile.maxMessenger.patches)
        let resolved = parts.compactMap { Patch(rawValue: String($0)) }
        let result = Set(resolved)
        guard !result.isEmpty, resolved.count == parts.count,
              result.count == parts.count, result.isSubset(of: allowed) else {
            throw PatchError("MAX: укажите уникальные поддерживаемые категории через запятую.")
        }
        return result
    }

    static func validateSelection(_ selected: Set<Patch>) throws {
        guard !selected.isEmpty, selected.isSubset(of: Set(ApplicationProfile.maxMessenger.patches)) else {
            throw PatchError("MAX: недопустимый набор категорий.")
        }
    }

    static func reference(_ input: URL) throws -> APKIdentity {
        guard input.pathExtension.lowercased() == "apk" else {
            throw PatchError("MAX: нужен самостоятельный APK 6936.")
        }
        let info = try APKInspector.identify(input)
        guard info.profile == .maxMessenger, info.versionCode == "6936",
              !info.isSplit, try GISNativePlan.digestFile(input) == MAXSourceReference.sourceSHA else {
            throw PatchError("MAX: для эталонной проверки необходим точный оригинал 6936.")
        }
        return info
    }

    public static func rebuild(input: URL, output: URL, selected: Set<Patch>, tools: Tools,
                               progress: @escaping @Sendable (Event) -> Void) throws -> Report {
        try validateSelection(selected)
        _ = try reference(input)
        // The common pipeline rejects existing output and applies all chosen
        // categories or none in strict mode. It checks the signed APK before
        // publishing. No compatible-only fallback in a regression run.
        return try Pipeline.run(input: input, output: output, selected: selected, tools: tools,
                                autoSelect: false, compatibleOnly: false, progress: progress)
    }

    public struct Verification: Codable, Sendable {
        public let sourceSHA256: String
        public let candidateSHA256: String
        public let selected: [Patch]
        public let dex: MAXDEXVerificationResult
        public let manifest: MAXManifestVerificationResult
        public let signatures: APKSignatureComparison
        public let limitation: String
    }

    /// Independent, read-only recheck of an existing APK. A successful result
    /// does not prove semantic equivalence or Android runtime behavior.
    public static func verify(input: URL, candidate: URL, selected: Set<Patch>, tools: Tools) throws -> Verification {
        try validateSelection(selected)
        let identity = try reference(input)
        guard candidate.pathExtension.lowercased() == "apk",
              candidate.resolvingSymlinksInPath().standardizedFileURL != input.resolvingSymlinksInPath().standardizedFileURL,
              try APKInspector.identify(candidate) == identity else {
            throw PatchError("MAX: итоговый APK должен быть отдельным файлом той же версии.")
        }
        let originalArchive = try APKArchive.read(input, requireCaseInsensitivePaths: false)
        let candidateArchive = try APKArchive.read(candidate, requireCaseInsensitivePaths: false)
        try originalArchive.verifyRebuilt(candidateArchive, preserveResources: true,
            allowManifestChange: FeatureManifest.canChangeManifest(Array(selected)))
        let before = try MAXDEXVerification.snapshot(apk: input, archive: originalArchive, fullInventory: true)
        let after = try MAXDEXVerification.snapshot(apk: candidate, archive: candidateArchive, fullInventory: true)
        let dex = try MAXDEXVerification.verify(original: before, rebuilt: after, selected: selected)
        let manifest = try MAXManifestVerification.verify(original: APKInspector.readManifest(input),
            rebuilt: APKInspector.readManifest(candidate), selected: selected)
        let signatures = try APKSignatureComparison.compare(input, candidate, tools: tools)
        guard signatures.sourceSigning.verified, signatures.candidateSigning.verified else {
            throw PatchError("MAX: криптографическая проверка обеих подписей не подтверждена.")
        }
        let sha = try GISNativePlan.digestFile(candidate)
        guard sha != MAXSourceReference.sourceSHA else { throw PatchError("MAX: итоговый APK совпадает с оригиналом.") }
        return .init(sourceSHA256: MAXSourceReference.sourceSHA, candidateSHA256: sha,
            selected: selected.sorted { $0.rawValue < $1.rawValue }, dex: dex, manifest: manifest,
            signatures: signatures,
            limitation: "Проверены архив, подписи, все объявления классов, полей и методов, выбранные заглушки, сеттеры, четыре частичных тела с обработчиками исключений и манифест. Семантика, сетевой трафик, авторизация и Android требуют отдельных проверок.")
    }
}
