import Foundation
import XCTest
@testable import PatchCore

final class APKSigningAuditTests: XCTestCase {
    let a = String(repeating: "a", count: 64)
    let b = String(repeating: "b", count: 64)
    func output(_ signers: [String]) -> String {
        "Verifies\nNumber of signers: \(signers.count)\n" +
            signers.enumerated().map { "Signer #\($0.offset + 1) certificate SHA-256 digest: \($0.element)" }.joined(separator: "\n")
    }

    func testVerifiedSignerSetsAndUnknown() throws {
        let first = try APKSigningAudit.parseVerified(output([a,b]))
        let reversed = try APKSigningAudit.parseVerified(output([b,a]))
        XCTAssertTrue(first.verified)
        XCTAssertEqual(first.currentSigners,[a,b])
        XCTAssertEqual(first.sameCurrentSigners(as: reversed),true)
        let single = try APKSigningAudit.parseVerified(output([a]))
        XCTAssertEqual(first.sameCurrentSigners(as: single),false)
        let unavailable = APKSigningAudit(verified:false,currentSigners:[],error:"unavailable")
        XCTAssertNil(first.sameCurrentSigners(as: unavailable))
    }

    func testRejectsIncompleteMalformedOrAmbiguousOutput() {
        XCTAssertThrowsError(try APKSigningAudit.parseVerified(output([a,a])))
        XCTAssertThrowsError(try APKSigningAudit.parseVerified(output(["not-a-digest"])))
        XCTAssertThrowsError(try APKSigningAudit.parseVerified(output([a]).replacingOccurrences(of:"Number of signers: 1",with:"Number of signers: 2")))
        XCTAssertThrowsError(try APKSigningAudit.parseVerified(output([a]) + "\nSigner #1 certificate SHA-256 digest: " + b))
        XCTAssertThrowsError(try APKSigningAudit.parseVerified("Signer #1 certificate SHA-256 digest: " + a))
        XCTAssertThrowsError(try APKSigningAudit.parseVerified(output([a]).replacingOccurrences(of:"Signer #1",with:"Signer #2")))
    }

    func testBuildTools37SingleV3Certificate() throws {
        let output = """
        Verifies
        Verified using v3 scheme (APK Signature Scheme v3): true
        Verified using v3.1 scheme (APK Signature Scheme v3.1): false
        Number of signers: 1
        V3.0 Signer: certificate SHA-256 digest: \(a)
        V3.0 Signer: public key SHA-256 digest: \(b)
        """
        XCTAssertEqual(try APKSigningAudit.parseVerified(output).currentSigners, [a])
        XCTAssertThrowsError(try APKSigningAudit.parseVerified(
            output.replacingOccurrences(of: "v3.1): false", with: "v3.1): true")))
        XCTAssertThrowsError(try APKSigningAudit.parseVerified(
            output + "\nV3.0 Signer: certificate SHA-256 digest: " + b))
    }

    func testAdvertisingIDIsNotRenderingSDK() {
        XCTAssertEqual(MAXPrivacyScanner.familyIndex("Lcom/google/android/gms/ads/identifier/AdvertisingIdClient;"),0)
        XCTAssertEqual(MAXPrivacyScanner.familyIndex("Lcom/google/android/gms/ads/AdView;"),1)
        XCTAssertNil(MAXPrivacyScanner.familyIndex("Lru/oneme/Message;"))
    }
}
