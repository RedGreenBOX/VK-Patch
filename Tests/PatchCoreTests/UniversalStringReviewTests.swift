import Foundation
import XCTest
@testable import PatchCore
final class UniversalStringReviewTests: XCTestCase {
    func testConcatenatedPropertyAndOverwrite() {
        let text = """
        .method public f()V
        .locals 5
        const-string v0, "http."
        const-string v1, "proxyHost"
        invoke-virtual {v0, v1}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
        move-result-object v2
        invoke-static {v2}, Ljava/lang/System;->getProperty(Ljava/lang/String;)Ljava/lang/String;
        return-void
        .end method
        """
        XCTAssertEqual(UniversalStringReview.scan(text).map(\.signal.kind),[.resolvedString])
        XCTAssertTrue(UniversalStringReview.scan(text.replacingOccurrences(of:"move-result-object v2",with:"move-result-object v2\nconst/4 v2, 0x0")).isEmpty)
        XCTAssertTrue(UniversalStringReview.scan(text.replacingOccurrences(of:"move-result-object v2",with:"move-result-object v2\n:join")).isEmpty)
    }
    func testReflectionLookupIsNotInvocation() {
        let text = """
        .method public f()V
        .locals 6
        const-class v0, Landroid/net/LinkProperties;
        const-string v1, "getMtu"
        invoke-virtual {v0, v1, v2}, Ljava/lang/Class;->getDeclaredMethod(Ljava/lang/String;[Ljava/lang/Class;)Ljava/lang/reflect/Method;
        return-void
        .end method
        """
        let findings = UniversalStringReview.scan(text)
        XCTAssertEqual(findings.first?.signal.kind,.reflectionLookup)
        XCTAssertEqual(findings.first?.target,"Landroid/net/LinkProperties;->getMtu")
        XCTAssertTrue(UniversalStringReview.scan(text.replacingOccurrences(of:"Landroid/net/LinkProperties;",with:"Lexample/LinkProperties;")).isEmpty)
    }
    func testConfigurationKeysOnly() {
        let data = Data(#"{"other":"proxyHost","nested":{"proxyPort":8080,"secret":"password","telemetryEnabled":true}}"#.utf8)
        XCTAssertEqual(UniversalConfigReview.inspect(data,path:"assets/config.json"),["proxyPort","telemetryEnabled"])
        XCTAssertNil(UniversalConfigReview.inspect(data,path:"res/layout/config.json"))
        XCTAssertNil(UniversalConfigReview.inspect(Data((String(repeating:"[",count:25)+String(repeating:"]",count:25)).utf8),path:"assets/config.json"))
        let properties = Data("proxyHost=private.example\n# proxyPort=123\nother=secret\n".utf8)
        XCTAssertEqual(UniversalConfigReview.inspect(properties,path:"assets/config.properties"),["proxyHost"])
    }
}
