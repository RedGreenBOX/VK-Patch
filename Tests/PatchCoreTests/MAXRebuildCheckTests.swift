import XCTest
@testable import PatchCore

final class MAXRebuildCheckTests: XCTestCase {
    func testSelectionIsExplicitAndProfileScoped() throws {
        XCTAssertEqual(try MAXRebuildCheck.selection("videoMyTracker,maxTracer"), [.videoMyTracker,.maxTracer])
        XCTAssertEqual(try MAXRebuildCheck.selection("maxProfilerUpload"), [.maxProfilerUpload])
        for bad in ["", "videoMyTracker,", "videoMyTracker,videoMyTracker",
                    "videoMyTracker,installedApps", "gisTracer", "unknown", " maxTracer"] {
            XCTAssertThrowsError(try MAXRebuildCheck.selection(bad), bad)
        }
        XCTAssertThrowsError(try MAXRebuildCheck.validateSelection([]))
        XCTAssertThrowsError(try MAXRebuildCheck.validateSelection([.deviceData]))
        XCTAssertNoThrow(try MAXRebuildCheck.validateSelection([.maxTracer]))
    }
    func testRejectsWrongInputBeforeToolsOrOutput() throws {
        let nonexistent = URL(fileURLWithPath: "/nonexistent-max-reference.apks")
        XCTAssertThrowsError(try MAXRebuildCheck.reference(nonexistent))
        XCTAssertThrowsError(try MAXRebuildCheck.rebuild(input: nonexistent, output: nonexistent,
            selected: [.maxTracer], tools: .init(apktool:"",zipalign:"",apksigner:"",keytool:"")) { _ in })
    }
}
