import Foundation

/// Two dedicated Alice ad controllers from classes7.dex, 1928364978.
/// Retain the original empty-ad-ID path rather than altering the SDK.
enum YandexAliceAdsProfile {
    static let pinned = "Lmyv;"
    static let dialog = "Lz7d;"
    static let blank = "Lkotlin/text/StringsKt;->X(Ljava/lang/CharSequence;)Z"
    static let load = "Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;->loadAd(Lcom/yandex/mobile/ads/common/AdRequest;Lcom/yandex/mobile/ads/nativeads/NativeAdLoadListener;)V"
    static let loaderInit = "Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;-><init>(Landroid/content/Context;)V"
    static let getValue = "Lu9o;->getValue()Ljava/lang/Object;"
    static let visibility = "Landroid/view/View;->setVisibility(I)V"
    static let notify = "Lcxo;->n(Ljava/lang/Object;)V"
    static let request = "Li30;->a(Ljava/lang/String;)Lcom/yandex/mobile/ads/common/AdRequest;"
    static let reset = "Lz30;->k()V"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexAliceAds, owner: pinned, signature: "a(Ljava/lang/String;)V", action: .yandexAliceAds),
        .init(patch: .yandexAliceAds, owner: dialog, signature: "E(Lx7d;)V", action: .yandexAliceAds)
    ]
    private static let commonCalls = ["Landroid/view/View;->getContext()Landroid/content/Context;",
        loaderInit, request, "Ljava/lang/Object;-><init>()V", "Loag0;->l(Ljava/lang/Object;)Lez70;", "Lapr;->a()V", load]

    static func transform(owner: String, signature: String, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [".locals 4", ".registers 6"].contains(reg) else { return nil }
        if owner == pinned && signature == "a(Ljava/lang/String;)V" {
            guard YandexCollectionStructure.matches(code, method: .pinned) else { return nil }
        } else if owner == dialog && signature == "E(Lx7d;)V" {
            guard YandexCollectionStructure.matches(code, method: .dialog) else { return nil }
        } else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: { $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") ||
            $0.hasPrefix(".packed-switch") || $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data") }) else { return nil }
        let ix = lines.indices.filter { !lines[$0].isEmpty && !lines[$0].hasPrefix("#") &&
            !lines[$0].hasPrefix(".") && !lines[$0].hasPrefix(":") }
        let ins = ix.map { lines[$0].replacingOccurrences(of: #"\bp0\b"#, with: "v4", options: .regularExpression)
            .replacingOccurrences(of: #"\bp1\b"#, with: "v5", options: .regularExpression) }
        let calls = ins.filter { $0.hasPrefix("invoke-") }.compactMap { line -> String? in
            guard let separator = line.range(of: "}, ") else { return nil }
            return String(line[separator.upperBound...])
        }
        let expected: [String]
        if owner == pinned && signature == "a(Ljava/lang/String;)V" {
            expected = [getValue, visibility, notify, blank, getValue, visibility, notify] + commonCalls + [getValue, reset]
        } else if owner == dialog && signature == "E(Lx7d;)V" {
            expected = [blank] + commonCalls + [reset, reset]
        } else { return nil }
        guard calls == expected, ins.filter({ $0.hasPrefix("invoke-") }).count == calls.count,
              ins.last == "return-void",
              let check = ins.firstIndex(of: "invoke-static {v5}, " + blank) else { return nil }
        func target(_ line: String, prefix: String) -> Int? {
            guard line.hasPrefix(prefix) else { return nil }
            let label = String(line.dropFirst(prefix.count))
            guard label.hasPrefix(":") else { return nil }
            let matches = lines.indices.filter { lines[$0] == label }
            guard matches.count == 1, let pos = matches.first else { return nil }
            return ix.firstIndex(where: { $0 > pos })
        }
        let branch: Int
        if owner == pinned {
            guard check + 4 < ins.count, ins[check+1] == "move-result v2",
                  ins[check+2] == "const/4 v3, 0x1",
                  let adPath = target(ins[check+3], prefix: "if-eqz v2, "),
                  adPath > check + 4, adPath + 1 < ins.count,
                  ins[adPath] == "iput-boolean v3, v4, " + pinned + "->l:Z",
                  ins[adPath+1] == "new-instance v1, Lcom/yandex/mobile/ads/nativeads/NativeAdLoader;",
                  ins[check+4] == "iget-boolean v5, v4, " + pinned + "->l:Z",
                  ins[(check+4)..<adPath].contains("return-void"),
                  ins[(check+4)..<adPath].contains("iput-boolean v3, v4, " + pinned + "->m:Z"),
                  ins[(check+4)..<adPath].contains(where: { $0.hasSuffix("}, " + visibility) }) else { return nil }
            branch = check + 3
        } else {
            guard check + 4 < ins.count, ins[check+1] == "move-result v1",
                  let adPath = target(ins[check+2], prefix: "if-eqz v1, "),
                  adPath == check+4,
                  ins[adPath] == "iget-object v1, v0, Lz30;->r:Lcom/yandex/mobile/ads/nativeads/NativeAd;",
                  let noAd = target(ins[check+3], prefix: "goto "), noAd == ins.count-2,
                  ins[noAd] == "invoke-virtual {v0}, " + reset else { return nil }
            branch = check + 2
        }
        // No incoming label between the predicate producer and its consumer.
        guard !lines[(ix[check]+1)..<ix[branch]].contains(where: { $0.hasPrefix(":") }) else { return nil }
        var result = code
        result[ix[branch]] = "    nop"
        return result
    }
}
