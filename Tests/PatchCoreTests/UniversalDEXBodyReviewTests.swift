import Foundation
import XCTest
@testable import PatchCore
final class UniversalDEXBodyReviewTests:XCTestCase {
    func testMethodSlicesAndCRLF() throws {
        let source = ".class public Lexample/Main;\r\n.method public a()V\r\n.locals 0\r\nreturn-void\r\n.end method\r\n.method public b()V\r\n.locals 0\r\nreturn-void\r\n.end method\r\n"
        let methods = try XCTUnwrap(UniversalDEXBodyReview.methods(source))
        XCTAssertEqual(methods.count,2)
        XCTAssertEqual(methods["Lexample/Main;->a()V"].map(String.init),".method public a()V\r\n.locals 0\r\nreturn-void\r\n.end method")
        XCTAssertNil(UniversalDEXBodyReview.methods(source+".method public a()V\n.end method"))
        XCTAssertNil(UniversalDEXBodyReview.methods(source+".method public c()V"))
    }

    func testDirectivePrefilterPreservesReferenceParsing() throws {
        let lines = ["", "  ", "    return-void", "\t# comment", "\t.class public Lexample/Main;",
                     " \t.method public a()V", "\u{00a0}.end method", "\u{2003}.field private x:I",
                     "const-string v0, \".method fake()V\"", "é", " .end method "]
        for line in lines {
            let original = line.trimmingCharacters(in:.whitespacesAndNewlines)
            if original.hasPrefix(".") {
                XCTAssertTrue(SmaliDirectiveScan.mayBeDirective(Substring(line)),line)
            }
        }
        XCTAssertFalse(SmaliDirectiveScan.mayBeDirective("    return-void"))
        XCTAssertFalse(SmaliDirectiveScan.mayBeDirective("    # comment"))
        let source = ".class public Lexample/Main;\r\n\t.method public a()V\r\n    return-void\r\n\u{00a0}.end method\r\n"
        XCTAssertEqual(try UniversalDEXStructure.declarations(source),["Lexample/Main;->a()V"])
        XCTAssertEqual(UniversalDEXBodyReview.methods(source)?.count,1)
        var collected:[String] = []
        SmaliDirectiveScan.forEach(source) { collected.append(String($0)) }
        XCTAssertEqual(collected.count,3)
    }

    func testPlannerSortsOnlyChangedCommonMethods() {
        let before = ".class public Lexample/Main;\n.method public z()V\n.locals 0\nreturn-void\n.end method\n.method public a()V\n.locals 0\nreturn-void\n.end method\n.method public removed()V\n.locals 0\nreturn-void\n.end method\n"
        let after = before.replacingOccurrences(of:".locals 0",with:".locals 1")
            .replacingOccurrences(of:"removed()V",with:"added()V")
        var planner = UniversalDEXBodyReview.Planner()
        planner.add(before:before,after:after)
        XCTAssertEqual(planner.finish().changed,["Lexample/Main;->a()V","Lexample/Main;->z()V"])
    }

    func testPlanDistinguishesMethods() {
        let before = ".class public Lexample/Main;\n.method public a()V\n.locals 0\nreturn-void\n.end method\n.method public b()V\n.locals 0\nreturn-void\n.end method\n"
        let after = before.replacingOccurrences(of:".method public a()V\n.locals 0",with:".method public a()V\n.locals 1")
        var planner = UniversalDEXBodyReview.Planner()
        planner.add(before:before,after:after)
        XCTAssertEqual(planner.finish().changed,["Lexample/Main;->a()V"])
        XCTAssertTrue(planner.finish().complete)
        planner.add(before:before,after:".class public Lexample/Main;\n.method public a()V")
        XCTAssertFalse(planner.finish().complete)
    }
    func testNormalizedBodiesAndCoverage() throws {
        let a = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x0012,0x000e]) { _,_ in "" })
        let same = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x0013,0,0x000e]) { _,_ in "" })
        let different = try XCTUnwrap(MAXShortBody.decode(registers:1,incoming:0,tries:0,words:[0x1012,0x000e]) { _,_ in "" })
        var original = UniversalDEXBodyReview.Inventory(), rebuilt = UniversalDEXBodyReview.Inventory()
        original.add("a",a); original.add("b",a); original.add("changed",a)
        rebuilt.add("a",same); rebuilt.add("b",different); rebuilt.add("changed",different)
        let result = UniversalDEXBodyReview.compare(original:original,rebuilt:rebuilt,
            commonCode:["a","b","changed","missing"],plan:.init(changed:["changed"],complete:true))
        XCTAssertEqual(result.compared,2)
        XCTAssertEqual(result.equal,1)
        XCTAssertEqual(result.different,1)
        XCTAssertEqual(result.unavailable,1)
        XCTAssertEqual(result.excluded,1)
        XCTAssertEqual(result.examples,["b"])
        XCTAssertTrue(UniversalDEXBodyReview.compare(original:original,rebuilt:rebuilt,
            commonCode:["a"],plan:nil).limited)
    }
}
