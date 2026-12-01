import Foundation

/// Unverified cross-version newsfeed targets. Only explicit DTO variants present
/// in the decoded APK and trivial local feature getters qualify for modification.
/// No ordinary post, generic list or server pagination field is removed.
enum VKNewsfeedProfile {
    static let owner = ListFilterProfile.news + "NewsfeedGenericResponseDto;"
    static let recommendationID = owner + "->items:recommendations"
    static let smartID = "vk-newsfeed:smart-feed-local-flag"

    // Candidate names, not an assertion that any particular VK build contains them.
    static let recommendationTypes = [
        "RecommendedPost", "RecommendedPosts", "RecommendedPostsBlock",
        "Recommendation", "Recommendations", "RecommendationsBlock",
        "RecommendedGroups", "RecommendedFriends", "RecommendedUsers",
        "SuggestedPost", "SuggestedPosts", "SuggestedPostsBlock",
        "RecommendedPostBlock", "RecommendationBlock"
    ].map { ListFilterProfile.news + "NewsfeedNewsfeedItemDto$NewsfeedItem" + $0 + "Dto;" }

    static func recommendationRule(cls: String, signature: String, body: [String],
                                   available: Set<String>?) -> ListFilterProfile.Rule? {
        guard cls == owner, signature.hasSuffix("()Ljava/util/List;"), let available else { return nil }
        let excluded = recommendationTypes.filter(available.contains)
        guard !excluded.isEmpty else { return nil }
        let lines = VK62209Profile.instructions(body)
        guard lines.count == 2 else { return nil }
        let parts = lines[0].replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 4, parts[0] == "iget-object", parts[2] == "p0",
              parts[3] == cls + "->items:Ljava/util/List;", lines[1] == "return-object " + parts[1] else { return nil }
        return .init(patch: .vkRecommendations, owner: cls, excluded: excluded)
    }

    static let smartFields: [String: Set<String>] = [
        "isSmartFeedEnabled()Z": ["smartFeedEnabled", "isSmartFeedEnabled", "smart_feed_enabled"],
        "getSmartFeedEnabled()Z": ["smartFeedEnabled", "isSmartFeedEnabled", "smart_feed_enabled"],
        "isSmartNewsfeedEnabled()Z": ["smartNewsfeedEnabled", "isSmartNewsfeedEnabled", "smart_newsfeed_enabled"],
        "getSmartNewsfeedEnabled()Z": ["smartNewsfeedEnabled", "isSmartNewsfeedEnabled", "smart_newsfeed_enabled"]
    ]

    static func smartOwner(_ cls: String) -> Bool {
        ["Lcom/vk/newsfeed/", "Lcom/vk/feed/", "Lcom/vkontakte/android/fragments/news/"].contains { cls.hasPrefix($0) }
    }

    static func smartReplacement(cls: String, signature: String, body: [String]) -> [String]? {
        guard smartOwner(cls), let fields = smartFields[signature] else { return nil }
        let lines = VK62209Profile.instructions(body)
        guard lines.count == 2 else { return nil }
        let parts = lines[0].replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 4, parts[0] == "iget-boolean", parts[2] == "p0",
              fields.contains(where: { parts[3] == cls + "->" + $0 + ":Z" }),
              lines[1] == "return " + parts[1] else { return nil }
        return ["    .locals 1", "    const/4 v0, 0x0", "    return v0"]
    }
}
