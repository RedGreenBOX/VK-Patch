import XCTest
@testable import PatchCore
final class DEXPrototypeCacheTests:XCTestCase {
    func testHitAndIndependentKeys() {
        var cache = DEXPrototypeCache()
        var calls = 0
        XCTAssertEqual(cache.suffix(0) { calls += 1; return "(I)V" },"(I)V")
        XCTAssertEqual(cache.suffix(0) { calls += 1; return "()V" },"(I)V")
        XCTAssertEqual(cache.suffix(1) { calls += 1; return "()V" },"()V")
        XCTAssertEqual(calls,2)
        XCTAssertEqual(cache.count,2)
        XCTAssertEqual(cache.bytes,7)
    }
    func testFullCacheFallsBackAndErrorsAreNotCached() throws {
        var cache = DEXPrototypeCache(entryLimit:1,byteLimit:4)
        XCTAssertEqual(cache.suffix(0) { "(I)V" },"(I)V")
        var calls = 0
        for _ in 0..<3 {
            XCTAssertEqual(cache.suffix(1) { calls += 1; return "(J)V" },"(J)V")
        }
        XCTAssertEqual(calls,3)
        XCTAssertEqual(cache.count,1)
        XCTAssertEqual(cache.bytes,4)
        var empty = DEXPrototypeCache()
        enum Failure:Error { case invalid }
        XCTAssertThrowsError(try empty.suffix(0) { throw Failure.invalid })
        XCTAssertEqual(empty.count,0)
        XCTAssertEqual(empty.suffix(0) { "()V" },"()V")
    }
    func testOversizedValueDoesNotFillCache() {
        var cache = DEXPrototypeCache(entryLimit:3,byteLimit:3)
        XCTAssertEqual(cache.suffix(0) { "(I)V" },"(I)V")
        XCTAssertEqual(cache.count,0)
        XCTAssertEqual(cache.suffix(1) { "()V" },"()V")
        XCTAssertEqual(cache.count,1)
    }
}
