import Foundation

/// Dedicated main-page feed ad wrapper, not the shared coroutine class.
/// The caller accepts a locally empty list and has a no-ad path.
enum YandexFeedBulkAdsProfile {
    static let owner = "Lgqr;"
    static let signature = "c(Ljava/lang/String;ILm6a;)Ljava/lang/Object;"
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .yandexFeedBulkAds, owner: owner, signature: signature, action: .yandexFeedBulkAds)
    ]

    // Extract the opcode and its exact referenced symbol from the original
    // 72-code-unit wrapper. Register spellings and labels may vary in smali.
    private static let fingerprint: [String] = [
        "instance-of Lfqr;", "if-eqz", "move-object", "check-cast Lfqr;",
        "iget Lfqr;->c:I", "const/high16", "and-int", "if-eqz", "sub-int/2addr",
        "iput Lfqr;->c:I", "goto", "new-instance Lfqr;",
        "invoke-direct Lfqr;-><init>(Lgqr;Lm6a;)V",
        "iget-object Lfqr;->a:Ljava/lang/Object;", "sget-object Lsea;->a:Lsea;",
        "iget Lfqr;->c:I", "const/4", "const/4", "if-eqz", "if-ne",
        "invoke-static Lu8w;->w(Ljava/lang/Object;)V", "goto",
        "const-string call to 'resume' before 'invoke' with coroutine",
        "invoke-static Llbd0;->h(Ljava/lang/String;)V", "return-object",
        "invoke-static Lu8w;->w(Ljava/lang/Object;)V",
        "sget-object Lqid;->a:Lqid;", "sget-object Lukp;->a:Lmkp;", "new-instance Lejc;",
        "invoke-direct Lejc;-><init>(Lgqr;Ljava/lang/String;ILj6a;)V",
        "iput Lfqr;->c:I",
        "invoke-static Lo6a;->A0(Lkotlin/coroutines/CoroutineContext;Lkotlin/jvm/functions/Function2;Lj6a;)Ljava/lang/Object;",
        "move-result-object", "if-ne", "return-object", "check-cast Lhkz;",
        "iget-object Lhkz;->a:Ljava/lang/Object;", "return-object"
    ]

    static func replacement(registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [".locals 5", ".registers 9"].contains(reg),
              YandexCollectionStructure.matches(code, method: .feed) else { return nil }
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: {
            $0.hasPrefix(".catch") || $0.hasPrefix("monitor-") || $0.hasPrefix(".packed-switch") ||
            $0.hasPrefix(".sparse-switch") || $0.hasPrefix(".array-data")
        }) else { return nil }
        let instructions = lines.filter {
            !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix(":") && !$0.hasPrefix(".")
        }
        let actual: [String] = instructions.map { line in
            let mnemonic = String(line.prefix(while: { !$0.isWhitespace }))
            let opcode: String
            if ["goto/16", "goto/32"].contains(mnemonic) { opcode = "goto" }
            else if mnemonic == "const-string/jumbo" { opcode = "const-string" }
            else if mnemonic.hasSuffix("/range") { opcode = String(mnemonic.dropLast(6)) }
            else { opcode = mnemonic }
            if opcode == "const-string",
               let quote = line.firstIndex(of: "\""), line.hasSuffix("\"") {
                return opcode + " " + String(line[line.index(after: quote)..<line.index(before: line.endIndex)])
            }
            if opcode.hasPrefix("invoke-"), let sep = line.range(of: "}, ") {
                return opcode + " " + String(line[sep.upperBound...])
            }
            if ["instance-of", "check-cast", "new-instance", "iget", "iput", "iget-object", "sget-object"].contains(opcode),
               let sep = line.range(of: ", ", options: .backwards) {
                return opcode + " " + String(line[sep.upperBound...])
            }
            return opcode
        }
        guard actual == fingerprint else { return nil }
        return [
            "    invoke-static {}, Ljava/util/Collections;->emptyList()Ljava/util/List;",
            "    move-result-object v0",
            "    return-object v0"
        ]
    }
}
