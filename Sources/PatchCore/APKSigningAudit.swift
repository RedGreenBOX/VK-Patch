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
        for raw in output.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("Number of signers: ") {
                guard expected == nil, let n = Int(line.dropFirst("Number of signers: ".count)),
                      (1...32).contains(n) else { throw invalid }
                expected = n
            }
            guard line.hasPrefix("Signer #"), let range = line.range(of: marker) else { continue }
            let start = line.index(line.startIndex, offsetBy: "Signer #".count)
            guard range.lowerBound >= start, let n = Int(line[start..<range.lowerBound]),
                  (1...32).contains(n), signers[n] == nil else { throw invalid }
            let digest = String(line[range.upperBound...]).lowercased()
            guard digest.utf8.count == 64, digest.utf8.allSatisfy({
                (48...57).contains($0) || (97...102).contains($0)
            }) else { throw invalid }
            signers[n] = digest
        }
        guard let expected, signers.count == expected,
              Set(signers.keys) == Set(1...expected),
              Set(signers.values).count == expected else { throw invalid }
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

public struct APKSignatureComparison: Codable, Sendable {
    public let source: APKIdentity
    public let candidate: APKIdentity
    public let sourceSigning: APKSigningAudit
    public let candidateSigning: APKSigningAudit
    public let samePackage: Bool
    public let sameCurrentSigners: Bool?
    public let limitation: String

    public static func compare(_ source: URL, _ candidate: URL, tools: Tools) throws -> APKSignatureComparison {
        guard source.pathExtension.lowercased() == "apk", candidate.pathExtension.lowercased() == "apk" else {
            throw PatchError("Для сравнения подписи требуются два самостоятельных APK.")
        }
        _ = try APKArchive.read(source, requireCaseInsensitivePaths: false)
        _ = try APKArchive.read(candidate, requireCaseInsensitivePaths: false)
        let a = try APKInspector.identify(source), b = try APKInspector.identify(candidate)
        guard !a.isSplit, !b.isSplit else { throw PatchError("Split APK не поддерживается сравнением.") }
        let workspace = try Workspace()
        defer { _ = workspace.cleanup() }
        let sa = APKSigningAudit.read(source, tools: tools, log: workspace.root.appendingPathComponent("source-signing.log"))
        let sb = APKSigningAudit.read(candidate, tools: tools, log: workspace.root.appendingPathComponent("candidate-signing.log"))
        return .init(source: a, candidate: b, sourceSigning: sa, candidateSigning: sb,
            samePackage: a.package == b.package, sameCurrentSigners: sa.sameCurrentSigners(as: sb),
            limitation: "Сравниваются только текущие сертификаты. Не проверяются история ротации ключей, политика обновления устройства и серверная авторизация.")
    }
}
