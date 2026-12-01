import XCTest
@testable import PatchCore

final class VKDesignTests: XCTestCase {
    private func constructor(_ owner: String, signature: String, types: [String]) -> String {
        ([".class public final " + owner, ".super Ljava/lang/Object;",
          ".method public constructor " + signature, "    .locals 0"] +
         VKDesignProfile.constructorInstructions(owner: owner, types: types).map { "    " + $0 } +
         [".end method", ""]).joined(separator: "\n")
    }

    func testGlobalConfigModes() {
        let input = constructor(VKDesignProfile.config, signature: VKDesignProfile.configSignature, types: VKDesignProfile.configTypes)
        for (patch, value) in [(Patch.vkOldDesign, "0x0"), (.vkNewDesign, "0x1")] {
            let (output, hits) = Engine.transformSmali(input, selected: [patch], file: "x", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            XCTAssertTrue(output.contains("const/4 p2, " + value))
            XCTAssertTrue(output.contains("const/4 p6, 0x0"))
            XCTAssertTrue(output.contains("const/4 p10, " + value))
            XCTAssertTrue(output.contains("const/4 p11, 0x0"))
            XCTAssertEqual(output.contains("->ALL:"), patch == .vkNewDesign)
            XCTAssertEqual(output.contains("Collections;->emptyList"), patch == .vkOldDesign)
            XCTAssertEqual(Engine.transformSmali(output, selected: [patch], file: "x", structuralOnly: true).1, [])
        }
        XCTAssertEqual(Engine.transformSmali(input, selected: [.vkOldDesign, .vkNewDesign], file: "x", structuralOnly: true).0, input)
        XCTAssertFalse(ApplicationProfile.vk.allCompatibleSelection.contains(.vkOldDesign))
        XCTAssertFalse(ApplicationProfile.vk.allCompatibleSelection.contains(.vkNewDesign))
        XCTAssertFalse(ApplicationProfile.video.patches.contains(.vkOldDesign))
        let incompatible = input.replacingOccurrences(of: "->j:Z", with: "->different:Z")
        XCTAssertEqual(Engine.transformSmali(incompatible, selected: [.vkNewDesign], file: "x", structuralOnly: true).0, incompatible)
    }

    func testGlobalThemeStateModes() {
        let input = constructor(VKDesignProfile.state, signature: VKDesignProfile.stateSignature, types: VKDesignProfile.stateTypes)
        for (patch, value) in [(Patch.vkOldDesign, "0x0"), (.vkNewDesign, "0x1")] {
            let (output, hits) = Engine.transformSmali(input, selected: [patch], file: "x", structuralOnly: true)
            XCTAssertEqual(hits.count, 1)
            for register in ["p1", "p2", "p3"] { XCTAssertTrue(output.contains("const/4 " + register + ", " + value)) }
            XCTAssertTrue(output.contains("const/4 p8, 0x0"))
            XCTAssertEqual(output.contains("Collections;->emptySet"), patch == .vkOldDesign)
            XCTAssertEqual(Engine.transformSmali(output, selected: [patch], file: "x", structuralOnly: true).1, [])
        }
    }

    func testCentralSelectionMatchesObservedCalls() {
        let owner = VKDesignProfile.selector
        let config = VKDesignProfile.config
        let global = [
            ".locals 3", "invoke-static {}, " + owner + "->h()Z", "move-result v0",
            "const/4 v1, 0x0", "if-nez v0, :supported", "return v1", ":supported",
            "sget-object v0, " + owner + "->a:" + owner,
            "invoke-virtual {v0}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
            "invoke-static {v1}, " + owner + "->d(Z)Lcom/vk/toggle/b$d;",
            "move-result-object v0", "sget v1, Lcom/vk/core/apps/BuildInfo;->g:I",
            "invoke-static {}, " + owner + "->h()Z", "move-result v2",
            "invoke-static {v0, v1, v2}, " + owner + "->" + VKDesignProfile.selectionSignature,
            "move-result v0", "return v0"
        ]
        let local = [
            ".locals 1", "invoke-static {p0, p1, p2}, " + owner + "->f(Lcom/vk/toggle/b$d;IZ)Z",
            "move-result p2", "if-nez p2, :enabled", "goto :end", ":enabled",
            "sget-object p2, " + owner + "->a:" + owner,
            "invoke-virtual {p2}, Ljava/lang/Object;->getClass()Ljava/lang/Class;",
            "invoke-static {p0, p1}, " + owner + "->l(Lcom/vk/toggle/b$d;I)" + config,
            "move-result-object p0", "iget-boolean p1, p0, " + config + "->j:Z",
            "const/4 p2, 0x1", "if-eqz p1, :forced", "goto :end", ":forced",
            "const-string/jumbo p1, \"vk_theme_helper\"", "const-string/jumbo v0, \"lego_enabled_by_user\"",
            "invoke-static {p1, v0, p2}, Lcom/vk/core/preference/Preference;->d(Ljava/lang/String;Ljava/lang/String;Z)Z",
            "move-result p1", "if-nez p1, :end",
            "iget-boolean p0, p0, " + config + "->k:Z", "if-eqz p0, :end",
            "invoke-static {}, Lxsna/yyh0;->n()Z", "move-result p0", ":end", "return p2"
        ]
        for (signature, body) in [(VKDesignProfile.globalSignature, global), (VKDesignProfile.selectionSignature, local)] {
            for (patch, value) in [(Patch.vkOldDesign, "0x0"), (.vkNewDesign, "0x1")] {
                let output = VKDesignProfile.transform(cls: owner, signature: signature, modifiers: ["public", "static"], body: body, patch: patch)
                XCTAssertEqual(output, ["    .locals 1", "    const/4 v0, " + value, "    return v0"])
                XCTAssertNil(VKDesignProfile.transform(cls: owner, signature: signature, modifiers: ["public"], body: body, patch: patch))
                let changed = body.map { $0.replacingOccurrences(of: owner + "->", with: "Lxsna/other;->") }
                XCTAssertNil(VKDesignProfile.transform(cls: owner, signature: signature, modifiers: ["public", "static"], body: changed, patch: patch))
            }
        }
    }

    func testStrictDesignRequiresAllGlobalSites() {
        for patch in [Patch.vkOldDesign, .vkNewDesign] {
            let hits = VKDesignProfile.sites.map { Hit(patch: patch, file: "x", target: $0, ruleID: VKDesignProfile.id(patch, $0)) }
            XCTAssertEqual(hits.count, 4)
            XCTAssertTrue(CompatibilityCatalog.assess(selected: [patch], hits: hits, candidates: [], profile: .vk)[0].ready)
            XCTAssertFalse(CompatibilityCatalog.assess(selected: [patch], hits: Array(hits.dropLast()), candidates: [], profile: .vk)[0].ready)
        }
    }
    func testContactAliasesKeepExactEventMarkers() {
        let source = [".class public final Lxsna/lpn;", ".super Ljava/lang/Object;",
            ".method public static a()V", "    .locals 11",
            "    invoke-direct {v0, v1}, Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalClick;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCallsStat$TypeVoipSyncContactsModalClick$EventType;)V",
            "    invoke-direct {v0, v1, v2}, Lxsna/wkf;-><init>(Lcom/vk/stat/scheme/MobileOfficialAppsCoreNavStat$EventScreen;Lcom/vk/stat/scheme/SchemeStat$TypeClick;)V",
            "    invoke-static {}, Lxsna/qu7;->n()Lxsna/a6z0;",
            "    return-void", ".end method", ""].joined(separator: "\n")
        let (_, hits) = Engine.transformSmali(source, selected: [.contactStats], file: "x", structuralOnly: true)
        XCTAssertEqual(hits.map(\.ruleID), ["Lxsna/ojn;->a()V"])
        let wrong = source.replacingOccurrences(of: "Lxsna/wkf;", with: "Lxsna/unknown;")
        XCTAssertEqual(Engine.transformSmali(wrong, selected: [.contactStats], file: "x", structuralOnly: true).0, wrong)
    }

    func testAliasesRetainCatalogIdentity() {
        for (alternative, original) in VK62293Aliases.canonical {
            XCTAssertEqual(PrivacyProfile.resolve(alternative)?.id, original)
            XCTAssertNotNil(PrivacyProfile.byID[original])
        }
    }
}
