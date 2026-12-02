import Foundation
import XCTest
@testable import PatchCore
final class APKEntryMappingTests:XCTestCase {
    func testStorageSelectionBoundary() {
        let threshold = UInt64(APKEntryMapping.threshold)
        XCTAssertFalse(APKEntryMapping.usesFileBacking(size:0))
        XCTAssertFalse(APKEntryMapping.usesFileBacking(size:threshold-1))
        XCTAssertTrue(APKEntryMapping.usesFileBacking(size:threshold))
        XCTAssertTrue(APKEntryMapping.usesFileBacking(size:threshold+1))
    }

    func testDEXReaderRejectsInvalidMetadataBeforeExtraction() {
        let input = URL(fileURLWithPath:"/nonexistent-vkpatch-fixture.apk")
        XCTAssertThrowsError(try APKInspector.readDEX(input,name:"resources.arsc",maxBytes:64,expectedSize:32))
        XCTAssertThrowsError(try APKInspector.readDEX(input,name:"classes.dex",maxBytes:64,expectedSize:nil))
        XCTAssertThrowsError(try APKInspector.readDEX(input,name:"classes.dex",maxBytes:64,expectedSize:0))
        XCTAssertThrowsError(try APKInspector.readDEX(input,name:"classes.dex",maxBytes:64,expectedSize:65))
        XCTAssertThrowsError(try APKInspector.readDEX(input,name:"classes.dex",maxBytes:-1,expectedSize:1))
    }

    func testReadOnlyMappingOutlivesDescriptor() throws {
        let expected = Data((0..<8192).map { UInt8(truncatingIfNeeded:$0) })
        let mapped = try APKEntryMapping.materialize(size:expected.count,limit:expected.count) {
            try $0.write(contentsOf:expected.prefix(4096))
            try $0.write(contentsOf:expected.suffix(4096))
        }
        XCTAssertEqual(mapped,expected)
        XCTAssertEqual(mapped[4097],1)
        XCTAssertEqual(mapped.withUnsafeBytes { $0.count },expected.count)
    }

    func testInvalidLengthRejected() {
        XCTAssertThrowsError(try APKEntryMapping.materialize(size:4,limit:3) { _ in
            XCTFail("Must validate before writing")
        })
        XCTAssertThrowsError(try APKEntryMapping.materialize(size:4,limit:4) {
            try $0.write(contentsOf:Data([1,2]))
        })
        XCTAssertThrowsError(try APKEntryMapping.materialize(size:4,limit:4) {
            try $0.write(contentsOf:Data([1,2,3,4,5]))
        })
    }

    func testLargeMappingAndSliceLifetime() throws {
        let block = Data(repeating: 0x5a, count: 65_536)
        let size = APKEntryMapping.threshold + block.count
        var mapped = try APKEntryMapping.materialize(size:size,limit:size) { writer in
            for _ in 0..<(size / block.count) { try writer.write(contentsOf:block) }
        }
        XCTAssertEqual(mapped.count,size)
        XCTAssertEqual(mapped[0],0x5a)
        XCTAssertEqual(mapped[size-1],0x5a)
        let slice = mapped.suffix(block.count)
        mapped = Data()
        XCTAssertEqual(slice,block)
    }

    func testExcessWriteRejectedImmediately() {
        enum Failure:Error { case unexpected }
        XCTAssertThrowsError(try APKEntryMapping.materialize(size:4,limit:4) { writer in
            try writer.write(contentsOf:Data([1,2,3,4,5]))
            throw Failure.unexpected
        }) { error in
            XCTAssertFalse(error is Failure)
        }
    }

    func testWriterErrorIsPropagated() {
        enum Failure:Error { case failed }
        XCTAssertThrowsError(try APKEntryMapping.materialize(size:4,limit:4) { _ in
            throw Failure.failed
        }) { error in
            XCTAssertTrue(error is Failure)
        }
    }
}
