import Foundation

/// Application-specific selections. Shared rules are reused only where their
/// structural predicates have been checked for the target application.
public enum ApplicationProfile: String, CaseIterable, Identifiable, Sendable {
    case vk = "com.vkontakte.android"
    case video = "com.vk.vkvideo"
    public var id: String { rawValue }
    public var title: String { self == .vk ? "ВКонтакте" : "VK Видео" }

    private static let videoOnly: Set<Patch> = [
        .videoSportAds, .videoBannerRequests, .videoMyTracker, .videoMyTrackerConfig, .videoVKTracker, .videoNetworkAds, .videoAdStats, .videoUsageStats
    ]
    public var patches: [Patch] {
        switch self {
        case .vk: return Patch.allCases.filter { !Self.videoOnly.contains($0) }
        case .video:
            let supported: Set<Patch> = Self.videoOnly.union([
                .video, .feed, .clips, .manifestPrivacy, .nativeDiagnostics, .measurementTelemetry
            ])
            return Patch.allCases.filter { supported.contains($0) }
        }
    }
    public var recommended: Set<Patch> {
        switch self {
        case .vk: return [.music, .video, .feed, .clips, .banners]
        case .video: return Set(patches.filter { $0 != .nativeDiagnostics })
        }
    }
}
