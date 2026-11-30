import Foundation

// Concrete DTOs and trivial getters observed in classes19.dex of the supplied APK.
// Deliberately do not hide labels or modify the flags that hide clip ad banners.
enum ListFilterProfile {
    struct Rule {
        let patch: Patch
        let owner: String
        let excluded: [String]
    }
    static let news = "Lcom/vk/api/generated/newsfeed/dto/"
    static let clips = "Lcom/vk/api/generated/shortVideo/dto/"
    static let rules = [
        Rule(patch: .feed, owner: news + "NewsfeedGenericResponseDto;", excluded: [news + "NewsfeedNewsfeedItemDto$NewsfeedItemAdsBlockDto;"]),
        Rule(patch: .clips, owner: clips + "ShortVideoRecomFeedDto;", excluded: ["FloatingAd", "MarketAd", "MytargetSdkAd", "MytargetSdkCarousel", "MytargetSdkPromo", "MytargetSdkStatic", "MytargetSdkVideo", "StaticAd"].map { clips + "ShortVideoRecomFeedItemDto$ShortVideoFeedItemShortVideo" + $0 + "Dto;" })
    ]
    static func match(cls: String, signature: String, body: [String], available: Set<String>?) -> Rule? {
        guard signature.hasSuffix("()Ljava/util/List;"), let rule = rules.first(where: { $0.owner == cls }) else { return nil }
        let exclusions = available.map { classes in rule.excluded.filter(classes.contains) } ?? rule.excluded
        guard !exclusions.isEmpty else { return nil }
        let lines = VK62209Profile.instructions(body)
        guard lines.count == 2 else { return nil }
        let parts = lines[0].replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 4, parts[0] == "iget-object", parts[2] == "p0", parts[3] == cls + "->items:Ljava/util/List;", lines[1] == "return-object " + parts[1] else { return nil }
        return Rule(patch: rule.patch, owner: rule.owner, excluded: exclusions)
    }
    static func replacement(_ rule: Rule) -> [String] {
        let condition = rule.excluded.flatMap {
            ["    instance-of v3, v4, \($0)", "    if-nez v3, :vkpatch_loop"]
        }
        return replacement(owner: rule.owner, skipItem: condition)
    }

    static func replacement(owner: String, skipItem: [String]) -> [String] {
        // Copy instead of mutating the source list; keep order and null.
        ["    .locals 5",
         "    iget-object v0, p0, \(owner)->items:Ljava/util/List;",
         "    if-eqz v0, :vkpatch_null",
         "    new-instance v1, Ljava/util/ArrayList;",
         "    invoke-direct {v1}, Ljava/util/ArrayList;-><init>()V",
         "    invoke-interface {v0}, Ljava/util/List;->iterator()Ljava/util/Iterator;",
         "    move-result-object v2",
         "    :vkpatch_loop",
         "    invoke-interface {v2}, Ljava/util/Iterator;->hasNext()Z",
         "    move-result v3",
         "    if-eqz v3, :vkpatch_done",
         "    invoke-interface {v2}, Ljava/util/Iterator;->next()Ljava/lang/Object;",
         "    move-result-object v4"] + skipItem + [
         "    invoke-virtual {v1, v4}, Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z",
         "    goto :vkpatch_loop",
         "    :vkpatch_done",
         "    return-object v1",
         "    :vkpatch_null",
         "    return-object v0"]
    }
}
