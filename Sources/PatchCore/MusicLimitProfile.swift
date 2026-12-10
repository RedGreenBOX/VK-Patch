import Foundation

/// VK 62209, classes12.dex: use the existing disabled-config branch.
/// Does not change the subscription expiry check or account entitlements.
/// The value -1 is observed in this branch, not assumed to mean unlimited playback.
enum MusicLimitProfile {
    static let owner = "Lxsna/dq61;"
    static let alternateOwner = "Lxsna/r971;"
    static let newestOwner = "Lxsna/lw61;"
    static let currentOwner = "Lxsna/n971;"
    static let owners = [owner, alternateOwner, newestOwner, currentOwner]
    static let signature = "j(Lorg/json/JSONObject;)V"
    static let ruleID = owner + "->" + signature + "#audio_background_limit"
    static func transform(cls: String, signature: String, modifiers: [String], body: [String]) -> [String]? {
        guard owners.contains(cls), signature == self.signature,
              !modifiers.contains("static"), !modifiers.contains("abstract"),
              !modifiers.contains("native"), !modifiers.contains("synchronized"),
              !modifiers.contains("declared-synchronized"),
              body.contains(where: { [".locals 22", ".registers 24"].contains($0.trimmingCharacters(in: .whitespacesAndNewlines)) }) else { return nil }

        // Keep original text and labels. Normalise only whitespace for matching.
        let lines = body.enumerated().compactMap { index, line -> (Int, String)? in
            let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, !text.hasPrefix("#"), !text.hasPrefix(".line "),
                  !text.hasPrefix(".prologue"), !text.hasPrefix(".local "),
                  !text.hasPrefix(".end local "), !text.hasPrefix(".restart local ") else { return nil }
            return (index, text.split(whereSeparator: \.isWhitespace).joined(separator: " "))
        }
        let marker = #"const-string v14, "audio_background_limit""#
        let boolCall = "invoke-virtual {v8, v10, v12}, Lorg/json/JSONObject;->optBoolean(Ljava/lang/String;Z)Z"
        let intCall = "invoke-virtual {v8, v11, v12}, Lorg/json/JSONObject;->optInt(Ljava/lang/String;I)I"
        let setting: String
        let store: String
        switch cls {
        case owner:
            setting = "sget-object v9, Lxsna/dq61;->S:Lxsna/nax;"
            store = "invoke-virtual {v0, v9, v8}, Lxsna/ton;->f(Lxsna/gax;Ljava/lang/Object;)V"
        case alternateOwner:
            setting = "sget-object v9, Lxsna/r971;->S:Lxsna/efx;"
            store = "invoke-virtual {v0, v9, v8}, Lxsna/wun;->f(Lxsna/xex;Ljava/lang/Object;)V"
        case newestOwner:
            setting = "sget-object v9, Lxsna/lw61;->S:Lxsna/gbx;"
            store = "invoke-virtual {v0, v9, v8}, Lxsna/gqn;->f(Lxsna/zax;Ljava/lang/Object;)V"
        case currentOwner:
            setting = "sget-object v9, Lxsna/n971;->S:Lxsna/jfx;"
            store = "invoke-virtual {v0, v9, v8}, Lxsna/utn;->f(Lxsna/cfx;Ljava/lang/Object;)V"
        default: return nil
        }
        let box = "invoke-static {v8}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;"
        var matches: [(Int, String)] = []
        for i in lines.indices where lines[i].1 == boolCall {
            guard i + 12 < lines.count, i >= 1 else { continue }
            let before = lines[max(0, i - 12)..<i]
            guard before.contains(where: { $0.1 == marker }),
                  before.contains(where: { $0.1 == "invoke-virtual {v9, v14}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z" }),
                  lines[i + 1].1 == "move-result v9",
                  lines[i + 2].1.hasPrefix("if-eqz v9, "),
                  lines[i + 3].1 == intCall,
                  lines[i + 4].1 == "move-result v8",
                  ["goto ", "goto/16 ", "goto/32 "].contains(where: { lines[i + 5].1.hasPrefix($0) }),
                  lines[i + 7].1 == "const/4 v8, -0x1",
                  lines[i + 9].1 == setting,
                  lines[i + 10].1 == box,
                  lines[i + 11].1 == "move-result-object v8",
                  lines[i + 12].1 == store else { continue }
            let branch = String(lines[i + 2].1.dropFirst("if-eqz v9, ".count))
            let join = lines[i + 5].1.split(separator: " ").last.map(String.init) ?? ""
            guard branch.hasPrefix(":"), join.hasPrefix(":"), branch != join,
                  lines[i + 6].1 == branch, lines[i + 8].1 == join,
                  lines.filter({ $0.1 == branch }).count == 1,
                  lines.filter({ $0.1 == join }).count == 1 else { continue }
            matches.append((lines[i + 2].0, branch))
        }
        guard matches.count == 1, let match = matches.first else { return nil }
        var updated = body
        updated[match.0] = "    goto/16 " + match.1
        return updated
    }
}
