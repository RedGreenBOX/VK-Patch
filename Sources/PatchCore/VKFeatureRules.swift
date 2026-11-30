import Foundation

enum VKFeatureRules {
    struct MarusiaList: Sendable {
        let owner: String
        let constructor: String
        let register: String
        let field: String

        var id: String { owner + "->" + field }
        var assignment: String { "iput-object " + register + ", p0, " + id + ":Ljava/util/List;" }
    }

    private static let marusiaDTO = "Lcom/vk/api/generated/marusia/dto/"
    static let marusiaLists = [
        MarusiaList(owner: marusiaDTO + "MarusiaGetDaySkillWidgetResponseDto;",
                    constructor: "<init>(" + marusiaDTO + "MarusiaWidgetHeaderDto;Ljava/util/List;)V",
                    register: "p2", field: "widgets"),
        MarusiaList(owner: marusiaDTO + "MarusiaGetSuggestsResponseDto;",
                    constructor: "<init>(Ljava/util/List;)V", register: "p1", field: "items")
    ]

    static let clipsRecommendation = MarusiaList(
        owner: "Lcom/vk/api/generated/shortVideo/dto/ShortVideoRecomFeedDto;",
        constructor: "<init>(Ljava/util/List;Ljava/lang/String;)V", register: "p1", field: "items")

    static let clipsRecommendationID = clipsRecommendation.owner + "->" + clipsRecommendation.constructor

    static func transformClipsRecommendation(cls: String, signature: String, body: [String]) -> [String]? {
        let rule = clipsRecommendation
        guard cls == rule.owner, signature == rule.constructor else { return nil }
        let (code, _) = Engine.splitAnnotations(body)
        guard let code, VK62209Profile.instructions(code) == [
            "invoke-direct {p0}, Ljava/lang/Object;-><init>()V", rule.assignment,
            "iput-object p2, p0, " + rule.owner + "->pageAnchor:Ljava/lang/String;", "return-void"
        ], let index = body.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == rule.assignment }) else { return nil }
        var edited = body
        edited.insert(contentsOf: [
            "    new-instance p1, Ljava/util/ArrayList;",
            "    invoke-direct {p1}, Ljava/util/ArrayList;-><init>()V"
        ], at: index)
        return edited
    }

    static func transformMarusia(cls: String, signature: String, body: [String]) -> ([String], MarusiaList)? {
        guard let rule = marusiaLists.first(where: { $0.owner == cls && $0.constructor == signature }),
              let index = body.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == rule.assignment }) else { return nil }
        let remaining = VK62209Profile.instructions(Array(body[(index + 1)...]))
        guard remaining == ["return-void"] else { return nil }
        let (code, _) = Engine.splitAnnotations(body)
        guard let code else { return nil }
        let instructions = VK62209Profile.instructions(code)
        guard instructions.first == "invoke-direct {p0}, Ljava/lang/Object;-><init>()V",
              instructions.dropLast(2).allSatisfy({ !$0.hasPrefix(":") && !$0.hasPrefix("if-") && !$0.hasPrefix("goto") }),
              instructions.filter({ $0 == rule.assignment }).count == 1,
              !instructions.contains("invoke-static {}, Ljava/util/Collections;->emptyList()Ljava/util/List;") else { return nil }
        let indent = body[index].prefix(while: \.isWhitespace)
        var edited = body
        edited.insert(contentsOf: [
            indent + "invoke-static {}, Ljava/util/Collections;->emptyList()Ljava/util/List;",
            indent + "move-result-object " + rule.register
        ], at: index)
        return (edited, rule)
    }

    private static let channelTab = "Lcom/vk/video/channel/channelscreen/ui/entity/ChannelTabType;"
    static let channelClipsField = channelTab + "->CLIPS:" + channelTab
    static let channelClipsID = channelTab + "->CLIPS:channel-tab-list"

    static func transformChannelClips(_ body: [String]) -> [String]? {
        let ops = body.enumerated().compactMap { offset, line -> (Int, String)? in
            let text = line.trimmingCharacters(in: .whitespaces)
            return text.isEmpty || text.hasPrefix(".") || text.hasPrefix("#") ? nil : (offset, text)
        }
        let code = ops.map { $0.1 }
        func jump(_ instruction: String) -> String? {
            let words = instruction.split(separator: " ")
            guard words.count == 2, ["goto", "goto/16", "goto/32"].contains(words[0]),
                  words[1].hasPrefix(":") else { return nil }
            return String(words[1])
        }
        let fields = code.indices.filter {
            code[$0].hasPrefix("sget-object ") && code[$0].hasSuffix(", " + channelClipsField)
        }
        guard fields.count == 1, let index = fields.first, index > 0, index + 1 < code.count,
              code[index - 1].hasPrefix(":pswitch_"),
              let join = jump(code[index + 1]), let joinIndex = code.firstIndex(of: join),
              joinIndex > index, joinIndex + 3 < code.count,
              code[joinIndex + 1].hasPrefix("invoke-direct "),
              code[joinIndex + 1].hasSuffix(channelTab + ")V"),
              code[joinIndex + 2].hasPrefix("invoke-virtual "),
              code[joinIndex + 2].hasSuffix("Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z"),
              let loop = jump(code[joinIndex + 3]), let loopIndex = code.firstIndex(of: loop),
              loopIndex < index, loopIndex + 1 < code.count,
              code[loopIndex + 1].hasSuffix("Ljava/util/Iterator;->hasNext()Z"),
              code.contains(where: {
                  $0.hasPrefix("iget-object ") &&
                  $0.contains(", Lcom/vk/video/channel/channelscreen/domain/ChannelCatalogSectionDo;->") &&
                  $0.hasSuffix(":Lcom/vk/video/channel/channelscreen/domain/SectionContentType;")
              }) else { return nil }
        var result = body
        let line = ops[index + 1].0
        result[line] = body[line].prefix(while: \.isWhitespace) + "goto/32 " + loop
        return result
    }

    private static let tabbarDTO = "Lcom/vk/api/generated/tabbar/dto/"
    static let tabbarResponse = tabbarDTO + "TabbarGetResponseDto;"
    static let tabbarItem = tabbarDTO + "TabbarItemDto;"
    static let tabbarName = tabbarDTO + "TabbarItemNameDto;"
    static let clipsTabID = tabbarResponse + "->items:CLIPS"

    static func tabbarAccessor(itemSource: String, nameSource: String) -> String? {
        let returnType = "()" + tabbarName
        guard nameSource.components(separatedBy: "\n").contains(".field public static final enum CLIPS:" + tabbarName),
              nameSource.hasPrefix(".class public final enum " + tabbarName + "\n"),
              itemSource.hasPrefix(".class public final " + tabbarItem + "\n") else { return nil }
        let matches = itemSource.components(separatedBy: ".method ").dropFirst().compactMap { method -> String? in
            guard let end = method.range(of: ".end method") else { return nil }
            let lines = String(method[..<end.lowerBound]).components(separatedBy: "\n")
            guard let declaration = lines.first?.split(whereSeparator: \.isWhitespace),
                  declaration.contains("public"), !declaration.contains("static"),
                  let signature = declaration.last, signature.hasSuffix(returnType) else { return nil }
            let (code, _) = Engine.splitAnnotations(Array(lines.dropFirst()))
            guard let code else { return nil }
            let instructions = VK62209Profile.instructions(code)
            guard instructions.count == 2,
                  instructions[0].hasPrefix("iget-object "),
                  instructions[0].hasSuffix(", p0, " + tabbarItem + "->name:" + tabbarName),
                  let register = instructions[0].split(separator: " ").dropFirst().first?.dropLast(),
                  instructions[1] == "return-object " + register else { return nil }
            return String(signature)
        }
        return matches.count == 1 ? matches.first : nil
    }

    static func clipsTabFilter(owner: String, signature: String, body: [String], accessor: String) -> [String]? {
        guard owner == tabbarResponse, signature.hasSuffix("()Ljava/util/List;") else { return nil }
        let (code, annotations) = Engine.splitAnnotations(body)
        guard let code else { return nil }
        let instructions = VK62209Profile.instructions(code)
        guard instructions.count == 2,
              instructions[0].hasPrefix("iget-object "),
              instructions[0].hasSuffix(", p0, " + owner + "->items:Ljava/util/List;"),
              let register = instructions[0].split(separator: " ").dropFirst().first?.dropLast(),
              instructions[1] == "return-object " + register else { return nil }

        var replacement = ListFilterProfile.replacement(owner: owner, skipItem: [
            "    instance-of v3, v4, " + tabbarItem,
            "    if-eqz v3, :vkpatch_keep",
            "    check-cast v4, " + tabbarItem,
            "    invoke-virtual {v4}, " + tabbarItem + "->" + accessor,
            "    move-result-object v3",
            "    sget-object v0, " + tabbarName + "->CLIPS:" + tabbarName,
            "    if-eq v3, v0, :vkpatch_loop",
            "    :vkpatch_keep"
        ])
        replacement.insert(contentsOf: annotations, at: 1)
        return replacement
    }

    struct PopupRule: Sendable {
        let flag: String
        let preference: String

        var id: String { "vk-promo:" + flag }
    }

    static let rules = [
        PopupRule(flag: "VIDEO_OPEN_VK_VIDEO_POPUP", preference: "pref_key_last_open_vk_video_popup_show"),
        PopupRule(flag: "VIDEO_OPEN_STANDALONE_BOTTOMSHEET", preference: "pref_key_last_open_vk_video_at_discovery_popup_show")
    ]

    static func transformPopups(_ body: [String], rules: [PopupRule]) -> ([String], [PopupRule])? {
        let operations = body.indices.filter {
            let text = body[$0].trimmingCharacters(in: .whitespaces)
            return !text.isEmpty && !text.hasPrefix(".") && !text.hasPrefix("#")
        }
        let instructions = operations.map { body[$0].trimmingCharacters(in: .whitespaces) }
        guard instructions.count >= 4 else { return nil }

        var edited = body
        var hits: [PopupRule] = []
        let videoFeatures = "Lcom/vk/toggle/features/VideoFeatures;"
        for rule in rules {
            guard instructions.contains(where: {
                ($0.hasPrefix("const-string ") || $0.hasPrefix("const-string/jumbo ")) &&
                $0.hasSuffix(", \"" + rule.preference + "\"")
            }) else { continue }
            let matches = instructions.indices.dropLast(3).compactMap { index -> (Int, String)? in
                let field = instructions[index]
                let invoke = instructions[index + 1]
                let result = instructions[index + 2]
                let branch = instructions[index + 3]
                guard field.hasPrefix("sget-object "), field.hasSuffix(", " + videoFeatures + "->" + rule.flag + ":" + videoFeatures),
                      let register = field.split(separator: " ").dropFirst().first?.dropLast(),
                      invoke.hasPrefix("invoke-virtual "),
                      invoke.contains(", " + register + "}, Lcom/vk/toggle/internal/ToggleManager;->"),
                      invoke.hasSuffix("(Lcom/vk/toggle/b$a;)Z"),
                      result.hasPrefix("move-result "),
                      branch.hasPrefix("if-eqz " + result.dropFirst("move-result ".count) + ", :"),
                      let label = branch.split(separator: " ").last,
                      instructions.contains(String(label)) else { return nil }
                return (operations[index + 3], String(label))
            }
            guard matches.count == 1, let (index, label) = matches.first else { continue }
            let indentation = body[index].prefix(while: \.isWhitespace)
            edited[index] = indentation + "goto/32 " + label
            hits.append(rule)
        }
        return hits.isEmpty ? nil : (edited, hits)
    }
}
