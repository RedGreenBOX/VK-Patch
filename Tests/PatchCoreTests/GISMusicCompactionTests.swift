import Foundation
import XCTest
@testable import PatchCore

final class GISMusicCompactionTests: XCTestCase {
    let owner = "Lcom/zvuk/playersdk/core/pkg/a;"
    func testVoidOnlyAndPreservedDeclarations() throws {
        let source = """
        .class public \(owner)
        .super Ljava/lang/Object;
        .method public f(I)V
            .locals 1
            .param p1, "n"
            const/4 v0, 0x1
            return-void
        .end method
        .method public g()I
            .locals 1
            const/4 v0, 0x1
            return v0
        .end method
        .method public constructor <init>()V
            .locals 0
            invoke-direct {p0}, Ljava/lang/Object;-><init>()V
            return-void
        .end method
        """
        let f = owner + "->f(I)V", g = owner + "->g()I", initKey = owner + "-><init>()V"
        let methods: [String: GISMusicCompaction.Method] = [
            f: .init(flags: 1, codeUnits: 2, returnVoidOnly: false),
            g: .init(flags: 1, codeUnits: 2, returnVoidOnly: false),
            initKey: .init(flags: 0x10001, codeUnits: 4, returnVoidOnly: false)
        ]
        let (output,changed) = try GISMusicCompaction.transform(source, owner: owner, methods: methods, budget: 10)
        XCTAssertEqual(changed,[f])
        XCTAssertTrue(output.contains(".param p1, \"n\"\n    return-void"))
        XCTAssertTrue(output.contains("return v0"))
        XCTAssertTrue(output.contains("invoke-direct {p0}, Ljava/lang/Object;-><init>()V"))
        XCTAssertEqual(try GISMusicCompaction.transform(source, owner: owner, methods: methods, budget: 0).0,source)
        XCTAssertThrowsError(try GISMusicCompaction.transform(source, owner: owner, methods: [:], budget: 10))
        var actual = methods
        actual[f] = .init(flags: 1, codeUnits: 1, returnVoidOnly: true)
        XCTAssertNoThrow(try GISMusicCompaction.verify(original: methods, actual: actual, changed: changed, groups: [[owner]]))
        XCTAssertThrowsError(try GISMusicCompaction.verify(original: methods, actual: methods, changed: changed, groups: [[owner]]))
        XCTAssertThrowsError(try GISMusicCompaction.verify(original: methods, actual: actual, changed: changed, groups: []))
        actual.removeValue(forKey: g)
        XCTAssertThrowsError(try GISMusicCompaction.verify(original: methods, actual: actual, changed: changed, groups: [[owner]]))
    }
}
