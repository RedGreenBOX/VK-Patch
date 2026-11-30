import Foundation
import XCTest
@testable import PatchCore

final class GISMusicBinaryScannerTests: XCTestCase {
    func testNativeDescriptorsAndResourceClassNames() throws {
        var bytes = Data("()Lcom/zvuk/playersdk/A;\0ru/dublgis/zvuk/Wrapper\0Java_com_zvuk_A_run\0".utf8)
        bytes.append(0xff)
        bytes.append(try XCTUnwrap("com.zvuk.ui.CustomView".data(using: .utf16LittleEndian)))
        bytes.append(contentsOf: [0,0])
        let evidence = try GISMusicBinaryScanner.inspect(bytes, path: "fixture")
        XCTAssertEqual(evidence.sdkClasses, ["Lcom/zvuk/playersdk/A;","Lcom/zvuk/ui/CustomView;"])
        XCTAssertEqual(evidence.integrationClasses, ["Lru/dublgis/zvuk/Wrapper;"])
        XCTAssertEqual(evidence.jniSymbols, ["Java_com_zvuk_A_run"])
    }

    func testTokenLimitsAndDeduplication() throws {
        let data = Data("zvuk_a\0zvuk_a\0zvuk_b-ignored\0zvuk_\0".utf8)
        XCTAssertEqual(try GISMusicBinaryScanner.tokens(data, prefix: "zvuk_", wide: false, separators: ""), ["zvuk_a","zvuk_b"])
        XCTAssertThrowsError(try GISMusicBinaryScanner.tokens(Data(("zvuk_" + String(repeating: "a", count: 1025)).utf8),
            prefix: "zvuk_", wide: false, separators: ""))
        XCTAssertTrue(try GISMusicBinaryScanner.inspect(Data(), path: "empty").sdkClasses.isEmpty)
    }
}
