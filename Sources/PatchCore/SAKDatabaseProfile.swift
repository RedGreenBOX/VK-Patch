import Foundation

/// Verified in classes15.dex of VK 62209. Only the dedicated analytics tables
/// are affected. Other tables fall through to the unmodified method body.
enum SAKDatabaseProfile {
    static let database = "Lxsna/fqp;"
    static let batch = "Lxsna/fkz0;"
    static let tables = [
        "stat_product", "stat_product_important", "stat_benchmark",
        "stat_benchmark_important", "stat_product_state", "stat_benchmark_state"
    ]
    static let writerCalls = [
        "Landroid/database/sqlite/SQLiteOpenHelper;->getWritableDatabase()Landroid/database/sqlite/SQLiteDatabase;",
        "Landroid/database/sqlite/SQLiteDatabase;->compileStatement(Ljava/lang/String;)Landroid/database/sqlite/SQLiteStatement;",
        "Landroid/database/sqlite/SQLiteProgram;->bindString(ILjava/lang/String;)V",
        "Landroid/database/sqlite/SQLiteProgram;->bindLong(IJ)V",
        "Landroid/database/sqlite/SQLiteStatement;->executeInsert()J",
        "Ljava/io/Closeable;->close()V"
    ]
    static let emptyConstructor = batch + "-><init>(ILjava/util/ArrayList;Ljava/util/ArrayList;)V"
    static let readerCalls = [
        "Landroid/database/sqlite/SQLiteOpenHelper;->getReadableDatabase()Landroid/database/sqlite/SQLiteDatabase;",
        "Landroid/database/sqlite/SQLiteDatabase;->rawQuery(Ljava/lang/String;[Ljava/lang/String;)Landroid/database/Cursor;",
        "Landroid/database/Cursor;->moveToFirst()Z",
        "Landroid/database/Cursor;->getColumnIndexOrThrow(Ljava/lang/String;)I",
        "Landroid/database/Cursor;->close()V",
        database + "->m(Ljava/util/LinkedHashMap;)Ljava/util/LinkedHashMap;",
        emptyConstructor,
        batch + "-><init>(Ljava/util/LinkedHashMap;Ljava/util/List;Ljava/util/ArrayList;Z)V"
    ]
    static let writeLiterals = ["INSERT INTO ", " (data, version_tag, platform, user_id) VALUES (?, ?, ?, ?)"]
    static let readLiterals = ["SELECT * FROM ", " WHERE platform = '", "data", "id", "version_tag"]
    static let rules: [PrivacyProfile.Rule] = [
        .init(patch: .sakDatabasePrivacy, owner: database,
              signature: "n(Ljava/lang/String;Lxsna/fwv;Lcom/vk/dto/common/id/UserId;)Z", action: .sakWrite),
        .init(patch: .sakDatabasePrivacy, owner: database,
              signature: "c(Ljava/lang/String;Lxsna/yim0;)" + batch, action: .sakRead)
    ]
    private static func refs(_ code: [String]) -> Set<String> {
        Set(code.compactMap { line in
            guard line.hasPrefix("invoke-"), let range = line.range(of: "}, ") else { return nil }
            return String(line[range.upperBound...])
        })
    }
    private static func containsLiteral(_ code: [String], _ value: String) -> Bool {
        code.contains { line in
            (line.hasPrefix("const-string ") || line.hasPrefix("const-string/jumbo ")) &&
                (line.hasSuffix(", \"" + value + "\"") ||
                 line.hasSuffix(", \"" + value.replacingOccurrences(of: "'", with: "\\'") + "\""))
        }
    }
    static func prefix(rule: PrivacyProfile.Rule, registers: String, code: [String], actualOwner: String? = nil) -> [String]? {
        guard rule.owner == database, !code.contains(where: { $0.contains("vkpatch_sak_privacy_") }) else { return nil }
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let references = refs(code)
        let actual = actualOwner ?? rule.owner
        let actualBatch: String
        let mapMethod: String
        switch actual {
        case "Lxsna/osp;": (actualBatch, mapMethod) = ("Lxsna/gzz0;", "n")
        case "Lxsna/stp;": (actualBatch, mapMethod) = ("Lxsna/szz0;", "n")
        case "Lxsna/lrp;": (actualBatch, mapMethod) = ("Lxsna/pqz0;", "m")
        case database: (actualBatch, mapMethod) = (batch, "m")
        default: return nil
        }
        let actualEmpty = actualBatch + "-><init>(ILjava/util/ArrayList;Ljava/util/ArrayList;)V"
        let actualReaderCalls = readerCalls.map { reference in
            reference.replacingOccurrences(of: database + "->m(", with: actual + "->" + mapMethod + "(")
                .replacingOccurrences(of: batch, with: actualBatch)
        }
        let blocked: [String]
        switch rule.action {
        case .sakWrite:
            guard rule.signature == rules[0].signature,
                  [".locals 5", ".registers 9"].contains(reg),
                  Set(writerCalls).isSubset(of: references),
                  writeLiterals.allSatisfy({ containsLiteral(code, $0) }),
                  code.contains(where: { $0.hasPrefix("return ") }) else { return nil }
            // A discarded event is not a successful database insert.
            blocked = ["    const/4 v0, 0x0", "    return v0"]
        case .sakRead:
            guard rule.signature == rules[1].signature,
                  [".locals 17", ".registers 20"].contains(reg),
                  Set(actualReaderCalls).isSubset(of: references),
                  readLiterals.allSatisfy({ containsLiteral(code, $0) }),
                  code.contains(where: { $0.hasPrefix("return-object ") }) else { return nil }
            // The original no-row path uses this constructor with mask 15
            // and null arguments. The resulting batch has an empty event map.
            blocked = [
                "    new-instance v0, \(actualBatch)",
                "    const/16 v1, 0xf",
                "    const/4 v2, 0x0",
                "    invoke-direct {v0, v1, v2, v2}, \(actualEmpty)",
                "    return-object v0"
            ]
        default: return nil
        }
        // Existing local registers v0-v2 are unused on method entry.
        // /from16 permits p1 above v15 in the 20-register reader.
        var result = ["    move-object/from16 v1, p1"]
        for table in tables {
            result += [
                "    const-string v0, \"\(table)\"",
                "    invoke-virtual {v0, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z",
                "    move-result v2",
                "    if-nez v2, :vkpatch_sak_privacy_block"
            ]
        }
        result += ["    goto/16 :vkpatch_sak_privacy_continue", "    :vkpatch_sak_privacy_block"]
        result += blocked
        result += ["    :vkpatch_sak_privacy_continue"]
        return result
    }
}
