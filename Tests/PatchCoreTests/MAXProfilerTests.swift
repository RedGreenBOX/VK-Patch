import XCTest
@testable import PatchCore

final class MAXProfilerTests: XCTestCase {
    // Synthetic structural fixture: the same ordered calls and null branch
    // as the original DEX, not a standalone executable Smali class.
    func fixture() -> [String] {
        let owner = MAX6936Profile.profilerOwner
        let calls = MAX6936Profile.profilerInvokes
        var body = ["const-string v3, \"tracer_sample_file_path\"",
                    "const-string v3, \"tracer_sample_file_size\"",
                    "const-string v3, \"tracer_sample_file_name\"",
                    "const-string v4, \"tracer_version_code\""]
        body += calls.prefix(17).map { "invoke-virtual {v1}, " + $0 }
        body += [":try_start_0", MAX6936Profile.profilerPrepare, "move-result-object v0",
                 "if-eqz v0, :cond_end", MAX6936Profile.profilerSend,
                 ":try_end_0", ".catchall {:try_start_0 .. :try_end_0} :catch_0",
                 "goto :cond_end", ":catch_0", "move-exception v0"]
        body += calls[19...20].map { "invoke-virtual {v0}, " + $0 }
        body += [":cond_end", "new-instance v7, Lska;", "invoke-direct {v7}, Lska;-><init>()V", "return-object v7"]
        XCTAssertTrue(body.contains { $0.contains(owner + "->f(") })
        return body
    }

    func testOnlyPreparationAndResultAreReplaced() throws {
        let body = fixture()
        let i = try XCTUnwrap(body.firstIndex(of: MAX6936Profile.profilerPrepare))
        var expected = body
        expected[i] = "    const/4 v0, 0x0"
        expected[i+1] = "    nop"
        let output = try XCTUnwrap(MAX6936Profile.profilerBody(registers: ".locals 7", code: body))
        XCTAssertEqual(output, expected)
        XCTAssertNil(MAX6936Profile.profilerBody(registers: ".locals 7", code: output))
        XCTAssertNil(MAX6936Profile.profilerBody(registers: ".locals 6", code: body))
        let aliases = body.map { $0.replacingOccurrences(of: "v7", with: "p0") }
        XCTAssertNotNil(MAX6936Profile.profilerBody(registers: ".registers 8", code: aliases))
    }

    func testRejectsChangedFlowOrTarget() {
        let body = fixture()
        XCTAssertNil(MAX6936Profile.profilerBody(registers: ".locals 7", code: body.map {
            $0 == "if-eqz v0, :cond_end" ? "if-nez v0, :cond_end" : $0
        }))
        XCTAssertNil(MAX6936Profile.profilerBody(registers: ".locals 7", code: body + ["invoke-static {}, Lother/Network;->send()V"]))
        XCTAssertNil(MAX6936Profile.profilerBody(registers: ".locals 7", code: body.map {
            $0 == "new-instance v7, Lska;" ? "new-instance v7, Lother/Result;" : $0
        }))
        XCTAssertFalse(ApplicationProfile.maxMessenger.recommended.contains(.maxProfilerUpload))
        XCTAssertFalse(ApplicationProfile.vk.patches.contains(.maxProfilerUpload))
        XCTAssertFalse(ApplicationProfile.gis.patches.contains(.maxProfilerUpload))
        XCTAssertFalse(ApplicationProfile.video.patches.contains(.maxProfilerUpload))
    }
}
