import Foundation

/// Reference changes verified against VK Video 2.2 (58126).
enum VKVideo58126Profile {
    static let banner = "Ltf3/d;"
    static let fetchOwner = "Lk83/u;"
    static let adsService = "Lk83/p;"
    static let optionalFactory = "Lv52/a1$a;->a()Lv52/a1;"

    private static let types = ["Luf3/d;": banner, "Ll83/w;": fetchOwner, "Ll83/r;": adsService,
                                "Low3/d;": "Lnw3/e;", "Lly0/b;": "Lmy0/b;"]

    static let aliases = Dictionary(uniqueKeysWithValues: (VKVideo57043Profile.rules + VKVideoNetworkProfile.rules).compactMap { rule -> (String, String)? in
        guard let owner = types[rule.owner] else { return nil }
        return (owner + "->" + rule.signature.replacingOccurrences(of: rule.owner, with: owner), rule.id)
    })

    static func invokeAlternative(for patch: Patch, owner: String, marker: String) -> String? {
        switch patch {
        case .videoVKTracker where owner == VKVideo57043Profile.tracker:
            return marker == "Lzd/e;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" ? "Lo40/c;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" : nil
        case .videoVKTracker where owner == "Lnw3/e;":
            if marker == "La33/u;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" { return "Lc0;-><init>(ILjava/lang/Object;Ljava/lang/Object;)V" }
            return marker.replacingOccurrences(of: "Low3/d;->", with: "Lnw3/e;->")
        case .videoAdStats, .videoUsageStats:
            guard owner == banner || owner == "Lmy0/b;" else { return nil }
            if marker == "Ltj5/a;->g()Lvj5/d;" { return "Luj5/a;->g()Lwj5/d;" }
            return marker.replacingOccurrences(of: "Lwj5/", with: "Lxj5/")
        default:
            return nil
        }
    }
}
