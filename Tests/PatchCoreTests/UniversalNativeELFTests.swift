import Foundation
import XCTest
@testable import PatchCore
final class UniversalNativeELFTests: XCTestCase {
    private func fixture() -> Data {
        var data = Data(repeating:0,count:0x900)
        func put<T:FixedWidthInteger>(_ x:T,_ at:Int) {
            var v = x.littleEndian
            withUnsafeBytes(of:&v) { data.replaceSubrange(at..<(at+$0.count),with:$0) }
        }
        put(UInt32(0x464c457f),0)
        data[4]=2; data[5]=1; data[6]=1
        put(UInt16(3),16); put(UInt16(183),18); put(UInt32(1),20)
        put(UInt64(64),32); put(UInt64(0x600),40); put(UInt16(64),52)
        put(UInt16(56),54); put(UInt16(2),56); put(UInt16(64),58); put(UInt16(6),60)
        func segment(_ at:Int,_ flags:UInt32,_ offset:UInt64,_ va:UInt64,_ size:UInt64) {
            put(UInt32(1),at); put(flags,at+4); put(offset,at+8); put(va,at+16)
            put(size,at+32); put(size,at+40)
        }
        segment(64,5,0x200,0x1000,0x100)
        segment(120,6,0x300,0x2000,0x200)
        let names = Data([0])+Data("AAudioStream_read".utf8)+Data([0])+Data("Java_a_b".utf8)+Data([0])
        data.replaceSubrange(0x300..<(0x300+names.count),with:names)
        func section(_ i:Int,_ type:UInt32,_ flags:UInt64,_ va:UInt64,_ offset:UInt64,_ size:UInt64,_ link:UInt32=0,_ entry:UInt64=0) {
            let p=0x600+i*64
            put(type,p+4); put(flags,p+8); put(va,p+16); put(offset,p+24); put(size,p+32)
            put(link,p+40); put(entry,p+56)
        }
        section(1,3,2,0x2000,0x300,UInt64(names.count))
        section(2,11,2,0x2040,0x340,72,1,24)
        section(3,4,2,0x20a0,0x3a0,24,2,24)
        section(4,1,6,0x1000,0x200,0x80)
        section(5,1,2,0x1080,0x280,0x80)
        let key = Data("AudioRecord".utf8)+Data([0])
        data.replaceSubrange(0x280..<(0x280+key.count),with:key)
        put(UInt32(0x90000000),0x210) // ADRP x0, same page
        put(UInt32(0x91020000),0x214) // ADD x0,x0,#0x80
        put(UInt32(1),0x358); data[0x35c]=0x12
        put(UInt32(1+"AAudioStream_read".utf8.count+1),0x370); data[0x374]=0x12
        put(UInt16(4),0x376); put(UInt64(0x1010),0x378)
        put(UInt64(0x20e0),0x3a0); put(UInt64(1)<<32 | UInt64(1026),0x3a8)
        return data
    }
    func testSymbolsRelocationsJNIAndXrefs() throws {
        let report = try UniversalNativeELF.inspect(fixture(),path:"lib/arm64-v8a/libtest.so",xrefKeys:["AudioRecord"],scanXrefs:true)
        XCTAssertEqual(report.dynamicSymbols,3)
        XCTAssertEqual(report.importedFunctions,1)
        XCTAssertEqual(report.imports.first?.category,.microphone)
        XCTAssertEqual(report.imports.first?.relocationSlots,[0x20e0])
        XCTAssertEqual(report.imports.first?.relocationCount,1)
        XCTAssertEqual(report.jniExamples,["Java_a_b"])
        XCTAssertTrue(report.xrefScanned)
        XCTAssertEqual(report.xrefCandidates,1)
        XCTAssertEqual(report.xrefFeatures?.first?.key,"AudioRecord")
        XCTAssertEqual(report.xrefFeatures?.first?.references.first?.adrpOffset,0x210)
    }
    func testRelativeJNITableAndBranchCandidates() throws {
        var data = fixture()
        func put<T:FixedWidthInteger>(_ x:T,_ at:Int) {
            var v = x.littleEndian
            withUnsafeBytes(of:&v) { data.replaceSubrange(at..<(at+$0.count),with:$0) }
        }
        // Three RELATIVE slots in the data section. Expand the RELA table
        // to 96 bytes and add a seventh section for the JNI table.
        put(UInt16(7),60)
        put(UInt64(96),0x600+3*64+32)
        let s=0x600+6*64
        put(UInt32(1),s+4); put(UInt64(3),s+8)
        put(UInt64(0x2120),s+16); put(UInt64(0x420),s+24); put(UInt64(24),s+32)
        let name=Data("nativeRead".utf8)+Data([0]), sig=Data("()V".utf8)+Data([0])
        data.replaceSubrange(0x290..<(0x290+name.count),with:name)
        data.replaceSubrange(0x2a0..<(0x2a0+sig.count),with:sig)
        for (i,target) in [UInt64(0x1090),0x10a0,0x1010].enumerated() {
            let at=0x3b8+i*24
            put(UInt64(0x2120+i*8),at); put(UInt64(1027),at+8); put(target,at+16)
        }
        put(UInt32(0x97fffffc),0x220) // BL from 0x1020 to 0x1010
        put(UInt32(0xf9400000 | (215<<10) | (1<<5) | 2),0x230)
        put(UInt32(0xd63f0040),0x234)
        let report=try UniversalNativeELF.inspect(data,path:"lib",xrefKeys:[],scanXrefs:true)
        XCTAssertEqual(report.links?.registrationCandidates,1)
        XCTAssertEqual(report.links?.registrations.first?.name,"nativeRead")
        XCTAssertEqual(report.links?.registrations.first?.signature,"()V")
        XCTAssertEqual(report.links?.registrations.first?.functionVA,0x1010)
        XCTAssertEqual(report.links?.directCalls,1)
        XCTAssertEqual(report.links?.registerNativesCandidates,1)
        data[0x2a0]=65
        let invalid=try UniversalNativeELF.inspect(data,path:"lib",xrefKeys:[],scanXrefs:true)
        XCTAssertEqual(invalid.links?.registrationCandidates,0)
        XCTAssertEqual(invalid.links?.directCalls,1) // still exported JNI
    }
    func testDuplicateRelativePointersAndDescriptorValidation() {
        var index=UniversalNativeJNI.RelativeIndex()
        index.insert(16,target:32); index.insert(16,target:48)
        XCTAssertNil(index.slots[16])
        index.invalidate(24); index.insert(24,target:64)
        XCTAssertNil(index.slots[24])
        XCTAssertTrue(UniversalNativeJNI.methodSignature("([ILjava/lang/String;)Ljava/lang/Object;"))
        XCTAssertFalse(UniversalNativeJNI.methodSignature("(V)V"))
        XCTAssertFalse(UniversalNativeJNI.methodSignature("()Lbad//Class;"))
        XCTAssertFalse(UniversalNativeJNI.methodSignature("()[V"))
        XCTAssertFalse(UniversalNativeJNI.methodName("x/y"))
    }
    func testGraphFromJNIToImportedFunction() throws {
        var data = fixture()
        func put<T:FixedWidthInteger>(_ x:T,_ at:Int) {
            var v = x.littleEndian
            withUnsafeBytes(of:&v) { data.replaceSubrange(at..<(at+$0.count),with:$0) }
        }
        // Give the exported JNI function a validated extent.
        put(UInt64(0x20),0x380)
        put(UInt32(0x94000008),0x220) // BL 0x1020 -> 0x1040
        put(UInt32(0xb0000010),0x240) // ADRP x16, page 0x2000
        put(UInt32(0xf9400000 | (28<<10) | (16<<5) | 17),0x244)
        put(UInt32(0x91000000 | (224<<10) | (16<<5) | 16),0x248)
        put(UInt32(0xd61f0220),0x24c) // BR x17; slot 0x20e0
        let report = try UniversalNativeELF.inspect(data,path:"lib",xrefKeys:[],scanXrefs:true)
        XCTAssertEqual(report.callGraph?.functionCount,1)
        XCTAssertEqual(report.callGraph?.stubCount,1)
        XCTAssertEqual(report.callGraph?.importEdges,1)
        XCTAssertEqual(report.callGraph?.routeCount,1)
        XCTAssertEqual(report.callGraph?.routes.first?.importedName,"AAudioStream_read")
        XCTAssertEqual(report.callGraph?.routes.first?.functions,[0x1010])
        // Mismatched ADD immediate breaks the GOT stub.
        put(UInt32(0x91000210),0x248)
        let bad = try UniversalNativeELF.inspect(data,path:"lib",xrefKeys:[],scanXrefs:true)
        XCTAssertEqual(bad.callGraph?.routeCount,0)
        XCTAssertEqual(bad.callGraph?.unresolvedCalls,1)
    }
    func testIndirectImportWithRelocatedDataSlot() throws {
        var data = fixture()
        func put<T:FixedWidthInteger>(_ x:T,_ at:Int) {
            var v=x.littleEndian
            withUnsafeBytes(of:&v) { data.replaceSubrange(at..<(at+$0.count),with:$0) }
        }
        put(UInt64(0x20),0x380)
        // Add an allocated data section covering the relocation slot.
        put(UInt16(7),60)
        let s=0x600+6*64
        put(UInt32(1),s+4); put(UInt64(3),s+8)
        put(UInt64(0x20e0),s+16); put(UInt64(0x3e0),s+24); put(UInt64(8),s+32)
        put(UInt32(0xb0000010),0x210)
        put(UInt32(0xf9400000 | (28<<10) | (16<<5) | 17),0x214)
        put(UInt32(0xd63f0220),0x218)
        let report=try UniversalNativeELF.inspect(data,path:"lib",xrefKeys:[],scanXrefs:true)
        XCTAssertEqual(report.callGraph?.indirectImports,1)
        XCTAssertEqual(report.callGraph?.routeCount,1)
        XCTAssertEqual(report.callGraph?.routes.first?.pointerSlot,0x20e0)
        put(UInt32(0xd63f0200),0x218)
        let bad=try UniversalNativeELF.inspect(data,path:"lib",xrefKeys:[],scanXrefs:true)
        XCTAssertEqual(bad.callGraph?.indirectUnresolved,1)
        XCTAssertEqual(bad.callGraph?.routeCount,0)
    }
    func testOverlappingRangesExcluded() {
        let a = UniversalNativeCallGraph.Function(start:0x1000,size:16,offset:0)
        let b = UniversalNativeCallGraph.Function(start:0x1008,size:16,offset:8)
        let c = UniversalNativeCallGraph.Function(start:0x1020,size:8,offset:32)
        let result = UniversalNativeCallGraph.nonoverlapping([a,b,c])
        XCTAssertEqual(result.functions,[c])
        XCTAssertEqual(result.excluded,2)
    }
    func testMalformedSectionsAndSymbolOffsets() throws {
        var data = fixture()
        data[60]=0
        XCTAssertThrowsError(try UniversalNativeELF.inspect(data,path:"bad",xrefKeys:[],scanXrefs:false))
        data = fixture()
        data[0x358]=255
        XCTAssertThrowsError(try UniversalNativeELF.inspect(data,path:"bad",xrefKeys:[],scanXrefs:false))
        data = fixture()
        data[0x3ac]=9
        XCTAssertThrowsError(try UniversalNativeELF.inspect(data,path:"bad",xrefKeys:[],scanXrefs:false))
    }
    func testDisabledXrefBudgetAndNonExecutableJNI() throws {
        var data = fixture()
        data[0x376]=5
        let report = try UniversalNativeELF.inspect(data,path:"lib",xrefKeys:["AudioRecord"],scanXrefs:false)
        XCTAssertEqual(report.jniExports,0)
        XCTAssertFalse(report.xrefScanned)
        XCTAssertEqual(report.xrefCandidates,0)
        XCTAssertEqual(report.imports.count,1)
    }
}
