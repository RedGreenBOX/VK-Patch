import XCTest
@testable import PatchCore
final class AAPT2CheckTests: XCTestCase {
    func testClassificationRequiresActualSuccessfulProbe() {
        XCTAssertEqual(AAPT2Check.classify("AAPT2_LAUNCH_OK", success: true), .ready)
        XCTAssertEqual(AAPT2Check.classify("AAPT2_LAUNCH_OK", success: false), .unavailable)
        XCTAssertEqual(AAPT2Check.classify("AAPT2_SIGNATURE_INVALID: invalid", success: false), .invalidSignature)
        XCTAssertEqual(AAPT2Check.classify("AAPT2_LAUNCH_FAILED: blocked", success: false), .launchFailed)
        XCTAssertEqual(AAPT2Check.classify("AAPT2_STORAGE_ERROR: directory", success: false), .unavailable)
    }
}
