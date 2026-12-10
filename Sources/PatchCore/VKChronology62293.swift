import Foundation

/// Exact local preference and both request implementations in the provided
/// 62293 DEX. Change existing sort values only, never pagination or section.
enum VKChronology62293 {
    static let preference = "Lxsna/m2h0;->j()Z"
    static let legacySignature = "<init>(Ljava/lang/String;ILjava/lang/Boolean;Lorg/json/JSONObject;Lxsna/n2h0;Z)V"
    static let legacy: [String: String] = ["Lxsna/cah0;->" + legacySignature: "newsfeed.getFeed",
                                          "Lxsna/dah0;->" + legacySignature: "newsfeed.getFeedExp"]
    static func generatedSignature(_ variant: String) -> String {
        "(Ljava/util/List;Ljava/lang/String;Ljava/util/List;Ljava/lang/String;Lcom/vk/api/generated/newsfeed/dto/NewsfeedGet" + variant + "ConnectionTypeDto;Ljava/lang/String;Ljava/lang/String;Ljava/lang/Boolean;Lcom/vk/api/generated/newsfeed/dto/NewsfeedGet" + variant + "IntentDto;Ljava/lang/String;Ljava/lang/Long;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Lxsna/u350;"
    }
    static let generated: [String: String] = [
        "Lxsna/ysh0;->f" + generatedSignature("Feed"): "newsfeed.getFeed",
        "Lxsna/ysh0;->m" + generatedSignature("FeedExp"): "newsfeed.getFeedExp"
    ]
    static let sites = Set([preference] + Array(legacy.keys) + Array(generated.keys))
    static let newestPreference = "Lxsna/twg0;->j()Z"
    static let newestLegacySignature = legacySignature.replacingOccurrences(of: "Lxsna/n2h0;", with: "Lxsna/uwg0;")
    static func newestGeneratedSignature(_ variant: String) -> String {
        generatedSignature(variant).replacingOccurrences(of: "Lxsna/u350;", with: "Lxsna/gy40;")
    }
    static let newestSites: [String: String] = [
        newestPreference: preference,
        "Lxsna/v4h0;->" + newestLegacySignature: "Lxsna/cah0;->" + legacySignature,
        "Lxsna/w4h0;->" + newestLegacySignature: "Lxsna/dah0;->" + legacySignature,
        "Lxsna/tnh0;->f" + newestGeneratedSignature("Feed"): "Lxsna/ysh0;->f" + generatedSignature("Feed"),
        "Lxsna/tnh0;->m" + newestGeneratedSignature("FeedExp"): "Lxsna/ysh0;->m" + generatedSignature("FeedExp")
    ]
    static let scanSites = sites.union(newestSites.keys)
    static func id(_ site: String) -> String { (newestSites[site] ?? site) + ":chronology" }
    private static let stringWrite = "Lxsna/aiu0;->S(Ljava/lang/String;Ljava/lang/String;)V"
    private static let generatedWrite = "Lxsna/u350;->n(Lxsna/u350;Ljava/lang/String;Ljava/lang/String;III)V"

    static func canDiscover(in source: String, owner: String) -> Bool {
        owner.hasPrefix("Lxsna/") && (source.contains("\"newsfeed_is_top\"") || (source.contains("\"forced_feed_type\"") && source.contains("\"newsfeed.getFeed")))
    }

    /// Resolve a renamed request by its typed method, endpoint and writer.
    private static func discover(signature: String, body: [String]) -> (site: String, writer: String?)? {
        if signature.hasSuffix("()Z") { return (preference, nil) }
        guard let start = signature.firstIndex(of: "("), let end = signature.lastIndex(of: ")") else { return nil }
        let parameters = signature[start...end]
        let result = String(signature[signature.index(after: end)...])
        let oldCode = VK62209Profile.instructions(body)
        let isConstructor = signature.hasPrefix("<init>(Ljava/lang/String;ILjava/lang/Boolean;Lorg/json/JSONObject;Lxsna/") && signature.hasSuffix(";Z)V")
        if isConstructor {
            let prefix = "invoke-direct {p0, v0}, "
            let suffix = "-><init>(Ljava/lang/String;)V"
            let endpoints = legacy.compactMap { site, name -> (String, String)? in
                let pair = oldCode.indices.dropLast().filter {
                    oldCode[$0].hasSuffix(", \"" + name + "\"") && oldCode[$0+1].hasPrefix(prefix + "Lxsna/") && oldCode[$0+1].hasSuffix(suffix)
                }
                guard pair.count == 1, let i = pair.first else { return nil }
                return (site, String(oldCode[i+1].dropFirst(prefix.count).dropLast(suffix.count)))
            }
            guard endpoints.count == 1, let (site, owner) = endpoints.first else { return nil }
            let writers = Set(oldCode.compactMap { line -> String? in
                guard line.hasPrefix("invoke-virtual {p0, p1, v1}, " + owner + "->"),
                      line.hasSuffix("(Ljava/lang/String;Ljava/lang/String;)V") else { return nil }
                return String(line.dropFirst("invoke-virtual {p0, p1, v1}, ".count))
            })
            return writers.count == 1 ? (site, writers.first) : nil
        }
        guard result.hasPrefix("Lxsna/"), result.hasSuffix(";"), oldCode.contains("new-instance v0, " + result),
              oldCode.contains("move-object p1, v0"), oldCode.contains("return-object p1") else { return nil }
        for variant in ["Feed", "FeedExp"] {
            let type = generatedSignature(variant)
            let endpoint = "newsfeed.get" + variant
            guard parameters == type.prefix(through: type.lastIndex(of: ")")!),
                  let site = generated.first(where: { $0.value == endpoint })?.key,
                  oldCode.indices.dropLast().contains(where: {
                      oldCode[$0].hasSuffix(", \"" + endpoint + "\"") &&
                          oldCode[$0+1].hasPrefix("invoke-direct {v0, v3, v1, v2}, " + result + "-><init>(Ljava/lang/String;")
                  }) else { continue }
            let prefix = "invoke-static/range {p1 .. p6}, "
            let writers = Set(oldCode.compactMap { line -> String? in
                guard line.hasPrefix(prefix + result + "->"), line.hasSuffix("(" + result + "Ljava/lang/String;Ljava/lang/String;III)V") else { return nil }
                return String(line.dropFirst(prefix.count))
            })
            if writers.count == 1 { return (site, writers.first) }
        }
        return nil
    }

    static func transform(cls: String, signature: String, modifiers: [String], body: [String]) -> [String]? {
        match(cls: cls, signature: signature, modifiers: modifiers, body: body)?.replacement
    }

    static func match(cls: String, signature: String, modifiers: [String], body: [String]) -> (ruleID: String, replacement: [String])? {
        let actualSite = cls + "->" + signature
        let newest = newestSites[actualSite] != nil
        let alternate = !scanSites.contains(actualSite) && cls.hasPrefix("Lxsna/") ? discover(signature: signature, body: body) : nil
        let site = newestSites[actualSite] ?? alternate?.site ?? actualSite
        let stringWrite = alternate?.writer ?? (newest ? "Lxsna/n9u0;->V(Ljava/lang/String;Ljava/lang/String;)V" : Self.stringWrite)
        let generatedWrite = alternate?.writer ?? (newest ? "Lxsna/gy40;->m(Lxsna/gy40;Ljava/lang/String;Ljava/lang/String;III)V" : Self.generatedWrite)
        guard sites.contains(site), !modifiers.contains("abstract"), !modifiers.contains("native"),
              !modifiers.contains("synchronized"), !modifiers.contains("declared-synchronized") else { return nil }
        if site == preference {
            guard modifiers.contains("static"), let parsed = PrivacyProfile.parse(body) else { return nil }
            let instructions = VK62209Profile.instructions(parsed.code)
            let required = [cls + "->f:Ljava/util/concurrent/atomic/AtomicReference;",
                "Ljava/util/concurrent/atomic/AtomicReference;->get()Ljava/lang/Object;",
                "Ljava/util/concurrent/atomic/AtomicReference;->set(Ljava/lang/Object;)V",
                "\"feed_newsfeed\"", "\"newsfeed_is_top\"",
                "Lcom/vk/core/preference/Preference;->f(Ljava/lang/String;)Landroid/content/SharedPreferences;",
                "Landroid/content/SharedPreferences;->getBoolean(Ljava/lang/String;Z)Z",
                "Ljava/lang/Boolean;->booleanValue()Z"]
            guard required.allSatisfy({ marker in instructions.contains(where: { $0.hasSuffix(marker) }) }) else { return nil }
            return (id(site), ["    .locals 1"] + parsed.metadata + ["    const/4 v0, 0x0", "    return v0"])
        }

        // Retain labels, catch boundaries and parameter registers. Recognize
        // the exact instruction sequences found in the DEX, using either the
        // v-register spelling or its apktool p-register alias.
        let ops = body.enumerated().compactMap { offset, raw -> (Int, String)? in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#"), !line.hasPrefix(".line "),
                  !line.hasPrefix(".locals "), !line.hasPrefix(".registers ") else { return nil }
            return (offset, line)
        }
        let lines = ops.map { $0.1 }
        func constant(_ line: String, _ register: String, _ value: String) -> Bool {
            line == "const-string " + register + ", \"" + value + "\"" ||
            line == "const-string/jumbo " + register + ", \"" + value + "\""
        }
        func hasLiteral(_ value: String) -> Bool {
            lines.contains { ($0.hasPrefix("const-string ") || $0.hasPrefix("const-string/jumbo ")) && $0.hasSuffix(", \"" + value + "\"") }
        }
        func registerCount(_ locals: Int, _ total: Int) -> Bool {
            body.contains { raw in
                let t = raw.trimmingCharacters(in: .whitespaces)
                return t == ".locals \(locals)" || t == ".registers \(total)"
            }
        }
        if let endpoint = legacy[site] {
            guard !modifiers.contains("static"), registerCount(7, 14), hasLiteral(endpoint),
                  hasLiteral("feed_type"), hasLiteral("forced_feed_type"),
                  lines.contains(where: { $0.hasSuffix(stringWrite) }) else { return nil }
            let pairs = lines.indices.dropLast().filter {
                constant(lines[$0], "v1", "recent") && constant(lines[$0+1], "v2", "top")
            }
            guard pairs.count == 1, let pair = pairs.first else { return nil }
            // Both writes in the sample consume v1, optionally copied from v2.
            for key in ["feed_type", "forced_feed_type"] {
                let matches = lines.indices.dropLast().filter { i in
                    ["p1", "v8"].contains { k in
                        constant(lines[i], k, key) &&
                        ["p0", "v7"].contains { receiver in
                            lines[i+1] == "invoke-virtual {\(receiver), \(k), v1}, " + stringWrite
                        }
                    }
                }
                guard matches.count == 1 else { return nil }
            }
            var result = body
            result[ops[pair+1].0] = "    const-string/jumbo v2, \"recent\""
            return (id(site), result)
        }
        if let endpoint = generated[site] {
            guard !modifiers.contains("static"), registerCount(6, 22), hasLiteral(endpoint) else { return nil }
            var insertions: [(Int, String)] = []
            for (key, source) in [("forced_feed_type", ["p14", "v20"]), ("feed_type", ["p15", "v21"])] {
                let matches = lines.indices.dropLast(4).compactMap { i -> (Int, String)? in
                    guard ["p2", "v8"].contains(where: { constant(lines[i], $0, key) }),
                          ["p4", "v10"].contains(where: { lines[i+1] == "const/4 " + $0 + ", 0x0" }) else { return nil }
                    // key, zero, move-object/from16, static range call.
                    // No branch or label between the value move and call.
                    guard let dest = ["p3", "v9"].first(where: { d in source.contains { lines[i+2] == "move-object/from16 \(d), \($0)" } }),
                          ["{p1 .. p6}", "{v7 .. v12}"].contains(where: {
                              lines[i+3] == "invoke-static/range " + $0 + ", " + generatedWrite
                          }) else { return nil }
                    return (ops[i+2].0, dest)
                }
                guard matches.count == 1, let match = matches.first else { return nil }
                insertions.append(match)
            }
            var result = body
            for (index, dest) in insertions.sorted(by: { $0.0 > $1.0 }) {
                result.insert("    const-string/jumbo " + dest + ", \"recent\"", at: index+1)
            }
            return (id(site), result)
        }
        return nil
    }
}
