import Foundation

/// SBA analytics storage and sender from classes8.dex of VK 62209.
/// The existing result-processing code deletes consumed rows and resets retry
/// state. No network response is created, sent, intercepted or modified.
enum SequenceTelemetryProfile {
    static let database = "Lxsna/cqp;"
    static let sender = "Lcom/vk/stat/sba/internal/sender/a;"
    static let result = "Lcom/vk/stat/sba/internal/sender/c;"
    static let emptyResult = "Lcom/vk/stat/sba/internal/sender/c$b;"
    static let consumedResult = "Lcom/vk/stat/sba/internal/sender/c$c;"
    static let queueCalls = [
        "Ljava/util/ArrayList;->isEmpty()Z",
        "Landroid/database/sqlite/SQLiteOpenHelper;->getWritableDatabase()Landroid/database/sqlite/SQLiteDatabase;",
        "Landroid/database/sqlite/SQLiteDatabase;->compileStatement(Ljava/lang/String;)Landroid/database/sqlite/SQLiteStatement;",
        "Landroid/database/sqlite/SQLiteStatement;->executeInsert()J",
        "Landroid/database/sqlite/SQLiteDatabase;->setTransactionSuccessful()V",
        "Landroid/database/sqlite/SQLiteDatabase;->endTransaction()V"
    ]
    static let senderCalls = [
        "Ljava/util/ArrayList;->isEmpty()Z",
        sender + "->a(Ljava/lang/String;Ljava/util/ArrayList;)Ljava/lang/String;",
        "Lokhttp3/p$a;->f(Ljava/lang/String;Lokhttp3/t;)V",
        "Lokhttp3/d;->execute()Lokhttp3/u;",
        "Lokhttp3/u;->o()Z",
        consumedResult + "-><init>(Ljava/util/ArrayList;)V",
        "Lokhttp3/u;->close()V"
    ]
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .sequenceTelemetry, owner: database, signature: "c(Ljava/util/ArrayList;)V", action: .sequenceQueue),
        .init(patch: .sequenceTelemetry, owner: sender, signature: "c(Ljava/util/ArrayList;)" + result, action: .sequenceSender)
    ]

    private static func calls(_ instructions: [String]) -> Set<String> {
        Set(instructions.compactMap { line -> String? in
            guard line.hasPrefix("invoke-"), let range = line.range(of: "}, ") else { return nil }
            return String(line[range.upperBound...])
        })
    }
    private static func hasString(_ instructions: [String], _ prefix: String) -> Bool {
        instructions.contains { line in
            guard line.hasPrefix("const-string "), line.contains(", \"") else { return false }
            return line.components(separatedBy: ", \"").dropFirst().joined(separator: ", \"").hasPrefix(prefix)
        } || instructions.contains { line in
            guard line.hasPrefix("const-string/jumbo "), line.contains(", \"") else { return false }
            return line.components(separatedBy: ", \"").dropFirst().joined(separator: ", \"").hasPrefix(prefix)
        }
    }

    static func replacement(rule: PrivacyProfile.Rule, code: [String]) -> [String]? {
        let references = calls(code)
        switch rule.action {
        case .sequenceQueue:
            guard rule.owner == database, Set(queueCalls).isSubset(of: references),
                  hasString(code, "INSERT INTO events("),
                  hasString(code, "UPDATE sequence SET sequence_number = ? WHERE sequence_id = ?"),
                  hasString(code, "Sequence analytics\"") else { return nil }
            return ["    .locals 0", "    return-void"]
        case .sequenceSender:
            guard rule.owner == sender, Set(senderCalls).isSubset(of: references),
                  hasString(code, "POST\""),
                  code.contains(where: { $0.hasPrefix("sget-object ") && $0.hasSuffix(", " + emptyResult + "->a:" + emptyResult) }) else { return nil }
            // Reuse only the two result types already constructed in this
            // method. The caller handles the list locally and deletes exactly
            // those sequence rows; no request, response or server ack occurs.
            return [
                "    .locals 1",
                "    invoke-virtual {p1}, Ljava/util/ArrayList;->isEmpty()Z",
                "    move-result v0",
                "    if-eqz v0, :vkpatch_discard_sba",
                "    sget-object v0, \(emptyResult)->a:\(emptyResult)",
                "    return-object v0",
                "    :vkpatch_discard_sba",
                "    new-instance v0, \(consumedResult)",
                "    invoke-direct {v0, p1}, \(consumedResult)-><init>(Ljava/util/ArrayList;)V",
                "    return-object v0"
            ]
        default:
            return nil
        }
    }
}
