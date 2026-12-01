import Foundation

/// A rolling release uses the CI build number, not its fixed tag or marketing version.
public struct StudioRelease: Equatable, Sendable {
    public let build: Int
    public let assetID: Int64
    public let size: Int64
    public let sha256: String
    public static let assetName = "VK-Patch-dev-arm64.dmg"

    private struct Payload: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let body: String?
        let assets: [Asset]
    }
    private struct Asset: Decodable {
        let id: Int64
        let name: String
        let size: Int64
        let state: String
        let digest: String?
    }
    public enum Invalid: Error { case metadata, asset }
    public static func parse(_ data: Data) throws -> StudioRelease {
        let release = try JSONDecoder().decode(Payload.self, from: data)
        guard release.tag_name == "dev", release.prerelease, !release.draft else { throw Invalid.metadata }
        let lines = (release.body ?? "").split(whereSeparator: \.isNewline)
        let builds = lines.filter { $0.hasPrefix("Build: ") }
        let digests = lines.filter { $0.hasPrefix("DMG SHA256: ") }
        guard builds.count == 1, let build = Int(builds[0].dropFirst(7)), build > 0,
              digests.count == 1 else { throw Invalid.metadata }
        let digest = String(digests[0].dropFirst(12))
        guard digest.utf8.count == 64, digest.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { throw Invalid.metadata }
        let assets = release.assets.filter { $0.name == assetName && $0.state == "uploaded" }
        guard assets.count == 1, let asset = assets.first, asset.id > 0,
              asset.size > 0, asset.size <= 2_147_483_648, asset.digest == "sha256:" + digest else { throw Invalid.asset }
        return StudioRelease(build: build, assetID: asset.id, size: asset.size, sha256: digest)
    }

    public func isNewer(than installed: Int) -> Bool { installed > 0 && build > installed }
}
