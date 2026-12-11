import Foundation

/// Fingerprints from successful apksigner verification only. A matching
/// current signer is not a guarantee of update compatibility or server login.
public struct APKSigningAudit: Codable, Sendable {
    public let verified: Bool
    public let currentSigners: [String]
    public let error: String?

    static func parseVerified(_ output: String) throws -> APKSigningAudit {
        let marker = " certificate SHA-256 digest: "
        let invalid = PatchError("Не удалось однозначно определить сертификаты проверенного APK.")
        var signers: [Int: String] = [:]
        var expected: Int?
        var formatV3 = false
        var verifiedV3 = false
        var targetedV3 = false
        for raw in output.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("Number of signers: ") {
                guard expected == nil, let n = Int(line.dropFirst("Number of signers: ".count)),
                      (1...32).contains(n) else { throw invalid }
                expected = n
            }
            if line == "Verified using v3 scheme (APK Signature Scheme v3): true" { verifiedV3 = true }
            if line.hasPrefix("Verified using v3."), line.hasSuffix(": true") { targetedV3 = true }
            guard let range = line.range(of: marker) else { continue }
            let prefix = line[..<range.lowerBound]
            let n: Int
            if prefix == "V3.0 Signer:" && signers.isEmpty {
                formatV3 = true
                n = 1
            } else if prefix.hasPrefix("Signer #"), !formatV3,
                      let index = Int(prefix.dropFirst("Signer #".count)), (1...32).contains(index) {
                n = index
            } else if prefix.hasPrefix("V3.") || prefix.hasPrefix("Signer ") {
                throw invalid
            } else { continue }
            guard signers[n] == nil else { throw invalid }
            let digest = String(line[range.upperBound...]).lowercased()
            guard digest.utf8.count == 64, digest.utf8.allSatisfy({
                (48...57).contains($0) || (97...102).contains($0)
            }) else { throw invalid }
            signers[n] = digest
        }
        guard let expected, signers.count == expected,
              Set(signers.keys) == Set(1...expected),
              Set(signers.values).count == expected,
              !formatV3 || (expected == 1 && verifiedV3 && !targetedV3) else { throw invalid }
        return .init(verified: true, currentSigners: signers.values.sorted(), error: nil)
    }

    static func read(_ apk: URL, tools: Tools, log: URL, runtime: PatchRuntime = .desktop) -> APKSigningAudit {
        do {
            let output = try runtime.runner.execute(tools.apksigner, ["verify", "--verbose", "--print-certs", apk.path], log: log, temporaryDirectory: nil, captureOutput: true, onOutput: { _ in })
            return try parseVerified(output)
        } catch {
            return .init(verified: false, currentSigners: [], error: error.localizedDescription)
        }
    }

    public func sameCurrentSigners(as other: APKSigningAudit) -> Bool? {
        guard verified, other.verified, !currentSigners.isEmpty, !other.currentSigners.isEmpty else { return nil }
        return Set(currentSigners) == Set(other.currentSigners)
    }

    var lines: [String] {
        if let error { return ["Сертификаты не подтверждены: " + error] }
        return ["Подпись проверена apksigner. Сертификатов: \(currentSigners.count)"] +
            currentSigners.map { "SHA-256 сертификата: " + $0 }
    }
}

public struct APKInstallManifestComparison: Codable, Sendable {
    public let duplicatePermissions: [String]
    public let duplicateProviderAuthorities: [String]
    public let sharedUserID: String?
    public let sourceRequiredLibraries: [String]
    public let candidateRequiredLibraries: [String]

    fileprivate struct Inventory {
        var permissions = Set<String>()
        var providerAuthorities = Set<String>()
        var sharedUserID: String?
        var requiredLibraries = Set<String>()

        static func read(_ manifest: Data) throws -> (APKIdentity, Self) {
            var result = Self()
            let identity = try APKInspector.parse(manifest) { node in
                let name = node.androidStrings["name"]
                if node.depth == 0 { result.sharedUserID = node.androidStrings["sharedUserId"] }
                if node.depth == 1, node.name == "permission", let name { result.permissions.insert(name) }
                guard node.depth == 2, node.parentName == "application" else { return }
                if node.name == "provider", let authorities = node.androidStrings["authorities"] {
                    result.providerAuthorities.formUnion(authorities.split(separator: ";").map(String.init))
                }
                if ["uses-library", "uses-native-library", "uses-static-library", "uses-sdk-library"].contains(node.name),
                   node.required != false, let name {
                    result.requiredLibraries.insert(name)
                }
            }
            return (identity, result)
        }
    }

    fileprivate init(source: Inventory, candidate: Inventory) {
        duplicatePermissions = source.permissions.intersection(candidate.permissions).sorted()
        duplicateProviderAuthorities = source.providerAuthorities.intersection(candidate.providerAuthorities).sorted()
        sharedUserID = source.sharedUserID == candidate.sharedUserID ? source.sharedUserID : nil
        sourceRequiredLibraries = source.requiredLibraries.sorted()
        candidateRequiredLibraries = candidate.requiredLibraries.sorted()
    }
}

public struct APKSignatureComparison: Codable, Sendable {
    public let source: APKIdentity
    public let candidate: APKIdentity
    public let sourceSigning: APKSigningAudit
    public let candidateSigning: APKSigningAudit
    public let samePackage: Bool
    public let sameCurrentSigners: Bool?
    public let installManifest: APKInstallManifestComparison?
    public let limitation: String

    public static func compare(_ source: URL, _ candidate: URL, tools: Tools) throws -> APKSignatureComparison {
        guard source.pathExtension.lowercased() == "apk", candidate.pathExtension.lowercased() == "apk" else {
            throw PatchError("Для сравнения подписи требуются два самостоятельных APK.")
        }
        _ = try APKArchive.read(source, requireCaseInsensitivePaths: false)
        _ = try APKArchive.read(candidate, requireCaseInsensitivePaths: false)
        let (a, am) = try APKInstallManifestComparison.Inventory.read(APKInspector.readManifest(source))
        let (b, bm) = try APKInstallManifestComparison.Inventory.read(APKInspector.readManifest(candidate))
        guard !a.isSplit, !b.isSplit else { throw PatchError("Split APK не поддерживается сравнением.") }
        let workspace = try Workspace()
        defer { _ = workspace.cleanup() }
        let sa = APKSigningAudit.read(source, tools: tools, log: workspace.root.appendingPathComponent("source-signing.log"))
        let sb = APKSigningAudit.read(candidate, tools: tools, log: workspace.root.appendingPathComponent("candidate-signing.log"))
        return .init(source: a, candidate: b, sourceSigning: sa, candidateSigning: sb,
            samePackage: a.package == b.package, sameCurrentSigners: sa.sameCurrentSigners(as: sb),
            installManifest: APKInstallManifestComparison(source: am, candidate: bm),
            limitation: "В отчёте учитываются текущие сертификаты и объявления в манифестах. Установка и вход проверяются на Android.")
    }
}
