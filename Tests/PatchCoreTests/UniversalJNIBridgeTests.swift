import XCTest
@testable import PatchCore
final class UniversalJNIBridgeTests: XCTestCase {
    func testMangleAndOverloadedNames() {
        let item = UniversalJNIBridgeAudit.Declaration(owner:"La/b_C;",name:"m_x",descriptor:"([Ljava/lang/String;I)V",file:"a.smali",line:1)
        let names = UniversalJNIBridge.names(item)
        XCTAssertEqual(names?.short,"Java_a_b_1C_m_1x")
        XCTAssertEqual(names?.long,"Java_a_b_1C_m_1x___3Ljava_lang_String_2I")
        XCTAssertEqual(UniversalJNIBridge.mangle("$é"),"_00024_000e9")
        let invalid = UniversalJNIBridgeAudit.Declaration(owner:"La//b;",name:"x",descriptor:"()V",file:"a",line:1)
        XCTAssertNil(UniversalJNIBridge.names(invalid))
    }
    func testFullOwnerSetsBeyondDisplaySamples() {
        var index = UniversalJNIBridge.Index()
        for i in 0..<12 {
            index.collect(".method public native run()V\n.end method",owner:"Lio/sentry/Owner\(i);",file:"\(i).smali")
        }
        let table = UniversalNativeLinks.Registration(tableVA:1,name:"run",signature:"()V",functionVA:2)
        let links = UniversalNativeLinks(relativeSlots:3,registrationCandidates:1,registrations:[table],registrationLimited:false,
            directCalls:0,edges:[],registerNativesCandidates:0,registerNativesOffsets:[],codeScanned:true,sectionsValidated:true)
        var elf = UniversalNativeAudit()
        elf.expectedARM64 = 1
        elf.libraries = [.init(path:"lib/arm64-v8a/libtest.so",dynamicSymbols:1,importedFunctions:0,jniExports:0,jniExamples:[],
            exportSymbols:[],exportSymbolsLimited:false,imports:[],xrefCandidates:0,xrefFeatures:nil,xrefScanned:true,xrefTruncated:false,links:links,error:nil)]
        let result = index.correlate(elf)
        XCTAssertEqual(result.registrationOwners?.count,12)
        XCTAssertEqual(result.matches.first?.declarations.count,8)
        XCTAssertEqual(result.exportOwners,[])
    }
    func testCorrelatesExportsAndOwnerUnknownTables() {
        var index = UniversalJNIBridge.Index()
        index.collect(".method public native x(I)V\n.end method\n.method public native x()V\n.end method\n.method public x(J)V\n.end method",owner:"La/b;",file:"a.smali")
        index.collect(".method public static native x(I)V\n.end method",owner:"Lc/d;",file:"c.smali")
        let table = UniversalNativeLinks.Registration(tableVA:0x1000,name:"x",signature:"(I)V",functionVA:0x2000)
        let links = UniversalNativeLinks(relativeSlots:3,registrationCandidates:1,registrations:[table],registrationLimited:false,
            directCalls:0,edges:[],registerNativesCandidates:0,registerNativesOffsets:[],codeScanned:false,sectionsValidated:true)
        var elf = UniversalNativeAudit()
        elf.expectedARM64 = 1
        elf.libraries = [.init(path:"lib/a.so",dynamicSymbols:3,importedFunctions:0,jniExports:2,jniExamples:[],
            exportSymbols:[.init(name:"Java_a_b_x",functionVA:0x2100),.init(name:"Java_a_b_x__I",functionVA:0x2200)],
            exportSymbolsLimited:false,imports:[],xrefCandidates:0,xrefFeatures:nil,xrefScanned:false,xrefTruncated:false,links:links,error:nil)]
        let result = index.correlate(elf)
        XCTAssertEqual(result.declarations,3)
        XCTAssertEqual(result.exportMatches,2)
        XCTAssertEqual(result.tableMatches,1)
        XCTAssertEqual(result.ambiguousMatches,2)
        XCTAssertEqual(result.matches[0].declarationCount,2)
        XCTAssertEqual(result.matches[1].declarations.first?.descriptor,"(I)V")
        XCTAssertEqual(result.matches[2].basis,"JNI table (owner unknown)")
        XCTAssertEqual(result.matches[2].declarationCount,2)
        XCTAssertEqual(result.matchedDeclarations,3)
        XCTAssertEqual(result.competingDeclarations,1)
        XCTAssertEqual(result.exportOwners,["La/b;"])
        XCTAssertEqual(result.registrationOwners,["La/b;","Lc/d;"])
    }
}
