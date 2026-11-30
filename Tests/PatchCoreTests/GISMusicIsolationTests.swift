import Foundation
import XCTest
@testable import PatchCore

final class GISMusicIsolationTests: XCTestCase {
    let owner = GISMusicIsolation.owner
    let page = "Lru/dublgis/zvuk/ZvukFragment$Page;"
    let ui = "Lru/dublgis/zvuk/ZvukUiManager;"

    func fixture() -> String {
        let log = "Lru/dublgis/logging/Log;->e(Ljava/lang/String;Ljava/lang/String;Ljava/lang/Throwable;)V"
        let header = ".class public \(owner)\n.super Ljava/lang/Object;\n"
        func launcher(_ signature: String, _ field: String) -> String {
            """
            .method public \(signature)
                .locals 1
                .annotation runtime Landroidx/annotation/Keep;
                .end annotation
                sget-object v0, \(page)->\(field):\(page)
                invoke-direct {p0, v0}, \(owner)->showUiPage(\(page))V
                return-void
            .end method

            """
        }
        return header + launcher("showUi()V", "DEFAULT") + launcher("showMaxiPlayer()V", "MAXI_PLAYER") + """
        .method private showUiPage(\(page))V
            .registers 5
            invoke-virtual {p0}, \(owner)->isInitialized()Z
            const-string v0, "show UI"
            invoke-direct {p0, v0}, \(owner)->logSdkNotInitializedError(Ljava/lang/String;)V
            invoke-virtual {p0}, \(owner)->isPlayerInitialized()Z
            invoke-virtual {p0}, \(owner)->initPlayer()V
            invoke-virtual {p0}, \(owner)->getActivity()Landroid/app/Activity;
            invoke-direct {v1, v2}, \(ui)-><init>(Landroid/app/Activity;)V
            invoke-virtual {v1, p0}, \(ui)->setEventListener(Lru/dublgis/zvuk/ZvukUiManagerEventListener;)V
            invoke-virtual {v1, p1}, \(ui)->show(\(page))V
            const-string v0, "Exception while showing UI: "
            invoke-static {v0, v1, v2}, \(log)
            return-void
        .end method

        .method public handleDeeplink(Ljava/lang/String;)V
            .locals 1
            .param p1, "link"
            invoke-direct {p0}, \(owner)->getActiveSdkSnapshot()Lcom/zvuk/playersdk/a;
            const-string v0, "handle deeplink"
            invoke-direct {p0, v0}, \(owner)->logSdkNotInitializedError(Ljava/lang/String;)V
            invoke-virtual {v0, p1}, Lpr3;->c(Ljava/lang/String;)V
            const-string v0, "Exception while handling deeplink: "
            invoke-static {v0, p0, p1}, \(log)
            return-void
        .end method

        .method public initSdk(Ljava/lang/String;)V
            .locals 0
            return-void
        .end method

        .method public native initialized(J)V
        .end method

        """
    }

    func testIsolationPreservesMetadataAndNativeMethods() throws {
        let (updated, result) = try GISMusicIsolation.transform(fixture())
        XCTAssertEqual(result.changedMethods, 4)
        XCTAssertEqual(result.alreadyIsolated, 0)
        XCTAssertTrue(updated.contains(".annotation runtime Landroidx/annotation/Keep;"))
        XCTAssertTrue(updated.contains(".param p1, \"link\""))
        XCTAssertTrue(updated.contains(".method public native initialized(J)V\n.end method"))
        XCTAssertTrue(updated.contains(".method public initSdk(Ljava/lang/String;)V\n    .locals 0\n    return-void\n.end method"))
        XCTAssertFalse(updated.contains("invoke-"))
        let (again, repeated) = try GISMusicIsolation.transform(updated)
        XCTAssertEqual(again, updated)
        XCTAssertEqual(repeated.alreadyIsolated, 4)
    }

    func testStartupIsolationIsOptInAndPreservesCallback() throws {
        let old = """
        .method public initSdk(Ljava/lang/String;)V
            .locals 0
            return-void
        .end method
        """
        let start = """
        .method public initSdk(Ljava/lang/String;)V
            .registers 4
            new-instance v0, Lmpe;
            const/4 v1, 0x0
            invoke-direct {v0, p0, p1, v1}, Lmpe;-><init>(\(owner)Ljava/lang/String;I)V
            invoke-direct {p0, v0}, \(owner)->runOnUiThread(Ljava/lang/Runnable;)V
            return-void
        .end method

        .method public initPlayer()V
            .registers 3
            new-instance v0, Llpe;
            const/16 v1, 0x8
            invoke-direct {v0, p0, v1}, Llpe;-><init>(\(owner)I)V
            invoke-direct {p0, v0}, \(owner)->runOnUiThread(Ljava/lang/Runnable;)V
            return-void
        .end method
        """
        let source = fixture().replacingOccurrences(of: old, with: start)
        let (uiOnly, _) = try GISMusicIsolation.transform(source)
        XCTAssertTrue(uiOnly.contains(start))
        let (blocked, result) = try GISMusicIsolation.transform(source, blockStartup: true)
        XCTAssertEqual(result.changedMethods, 6)
        XCTAssertFalse(blocked.contains("->runOnUiThread("))
        XCTAssertTrue(blocked.contains(".method public native initialized(J)V\n.end method"))
        XCTAssertTrue(blocked.contains(".method public initSdk(Ljava/lang/String;)V\n    .registers 4\n    return-void"))
        XCTAssertEqual(try GISMusicIsolation.transform(blocked, blockStartup: true).1.alreadyIsolated, 6)
        XCTAssertThrowsError(try GISMusicIsolation.transform(fixture(), blockStartup: true))
        XCTAssertThrowsError(try GISMusicIsolation.transform(source.replacingOccurrences(of: "const/16 v1, 0x8", with: "const/16 v1, 0x9"), blockStartup: true))
    }

    func testRejectsChangedMissingOrDuplicateMethods() {
        let source = fixture()
        XCTAssertThrowsError(try GISMusicIsolation.transform(source.replacingOccurrences(of: "Lpr3;->c(", with: "Lunknown;->c(")))
        XCTAssertThrowsError(try GISMusicIsolation.transform(source.replacingOccurrences(of: ".method public showUi()V", with: ".method public unknown()V")))
        XCTAssertThrowsError(try GISMusicIsolation.transform(source.replacingOccurrences(of: ".method public showMaxiPlayer()V", with: ".method public showUi()V")))
        XCTAssertThrowsError(try GISMusicIsolation.transform(source.replacingOccurrences(of: ".method public showUi()V", with: ".method public synchronized showUi()V")))
        XCTAssertThrowsError(try GISMusicIsolation.transform(source.replacingOccurrences(of: "->MAXI_PLAYER:", with: "->DEFAULT:")))
    }
}
