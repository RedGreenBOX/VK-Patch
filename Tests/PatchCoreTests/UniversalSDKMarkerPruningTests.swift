import XCTest
@testable import PatchCore
final class UniversalSDKMarkerPruningTests: XCTestCase {
    let owner = "Lio/sentry/UnusedMarker;"
    func testStrictMarkerAndReferenceGuards() {
        let source = ".class public interface abstract \(owner)\n.super Ljava/lang/Object;\n"
        XCTAssertTrue(UniversalSDKMarkerPruning.isMarker(source,owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.isMarker(source+".method public abstract f()V\n.end method\n",owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.isMarker(source+".field public static x:I\n",owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.isMarker(source+".annotation runtime Lexample/Keep;\n.end annotation\n",owner:owner))
        XCTAssertTrue(UniversalSDKMarkerPruning.mentions("io.sentry.UnusedMarkerHelper",owner:owner))
        XCTAssertTrue(UniversalSDKMarkerPruning.hasDynamic(".method\tpublic native f()V"))
        XCTAssertTrue(UniversalSDKMarkerPruning.hasDynamic("Ljava/lang/Class;->forName(Ljava/lang/String;)Ljava/lang/Class;"))
        XCTAssertFalse(UniversalSDKMarkerPruning.hasDynamic(source))
    }
    func testInertUtilityGrammar() {
        let source = """
        .class public final \(owner)
        .super Ljava/lang/Object;
        .field private static final answer:I = 0x2a
        .method private constructor <init>()V
            .locals 0
            invoke-direct {p0}, Ljava/lang/Object;-><init>()V
            return-void
        .end method
        .method private static answer()I
            .locals 1
            const/16 v0, 0x2a
            return v0
        .end method
        """
        XCTAssertTrue(UniversalSDKMarkerPruning.eligible(source,owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.isMarker(source,owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.eligible(source.replacingOccurrences(of:"private static answer",with:"public static answer"),owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.eligible(source.replacingOccurrences(of:"const/16 v0, 0x2a",with:"sget v0, Lexample/Main;->value:I"),owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.eligible(source+"\n.method static constructor <clinit>()V\n.locals 0\nreturn-void\n.end method",owner:owner))
        XCTAssertFalse(UniversalSDKMarkerPruning.eligible(source.replacingOccurrences(of:".super Ljava/lang/Object;",with:".super Lexample/Other;"),owner:owner))
    }
    func testRetainedDeclarationsVerification() throws {
        let main = "Lexample/Main;"
        var original = GISMusicPruning.Snapshot()
        original.classes = [owner,main]
        original.shapes[owner] = .init(flags:0x11,superclass:"Ljava/lang/Object;",interfaces:[])
        original.shapes[main] = .init(flags:1,superclass:"Ljava/lang/Object;",interfaces:[])
        original.fields[owner+"->answer:I"] = .init(flags:0x1a,isStatic:true)
        original.methods[owner+"->answer()I"] = .init(flags:0xa,codeUnits:2,returnVoidOnly:false)
        original.fields[main+"->value:I"] = .init(flags:1,isStatic:false)
        original.methods[main+"->run()V"] = .init(flags:1,codeUnits:2,returnVoidOnly:false)
        var rebuilt = original
        rebuilt.classes.remove(owner); rebuilt.shapes.removeValue(forKey:owner)
        rebuilt.fields.removeValue(forKey:owner+"->answer:I")
        rebuilt.methods.removeValue(forKey:owner+"->answer()I")
        XCTAssertNoThrow(try UniversalSDKUtilityClass.verify(original:original,rebuilt:rebuilt,removed:[owner]))
        rebuilt.fields.removeValue(forKey:main+"->value:I")
        XCTAssertThrowsError(try UniversalSDKUtilityClass.verify(original:original,rebuilt:rebuilt,removed:[owner]))
    }
    func testExactDEXSetAndTypeVerification() throws {
        var original = GISMusicPruning.Snapshot()
        original.classes = [owner,"Lexample/Main;"]
        var rebuilt = GISMusicPruning.Snapshot()
        rebuilt.classes = ["Lexample/Main;"]
        rebuilt.types = ["Lexample/Main;"]
        XCTAssertNoThrow(try UniversalSDKMarkerPruning.verify(original:original,rebuilt:rebuilt,removed:[owner]))
        rebuilt.types.insert(owner)
        XCTAssertThrowsError(try UniversalSDKMarkerPruning.verify(original:original,rebuilt:rebuilt,removed:[owner]))
        rebuilt.types.remove(owner)
        rebuilt.classes.insert("Lexample/Unexpected;")
        XCTAssertThrowsError(try UniversalSDKMarkerPruning.verify(original:original,rebuilt:rebuilt,removed:[owner]))
    }
}
