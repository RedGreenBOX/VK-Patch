import Foundation

/// Verified in VK 62293 classes12.dex. This changes only the main feed and
/// Explore top-bar implementation selection, not the entire design system.
enum VKDesignProfile {
    static let signature = "onCreateView(Landroid/view/LayoutInflater;Landroid/view/ViewGroup;Landroid/os/Bundle;)Landroid/view/View;"
    static let sites: Set<String> = [
        "Lcom/vk/home/HomeFragment2;->" + signature,
        "Lcom/vk/newsfeed/impl/explore/ExploreFragment;->" + signature
    ]
    static let flag = "Lcom/vk/toggle/features/FeedFeatures;->MAIN_FEED_COMPOSE_TOP_BAR:Lcom/vk/toggle/features/FeedFeatures;"
    static let manager = "Lcom/vk/toggle/b;->A:Lcom/vk/toggle/b;"
    static let check = "Lcom/vk/toggle/internal/ToggleManager;->a(Lcom/vk/toggle/b$a;)Z"

    static func conflicts(_ selected: Set<Patch>) -> Bool {
        selected.contains(.vkOldDesign) && selected.contains(.vkNewDesign)
    }
    static func mode(_ selected: Set<Patch>) -> Patch? {
        guard !conflicts(selected) else { return nil }
        return selected.contains(.vkOldDesign) ? .vkOldDesign : selected.contains(.vkNewDesign) ? .vkNewDesign : nil
    }
    static func id(_ patch: Patch, _ site: String) -> String { site + ":design:" + patch.rawValue }

    static func transform(cls: String, signature: String, body: [String], patch: Patch) -> [String]? {
        guard sites.contains(cls + "->" + signature),
              patch == .vkOldDesign || patch == .vkNewDesign else { return nil }
        // Keep labels and exception boundaries; skip only debug directives.
        let ops = body.enumerated().compactMap { offset, raw -> (Int, String)? in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#"), !line.hasPrefix(".line "),
                  !line.hasPrefix(".locals "), !line.hasPrefix(".registers ") else { return nil }
            return (offset, line)
        }
        let lines = ops.map { $0.1 }
        func register(_ line: String, _ prefix: String, _ suffix: String) -> String? {
            guard line.hasPrefix(prefix), line.hasSuffix(suffix) else { return nil }
            let reg = String(line.dropFirst(prefix.count).dropLast(suffix.count))
            guard reg.hasPrefix("v"), let number = Int(reg.dropFirst()), (0...255).contains(number) else { return nil }
            return reg
        }
        let matches = lines.indices.dropLast(4).compactMap { i -> (Int, String)? in
            guard let flagReg = register(lines[i], "sget-object ", ", " + flag),
                  lines[i+1] == "invoke-virtual {" + flagReg + "}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
                  let managerReg = register(lines[i+2], "sget-object ", ", " + manager),
                  lines[i+3] == "invoke-virtual {" + managerReg + ", " + flagReg + "}, " + check,
                  let resultReg = register(lines[i+4], "move-result ", ""),
                  resultReg == flagReg else { return nil }
            return (i+4, resultReg)
        }
        guard matches.count == 1, let (index, reg) = matches.first else { return nil }
        let assignment = "const/16 " + reg + (patch == .vkNewDesign ? ", 0x1" : ", 0x0")
        // Refuse to stack or override a previously selected design.
        if index+1 < lines.count, lines[index+1].hasPrefix("const/16 " + reg + ", ") { return nil }
        var result = body
        result.insert("    " + assignment, at: ops[index].0+1)
        return result
    }
}
