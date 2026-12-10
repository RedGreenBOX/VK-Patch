import Foundation

/// VK 62293: the global LEGO/Milkshake design system, not an unrelated
/// Compose top bar. Names and constructor field layouts verified in DEX:
/// LegoRedesignConfig (classes15), LegoUiState (classes12), central selectors
/// (classes15). All four rules must match uniquely before applying a mode.
enum VKDesignProfile {
    static let config = "Lxsna/zt70;"
    static let state = "Lcom/vk/core/ui/themes/a;"
    static let newestConfig = "Lxsna/sn70;"
    static let newestSelector = "Lxsna/tn70;"
    static let currentConfig = "Lxsna/os70;"
    static let currentSelector = "Lxsna/ps70;"
    static let selector = "Lxsna/au70;"
    static let preset = "Lcom/vk/toggle/data/LegoScreenPreset;"
    static let configSignature = "<init>(Ljava/util/List;ZZZZZ" + preset + "ZLjava/lang/Integer;ZZLjava/lang/Integer;)V"
    static let stateSignature = "<init>(ZZZLjava/util/Set;ZZLcom/vk/design/tiers/DesignTierState;Z)V"
    static let globalSignature = "i()Z"
    static let selectionSignature = "j(Lcom/vk/toggle/b$d;IZ)Z"
    static let sites: Set<String> = [
        config + "->" + configSignature, state + "->" + stateSignature,
        selector + "->" + globalSignature, selector + "->" + selectionSignature
    ]

    static let newestSites: [String: String] = [
        newestConfig + "->" + configSignature: config + "->" + configSignature,
        newestSelector + "->" + globalSignature: selector + "->" + globalSignature,
        newestSelector + "->" + selectionSignature: selector + "->" + selectionSignature
    ]
    private static let currentSites = [
        currentConfig + "->" + configSignature: config + "->" + configSignature,
        currentSelector + "->" + globalSignature: selector + "->" + globalSignature,
        currentSelector + "->" + selectionSignature: selector + "->" + selectionSignature
    ]
    static let scanSites = sites.union(newestSites.keys).union(currentSites.keys)

    static func conflicts(_ selected: Set<Patch>) -> Bool {
        selected.contains(.vkOldDesign) && selected.contains(.vkNewDesign)
    }
    static func mode(_ selected: Set<Patch>) -> Patch? {
        guard !conflicts(selected) else { return nil }
        return selected.contains(.vkOldDesign) ? .vkOldDesign : selected.contains(.vkNewDesign) ? .vkNewDesign : nil
    }
    static func id(_ patch: Patch, _ site: String) -> String {
        (newestSites[site] ?? currentSites[site] ?? site) + ":design:" + patch.rawValue
    }

    /// The complete trivial constructors are deliberately matched, including
    /// parameter order and field types. No arbitrary obfuscated field search.
    static func constructorInstructions(owner: String, types: [String]) -> [String] {
        var result = ["invoke-direct {p0}, Ljava/lang/Object;-><init>()V"]
        let fields = Array("abcdefghijkl")
        for (index, type) in types.enumerated() {
            let op = type == "Z" ? "iput-boolean " : "iput-object "
            result.append(op + "p" + String(index + 1) + ", p0, " + owner + "->" + String(fields[index]) + ":" + type)
        }
        result.append("return-void")
        return result
    }
    static let configTypes = ["Ljava/util/List;", "Z", "Z", "Z", "Z", "Z", preset, "Z", "Ljava/lang/Integer;", "Z", "Z", "Ljava/lang/Integer;"]
    static let stateTypes = ["Z", "Z", "Z", "Ljava/util/Set;", "Z", "Z", "Lcom/vk/design/tiers/DesignTierState;", "Z"]

    static func transform(cls: String, signature: String, modifiers: [String], body: [String], patch: Patch) -> [String]? {
        let identity = cls + "->" + signature
        guard scanSites.contains(identity), patch == .vkOldDesign || patch == .vkNewDesign,
              !modifiers.contains("native"), !modifiers.contains("abstract"),
              !modifiers.contains("synchronized"), !modifiers.contains("declared-synchronized"),
              let parsed = PrivacyProfile.parse(body) else { return nil }
        let code = VK62209Profile.instructions(parsed.code)
        let enable = patch == .vkNewDesign
        let value = enable ? "0x1" : "0x0"
        let reg = parsed.registers.trimmingCharacters(in: .whitespacesAndNewlines)

        let isConfig = [config, newestConfig, currentConfig].contains(cls)
        if isConfig || cls == state {
            guard !modifiers.contains("static"), modifiers.contains("constructor") else { return nil }
            let types = isConfig ? configTypes : stateTypes
            let expected = constructorInstructions(owner: cls, types: types)
            guard code == expected, [".locals 0", ".registers " + String(types.count + 1)].contains(reg) else { return nil }
            var injected: [String] = []
            if isConfig {
                // isEnabledEverywhere, isDisabled, usesScreenMask,
                // isScreenSelectionValid, minBuildVer, isForced, activationEnabled.
                // Keep font/accent options for new design; remove Lego-specific
                // overrides in old mode. No onboarding/activation flow forced.
                if enable {
                    injected += ["sget-object p7, " + preset + "->ALL:" + preset,
                                 "invoke-virtual {p7}, " + preset + "->j()Ljava/util/List;",
                                 "move-result-object p1"]
                } else {
                    injected += ["invoke-static {}, Ljava/util/Collections;->emptyList()Ljava/util/List;",
                                 "move-result-object p1", "const/4 p3, 0x0", "const/4 p4, 0x0"]
                }
                injected += ["const/4 p2, " + value, "const/4 p5, " + (enable ? "0x0" : "0x1"),
                             "const/4 p6, 0x0", "const/4 p8, " + value,
                             "const/4 p10, " + value, "const/4 p11, 0x0"]
                if enable { injected.append("const/4 p9, 0x0") }
            } else {
                // isLegoAvailable, isGlobalLegoTheme, isEnabledEverywhere.
                // a() subsequently publishes these to the shared screen/theme
                // selectors and Compose theme, using the existing app logic.
                injected = ["const/4 p1, " + value, "const/4 p2, " + value, "const/4 p3, " + value, "const/4 p8, 0x0"]
                if !enable {
                    injected += ["invoke-static {}, Ljava/util/Collections;->emptySet()Ljava/util/Set;",
                                 "move-result-object p4", "const/4 p5, 0x0", "const/4 p6, 0x0"]
                }
            }
            return [parsed.registers] + parsed.metadata + ["    " + expected[0]] +
                injected.map { "    " + $0 } + expected.dropFirst().map { "    " + $0 }
        }

        guard [selector, newestSelector, currentSelector].contains(cls), modifiers.contains("static") else { return nil }
        let activeConfig = cls == currentSelector ? currentConfig : (cls == newestSelector ? newestConfig : config)
        let requirements: [String]
        if signature == globalSignature {
            guard [".locals 3", ".registers 3"].contains(reg) else { return nil }
            requirements = [cls + "->h()Z", cls + "->a:" + cls,
                            cls + "->d(Z)Lcom/vk/toggle/b$d;", "Lcom/vk/core/apps/BuildInfo;->g:I",
                            cls + "->" + selectionSignature]
        } else if cls != selector {
            guard signature == selectionSignature, [".locals 0", ".registers 3"].contains(reg) else { return nil }
            let configGetter = cls == currentSelector ? "n" : "m"
            let gates = cls == currentSelector ? ["Lxsna/jqx0;->A()Z", "Lxsna/gy70;->b()Z", "Lxsna/jqx0;->z()Z"] :
                ["Lxsna/osf1;->v()Z", "Lxsna/lt70;->b()Z", "Lxsna/osf1;->u()Z"]
            requirements = [cls + "->f(Lcom/vk/toggle/b$d;IZ)Z",
                            cls + "->" + configGetter + "(Lcom/vk/toggle/b$d;I)" + activeConfig,
                            activeConfig + "->j:Z", activeConfig + "->k:Z",
                            "Lcom/vk/core/apps/BuildInfo;->s()Z"] + gates
        } else {
            guard signature == selectionSignature, [".locals 1", ".registers 4"].contains(reg) else { return nil }
            requirements = [selector + "->f(Lcom/vk/toggle/b$d;IZ)Z",
                            selector + "->l(Lcom/vk/toggle/b$d;I)" + config,
                            config + "->j:Z", config + "->k:Z",
                            ", \"vk_theme_helper\"", ", \"lego_enabled_by_user\"",
                            "Lcom/vk/core/preference/Preference;->d(Ljava/lang/String;Ljava/lang/String;Z)Z",
                            "Lxsna/yyh0;->n()Z"]
        }
        guard requirements.allSatisfy({ marker in code.contains(where: { $0.hasSuffix(marker) }) }),
              code.contains(where: { $0.hasPrefix("return ") }),
              code.contains(where: { $0.hasPrefix("if-") }) else { return nil }
        return ["    .locals 1"] + parsed.metadata + ["    const/4 v0, " + value, "    return v0"]
    }
}
