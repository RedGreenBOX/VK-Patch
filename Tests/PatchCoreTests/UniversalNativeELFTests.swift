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
