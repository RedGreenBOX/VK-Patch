import XCTest
@testable import PatchCore
final class UniversalSDKMemberReviewTests:XCTestCase {
    let owner = "Lio/sentry/Example;"
    func testExactOverloadsAndFieldReferences() {
        var index = UniversalSDKMemberReview.Index()
        index.add(owner:owner,source:"""
        .class public \(owner)
        .super Ljava/lang/Object;
        .field private value:I
        .field private other:Ljava/lang/String;
        .method private event(I)V
          invoke-direct {p0,p1}, \(owner)->event(J)V
        .end method
        .method private event(J)V
        .end method
        """)
        index.add(owner:"Lexample/Main;",source:"""
        invoke-direct {v0,v1}, \(owner)->event(I)V
        iget v0, v1, \(owner)->value:I
        const-string v0, "\(owner)->other"
        """)
        let report = index.finish(expected:2,archive:nil)
        XCTAssertFalse(report.limited)
        XCTAssertEqual(report.declaredMethods,2)
        XCTAssertEqual(report.declaredFields,2)
        XCTAssertEqual(report.exactReferenced,3)
        XCTAssertEqual(report.nameReferenced,1)
        XCTAssertEqual(report.examples.first(where:{$0.signature == owner+"->event(I)V"})?.otherClass,1)
        XCTAssertEqual(report.examples.first(where:{$0.signature == owner+"->event(J)V"})?.sameClass,1)
        XCTAssertNil(report.unreferencedPrivate)
    }
    func testUnresolvedAndIncompleteInventory() {
        var index = UniversalSDKMemberReview.Index()
        index.add(owner:owner,source:".class public \(owner)\n.method private event(I)V\n.end method")
        index.add(owner:"Lexample/Main;",source:"invoke-static {}, \(owner)->event()V")
        let report = index.finish(expected:2,archive:nil)
        XCTAssertEqual(report.unresolvedSignatures,1)
        XCTAssertEqual(report.nameReferenced,1)
        XCTAssertTrue(index.finish(expected:3,archive:nil).limited)
    }
}
