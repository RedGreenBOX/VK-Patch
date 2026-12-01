import XCTest
@testable import PatchCore
final class UniversalSDKHelperDEXTests:XCTestCase {
    func testEveryCataloguedPrivacySetter() {
        let expected = UniversalModificationRules.additional.filter { $0.value.forcedBoolean != nil }
        XCTAssertFalse(expected.isEmpty)
        XCTAssertEqual(UniversalSDKHelperDEX.specs.count,expected.count)
        for (target,rule) in expected {
            guard let helper = UniversalModificationRules.helper(target,rule:rule),let value = rule.forcedBoolean else {
                XCTFail("Missing helper"); continue
            }
            let virtual = rule.opcode == "invoke-virtual", key = "Lexample/Main;->"+helper.signature
            let words:[UInt16] = [value ? 0x1012 : 0x0012,virtual ? 0x206e : 0x1071,7,virtual ? 1 : 0,0x000e]
            func check(_ input:[UInt16],resolved:String = target,tries:Int = 0,flags:Int = 10) -> Bool {
                UniversalSDKHelperDEX.verify(key:key,flags:flags,registers:virtual ? 3 : 2,
                    incoming:virtual ? 2 : 1,outgoing:virtual ? 2 : 1,tries:tries,words:input) { _ in resolved }
            }
            XCTAssertTrue(check(words))
            var bad = words; bad[0] ^= 0x1000
            XCTAssertFalse(check(bad))
            bad = words; bad[3] ^= 1
            XCTAssertFalse(check(bad))
            XCTAssertFalse(check(words,resolved:"Lexample/Other;->event(Z)V"))
            XCTAssertFalse(check(words,tries:1))
            XCTAssertFalse(check(words,flags:1))
            XCTAssertFalse(check(words+[0]))
        }
    }

    func testUnknownHelperRejected() {
        XCTAssertFalse(UniversalSDKHelperDEX.verify(key:"Lexample/Main;->vkpatch$privacy$unknown(Z)V",
            flags:10,registers:2,incoming:1,outgoing:1,tries:0,
            words:[0x0012,0x1071,0,0,0x000e]) { _ in "Lexample/Main;->anything(Z)V" })
    }
}
