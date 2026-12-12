import Foundation

enum VKVideoDownload {
    private static let screen = "com/vk/video/ui/discovery/minimizable/"
    private static let model = "com/vk/dto/common/"
    static let owner = "L" + screen + "VideoMinimizableDiscoveryFragment;"
    static let prototype = "(Landroid/view/View;)Landroid/view/View;"
    static let ruleID = owner + "->bm" + prototype
    static let payloadRuleID = "dex:vkvideo:mp4-download-class"
    // The screen DEX has 65,529 method refs before edits. Keep the helper in
    // classes5.dex, which has room for the DownloadManager and dialog APIs.
    static let payloadDEX = "classes5.dex"
    static let payloadDirectory = "smali_classes5"
    static let payloadPath = "org/redgreenbox/vkpatch/injected/VideoDownload.smali"
    private static let payloadOwner = "L" + payloadPath.dropLast(".smali".count) + ";"
    private static let partitionClass = "Lru/ok/android/webrtc/signaling/api/Signaling$Listener;"
    private static let videoInfo = "L" + screen + "player/controllers/MiniPlayerControllersWrapper$VideoInfo;"

    struct Resources: Sendable {
        let container: UInt32
        let relatedFrame: UInt32
        let blurContent: UInt32

        static func resolve(_ table: Data) -> Self? {
            let names: Set<String> = ["contentContainer", "frameRelatedVideoItemsRecyclerView", "catalogTabsBlurContent"]
            guard let resources = try? GISResourceTable.inspect(table, files: [:], matches: names.contains) else { return nil }
            let ids = Dictionary(grouping: resources.sdkResources.filter { $0.type == "id" }, by: \.name)
            guard ids.count == names.count, ids.values.allSatisfy({ $0.count == 1 }),
                  let container = ids["contentContainer"]?.first?.id,
                  let relatedFrame = ids["frameRelatedVideoItemsRecyclerView"]?.first?.id,
                  let blurContent = ids["catalogTabsBlurContent"]?.first?.id else { return nil }
            return .init(container: container, relatedFrame: relatedFrame, blurContent: blurContent)
        }

        var payload: String {
            VKVideoDownloadPayload.smali
                .replacingOccurrences(of: "const v0, 0x7f0b0f4f", with: "const v0, 0x" + String(relatedFrame, radix: 16))
                .replacingOccurrences(of: "const v1, 0x7f0b05c9", with: "const v1, 0x" + String(blurContent, radix: 16))
        }
    }

    static func resources(in apk: URL) -> Resources? {
        guard let dex = try? APKInspector.readEntry(apk, name: payloadDEX, maxBytes: 32 * 1024 * 1024),
              DEXListReferenceBudget.inspect(dex) != nil else { return nil }
        // Keep room for the injected class and its references in every pool.
        let hasSpace = dex.withUnsafeBytes { bytes in
            [56, 64, 72, 80, 88].allSatisfy { offset in
                let count = bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self)
                return UInt32(littleEndian: count) <= 65_536 - 128
            }
        }
        guard hasSpace, let table = try? APKInspector.readEntry(apk, name: "resources.arsc", maxBytes: 32 * 1024 * 1024) else { return nil }
        return Resources.resolve(table)
    }

    private static let dependencies = [
        "L" + screen + "VideoMinimizableDiscoverySavedState;": [".field public final a:" + videoInfo],
        videoInfo: [".method public final f()L" + model + "VideoFile;"],
        "L" + model + "VideoFile;": [
            ".method public abstract P3()L" + model + "VideoCanDownload;",
            ".method public abstract q7()L" + model + "VideoUrlStorage;"
        ],
        "L" + model + "VideoCanDownload;": [
            ".field public static final enum FILE:L" + model + "VideoCanDownload;",
            ".field public static final enum CACHE_AND_FILE:L" + model + "VideoCanDownload;"
        ],
        "L" + model + "VideoUrl;": [
            ".method public static values()[L" + model + "VideoUrl;",
            ".method public final k()I"
        ],
        "L" + model + "VideoUrlStorage;": [".method public final x8(L" + model + "VideoUrl;)Ljava/lang/String;"]
    ]
    static var owners: Set<String> { Set(dependencies.keys).union([owner, payloadOwner, partitionClass]) }
    static var payloadHit: Hit {
        Hit(patch: .videoDownload, file: payloadDirectory + "/" + payloadPath,
            target: payloadOwner, ruleID: payloadRuleID)
    }

    static func canApply(in directories: [URL], classSource: (String) -> String?) -> Bool {
        let marker = String(partitionClass.dropFirst().dropLast()) + ".smali"
        guard let destination = directories.first(where: { $0.lastPathComponent == payloadDirectory }),
              FileManager.default.fileExists(atPath: destination.appendingPathComponent(marker).path),
              directories.allSatisfy({
            let payload = $0.appendingPathComponent(payloadPath)
            return !FileManager.default.fileExists(atPath: payload.path) &&
                (try? FileManager.default.destinationOfSymbolicLink(atPath: payload.path)) == nil
        }) else { return false }
        return dependencies.allSatisfy { owner, members in
            guard let source = classSource(owner) else { return false }
            var declared = Set<String>()
            SmaliDirectiveScan.forEach(source) { declared.insert($0.trimmingCharacters(in: .whitespaces)) }
            return members.allSatisfy(declared.contains)
        }
    }

    static func hasCurrentVideo(_ source: String) -> Bool {
        guard !source.contains(payloadOwner),
              let start = source.range(of: "\n.method public final D9()Landroid/os/Parcelable;"),
              let end = source.range(of: "\n.end method", range: start.upperBound..<source.endIndex) else { return false }
        let body = source[start.upperBound..<end.lowerBound]
        return body.contains("Lcom/vk/mvi/androidx/MviImplFragment;->getFeature()Lo64/f;") &&
            body.contains("L" + screen + "z3;->a:" + videoInfo) &&
            body.contains("L" + screen + "VideoMinimizableDiscoverySavedState;-><init>(" + videoInfo)
    }

    static func replacement(_ body: [String], modifiers: [String], resources: Resources) -> [String]? {
        guard modifiers.count == 4, Array(modifiers.prefix(3)) == [".method", "public", "final"],
              modifiers[3].hasSuffix(prototype),
              let parsed = PrivacyProfile.parse(body),
              [".locals 6", ".registers 8"].contains(parsed.registers.trimmingCharacters(in: .whitespaces)),
              VK62209Profile.instructions(parsed.code).first == "invoke-virtual {p0}, Landroidx/fragment/app/Fragment;->getParentFragmentManager()Landroidx/fragment/app/FragmentManager;",
              parsed.code.contains(where: { $0.trimmingCharacters(in: .whitespaces) == "const v1, 0x" + String(resources.container, radix: 16) }) else { return nil }
        let hook = "    invoke-static {p0, p1}, " + payloadOwner + "->attach(" + owner + "Landroid/view/View;)V"
        return [parsed.registers] + parsed.metadata + [hook] + parsed.code
    }
}
