import Foundation
import XCTest
@testable import PatchCore

final class GISMusicMembersTests: XCTestCase {
    let a = "Lcom/zvuk/playersdk/core/pkg/a;"
    let b = "Lcom/zvuk/playersdk/core/pkg/b;"
    func testMemberNamesProtectOverloadsAndFieldReferences() {
        var refs = GISMusicMembers.References()
        refs.add("invoke-direct {p0}, " + a + "->f(I)V\niget v0, p0, " + a + "->x:I")
        XCTAssertTrue(refs.contains(a + "->f()V"))
        XCTAssertTrue(refs.contains(a + "->x:I"))
        XCTAssertFalse(refs.contains(b + "->x:I"))
        XCTAssertFalse(refs.contains(a + "->y:I"))
        let field = GISMusicMembers.Field(flags: 2, isStatic: false)
        let method = GISMusicCompaction.Method(flags: 2, codeUnits: 4, returnVoidOnly: false)
        let snapshot = GISMusicPruning.Snapshot(classes: [a,b], types: [a,b],
            methods: [a+"->f()V":method,b+"->g()V":method],
            fields: [a+"->x:I":field,b+"->y:I":field])
        let report = GISMusicMembers.report(original: snapshot, references: refs, isolated: [b], scanned: 2)
        XCTAssertEqual(report.privateFields,2)
        XCTAssertEqual(report.privateFieldsWithoutMemberReference,1)
        XCTAssertEqual(report.isolatedFieldCandidates,[b+"->y:I"])
        XCTAssertEqual(report.isolatedMethodCandidates,[b+"->g()V"])
    }

    func testRemainingMemberAndClassStructureVerification() throws {
        let field = GISMusicMembers.Field(flags: 2, isStatic: false)
        let method = GISMusicCompaction.Method(flags: 1, codeUnits: 4, returnVoidOnly: false)
        let shape = GISMusicMembers.Shape(flags: 1, superclass: "Ljava/lang/Object;", interfaces: [])
        let original = GISMusicPruning.Snapshot(classes: [a,b], types: [a,b],
            methods: [a+"-><init>()V":method,b+"->g()V":method],
            fields: [a+"->x:I":field,b+"->y:I":field], shapes: [a:shape,b:shape])
        var actual = original
        actual.methods.removeValue(forKey: b+"->g()V")
        actual.fields.removeValue(forKey: b+"->y:I")
        actual.shapes.removeValue(forKey:b)
        XCTAssertNoThrow(try GISMusicMembers.verify(original:original,actual:actual,removed:[b]))
        actual.fields.removeValue(forKey:a+"->x:I")
        XCTAssertThrowsError(try GISMusicMembers.verify(original:original,actual:actual,removed:[b]))
        actual = original
        actual.methods[a+"-><init>()V"] = .init(flags:1,codeUnits:1,returnVoidOnly:true)
        XCTAssertThrowsError(try GISMusicMembers.verify(original:original,actual:actual,removed:[]))
        actual = original
        actual.shapes[a] = .init(flags:1,superclass:b,interfaces:[])
        XCTAssertThrowsError(try GISMusicMembers.verify(original:original,actual:actual,removed:[]))
    }
}
