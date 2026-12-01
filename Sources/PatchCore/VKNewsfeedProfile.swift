import Foundation

/// Unverified cross-version newsfeed targets. Only explicit DTO variants present
/// in the decoded APK and trivial local feature getters qualify for modification.
/// No ordinary post, generic list or server pagination field is removed.
enum VKNewsfeedProfile {
    static let owner = ListFilterProfile.news + "NewsfeedGenericResponseDto;"
    static let recommendationID = owner + "->items:recommendations"
    static let smartID = "vk-newsfeed:smart-feed-local-flag"
    static let postOwner = ListFilterProfile.news + "NewsfeedNewsfeedItemDto$NewsfeedItemPostDto;"

    // Candidate names, not an assertion that any particular VK build contains them.
    static let recommendationTypes = [
        "RecommendedPost", "RecommendedPosts", "RecommendedPostsBlock",
        "Recommendation", "Recommendations", "RecommendationsBlock",
        "RecommendedGroups", "RecommendedFriends", "RecommendedUsers",
        "SuggestedPost", "SuggestedPosts", "SuggestedPostsBlock",
        "RecommendedPostBlock", "RecommendationBlock",
        // Public final DTO variants verified in VK 10.0 build 62293, classes19.dex.
        "FriendsRecommendBlock", "FriendsRecommendationsGroupsBlock",
        "RecommendedAppBlock", "RecommendedArtistsBlock", "RecommendedAudiosBlock",
        "RecommendedChannelsBlock", "RecommendedChatsBlock", "RecommendedGroupsBlock",
        "RecommendedNarrativesBlock"
    ].map { ListFilterProfile.news + "NewsfeedNewsfeedItemDto$NewsfeedItem" + $0 + "Dto;" }

    // Only use a public, final post DTO with one verified public boolean getter.
    // Obfuscated method names are supported if the field is explicit.
    static func postAccessor(_ source: String) -> String? {
        let lines = source.components(separatedBy: "\n")
        let declarations = lines.map { $0.trimmingCharacters(in: .whitespaces) }
        guard let declaration = declarations.first(where: { $0.hasPrefix(".class ") }) else { return nil }
        let words = declaration.split(whereSeparator: \.isWhitespace)
        guard words.last.map(String.init) == postOwner, words.contains("public"),
              words.contains("final"), !words.contains("interface"), !words.contains("abstract") else { return nil }
        let fields: Set<String> = ["isRecommended", "isRecommendation", "is_recommended", "is_recommendation"]
        let declaredFields = declarations.compactMap { line -> String? in
            guard line.hasPrefix(".field "), !line.contains(" = "), let last = line.split(whereSeparator: \.isWhitespace).last,
                  !line.split(whereSeparator: \.isWhitespace).contains("static"), last.hasSuffix(":Z") else { return nil }
            let name = String(last.dropLast(2))
            return fields.contains(name) ? name : nil
        }
        guard declaredFields.count == 1, let field = declaredFields.first else { return nil }
        var matches: [String] = []
        for method in source.components(separatedBy: ".method ").dropFirst() {
            guard let end = method.range(of: ".end method") else { return nil }
            let parts = String(method[..<end.lowerBound]).components(separatedBy: "\n")
            guard let header = parts.first else { continue }
            let mods = header.split(whereSeparator: \.isWhitespace)
            guard mods.contains("public"), !mods.contains("static"), !mods.contains("native"),
                  !mods.contains("abstract"), !mods.contains("synchronized"), !mods.contains("declared-synchronized"),
                  let signature = mods.last.map(String.init), signature.hasSuffix("()Z") else { continue }
            let (code, _) = Engine.splitAnnotations(Array(parts.dropFirst()))
            guard let code else { continue }
            let instructions = VK62209Profile.instructions(code)
            guard instructions.count == 2,
                  code.contains(where: { let line = $0.trimmingCharacters(in: .whitespaces); return line.hasPrefix(".locals ") || line.hasPrefix(".registers ") }) else { continue }
            let operands = instructions[0].replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
            guard operands.count == 4, operands[0] == "iget-boolean", operands[2] == "p0",
                  operands[3] == postOwner + "->" + field + ":Z", instructions[1] == "return " + operands[1] else { continue }
            matches.append(signature)
        }
        return matches.count == 1 ? matches.first : nil
    }

    static func postCondition(accessor: String) -> [String] {
        ["    instance-of v3, v4, " + postOwner,
         "    if-eqz v3, :vkpatch_keep_post",
         "    check-cast v4, " + postOwner,
         "    invoke-virtual {v4}, " + postOwner + "->" + accessor,
         "    move-result v3",
         "    if-nez v3, :vkpatch_loop",
         "    :vkpatch_keep_post"]
    }

    static func recommendationRule(cls: String, signature: String, body: [String],
                                   available: Set<String>?, postAccessor: String? = nil) -> ListFilterProfile.Rule? {
        guard cls == owner, signature.hasSuffix("()Ljava/util/List;") else { return nil }
        let excluded = recommendationTypes.filter { available?.contains($0) == true }
        guard !excluded.isEmpty || postAccessor != nil else { return nil }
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

    // Positive chronological selectors are the inverse of smart-feed flags.
    static let chronologicalFields: [String: Set<String>] = [
        "isChronologicalFeedEnabled()Z": ["chronologicalFeedEnabled", "isChronologicalFeedEnabled"],
        "getChronologicalFeedEnabled()Z": ["chronologicalFeedEnabled", "isChronologicalFeedEnabled"],
        "isNewsfeedChronological()Z": ["newsfeedChronological", "isNewsfeedChronological"]
    ]

    static func isSmartSelector(_ signature: String) -> Bool {
        smartFields[signature] != nil || chronologicalFields[signature] != nil
    }

    static func smartOwner(_ cls: String) -> Bool {
        ["Lcom/vk/newsfeed/", "Lcom/vk/feed/", "Lcom/vkontakte/android/fragments/news/"].contains { cls.hasPrefix($0) }
    }

    static func smartReplacement(cls: String, signature: String, body: [String]) -> [String]? {
        guard smartOwner(cls), let fields = smartFields[signature] ?? chronologicalFields[signature] else { return nil }
        let lines = VK62209Profile.instructions(body)
        guard lines.count == 2 else { return nil }
        let parts = lines[0].replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 4, parts[0] == "iget-boolean", parts[2] == "p0",
              fields.contains(where: { parts[3] == cls + "->" + $0 + ":Z" }),
              lines[1] == "return " + parts[1] else { return nil }
        let value = chronologicalFields[signature] == nil ? "0x0" : "0x1"
        return ["    .locals 1", "    const/4 v0, " + value, "    return v0"]
    }
    // Read-only inventory, separate from applied rules. Public API endpoints
    // are exact strings; internal keys are leads, never asserted semantics.
    private static let endpointMarkers: Set<String> = [
        "newsfeed.get", "newsfeed.getRecommended", "newsfeed.getSuggestedSources",
        "newsfeed.getFeed", "newsfeed.getFeedExp", "newsfeed.getFollowingFeed",
        "newsfeed.getSimilarNews", "newsfeed.getSubscribersFeed"
    ]
    private static let sortMarkers: Set<String> = [
        "smart_feed", "smart_feed_enabled", "smart_newsfeed", "newsfeed_order",
        "feed_order", "chronological", "chronological_feed", "is_recommended",
        "is_recommendation", "recommended_post", "recommendation_type",
        "show_recommendations", "feed_remove_recommendations", "smart_feed_merge",
        "REVERSE_CHRONOLOGICAL", "CHRONOLOGICAL", "Сначала интересные", "По времени публикации"
    ]
    private static let markers = endpointMarkers.union(sortMarkers)

    static func audit(_ source: String, selected: Set<Patch>, file: String) -> [Hit] {
        let recommendations = selected.contains(.vkRecommendations)
        let smart = selected.contains(.vkSmartFeed)
        guard recommendations || smart,
              markers.contains(where: { source.contains("\"" + $0 + "\"") }) else { return [] }
        var owner: String?
        var method: String?
        var found: Set<String> = []
        var result: [Hit] = []
        for raw in source.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix(".class ") {
                owner = line.split(whereSeparator: \.isWhitespace).last.map(String.init)
            } else if line.hasPrefix(".method ") {
                method = line.split(whereSeparator: \.isWhitespace).last.map(String.init)
                found.removeAll(keepingCapacity: true)
            } else if line == ".end method" {
                if let owner, let method {
                    for marker in found.sorted() {
                        // Only report ambiguous internal literals in a newsfeed
                        // owner or in a method that also names an exact endpoint.
                        guard endpointMarkers.contains(marker) || smartOwner(owner) ||
                              owner.hasPrefix(ListFilterProfile.news) ||
                              !found.isDisjoint(with: endpointMarkers) else { continue }
                        let recommendation = marker == "newsfeed.getRecommended" ||
                            marker == "newsfeed.getSuggestedSources" || marker.contains("recommend")
                        let patch: Patch = recommendation ? .vkRecommendations : .vkSmartFeed
                        guard selected.contains(patch) else { continue }
                        result.append(Hit(patch: patch, file: file,
                                          target: owner + "->" + method + " · audit: " + marker))
                    }
                }
                method = nil
                found.removeAll(keepingCapacity: true)
            } else if method != nil, line.hasPrefix("const-string ") || line.hasPrefix("const-string/jumbo ") {
                guard let quote = line.firstIndex(of: "\""), line.hasSuffix("\"") else { continue }
                let value = String(line[line.index(after: quote)..<line.index(before: line.endIndex)])
                if markers.contains(value) { found.insert(value) }
            }
        }
        return result
    }
}
