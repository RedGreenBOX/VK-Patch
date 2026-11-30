import Foundation

// Field identities observed in the supplied 10.0 (62209) APK. No reliance on
// obfuscated method names. Only trivial field getters are eligible.
enum VK62209Profile {
    static let fields: [String: (Patch, Set<String>)] = [
        "Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;": (.music, ["sections", "typesAllowed"]),
        "Lcom/vk/api/generated/video/dto/VideoAdsDto;": (.video, ["midrollPercents", "sections"]),
        "Lcom/vk/api/generated/video/dto/VideoVideoAdsInstreamSectionsDto;": (.video, ["preroll", "midroll", "postroll"]),
        "Lcom/vk/api/generated/video/dto/VideoVideoAdsBannersDto;": (.video, ["overlay"]),
        "Lcom/vk/api/generated/video/dto/VideoVideoAdsSportSectionsDto;": (.videoSportAds, ["overlay"])
    ]
    static func instructions(_ body: [String]) -> [String] {
        return body.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter {
            !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix(".locals ") && !$0.hasPrefix(".registers ") && !$0.hasPrefix(".line ") && !$0.hasPrefix(".prologue")
        }
    }
    static func matchGetter(cls: String, signature: String, body: [String]) -> Patch? {
        guard signature.hasSuffix("()Ljava/util/List;"), let (patch, names) = fields[cls] else { return nil }
        let lines = instructions(body)
        guard lines.count == 2 else { return nil }
        let operands = lines[0].replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).map(String.init)
        guard operands.count == 4, operands[0] == "iget-object", operands[2] == "p0", lines[1] == "return-object " + operands[1] else { return nil }
        guard names.contains(where: { operands[3] == cls + "->" + $0 + ":Ljava/util/List;" }) else { return nil }
        return patch
    }
}
