import Foundation
import XCTest
@testable import PatchCore

final class GISMusicMemberPruningTests: XCTestCase {
    let owner = "Lcom/zvuk/playersdk/core/pkg/a;"
    func testSimplePrivateDeclarationsOnly() throws {
        let source = """
        .class public \(owner)
        .super Ljava/lang/Object;
        .field private x:I
        .field private y:I
            .annotation build Lfoo/Ann;
            .end annotation
        .end field
        .method private f()V
            .locals 0
            return-void
        .end method
        .method private constructor <init>()V
            .locals 0
            invoke-direct {p0}, Ljava/lang/Object;-><init>()V
            return-void
        .end method
        """
        let x = owner+"->x:I", y = owner+"->y:I", f = owner+"->f()V"
        let (updated, fields, methods) = try GISMusicMemberPruning.transform(source, owner: owner,
            fields: [x,y], methods: [f,owner+"-><init>()V"], budget: 64)
        XCTAssertEqual(fields,[x])
        XCTAssertEqual(methods,[f])
        XCTAssertTrue(updated.contains(".field private y:I"))
        XCTAssertTrue(updated.contains(".annotation build"))
        XCTAssertTrue(updated.contains("constructor <init>()V"))
        XCTAssertFalse(updated.contains(".field private x:I"))
        XCTAssertEqual(try GISMusicMemberPruning.transform(source, owner: owner, fields: [x], methods: [f], budget: 0).0,source)
        let referenced = source + "\n# " + x
        XCTAssertThrowsError(try GISMusicMemberPruning.transform(referenced, owner: owner, fields: [x], methods: [], budget: 1))
    }

    func testVerifyAllDEXIDsAndOverloadProtection() throws {
        let x = owner+"->x:I", f = owner+"->f()V"
        let shape = GISMusicMembers.Shape(flags:1,superclass:"Ljava/lang/Object;",interfaces:[])
        let field = GISMusicMembers.Field(flags:2,isStatic:false)
        let method = GISMusicCompaction.Method(flags:2,codeUnits:1,returnVoidOnly:true)
        let original = GISMusicPruning.Snapshot(classes:[owner], types:[owner],methods:[f:method],fields:[x:field],
            shapes:[owner:shape],fieldIDNames:[owner+"->x"],methodIDNames:[owner+"->f"])
        var actual = original
        actual.fields.removeAll(); actual.methods.removeAll()
        actual.fieldIDNames.removeAll(); actual.methodIDNames.removeAll()
        let removal = GISMusicMemberRemoval(fields:[x],methods:[f],changedClasses:1,smaliBytesSaved:10)
        XCTAssertNoThrow(try GISMusicMemberPruning.verify(removal, original:original,actual:actual,groups:[[owner]]))
        actual.methodIDNames.insert(owner+"->f")
        XCTAssertThrowsError(try GISMusicMemberPruning.verify(removal, original:original,actual:actual,groups:[[owner]]))
        var overload = original
        overload.methods[owner+"->f(I)V"] = method
        XCTAssertTrue(GISMusicMemberPruning.eligibleMethods(overload).isEmpty)
    }
}
