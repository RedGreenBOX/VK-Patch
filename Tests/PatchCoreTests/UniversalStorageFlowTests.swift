import XCTest
@testable import PatchCore
final class UniversalStorageFlowTests: XCTestCase {
    let source = "invoke-virtual {v0}, Landroid/telephony/TelephonyManager;->getImei()Ljava/lang/String;\nmove-result-object v1"
    let sink = "invoke-virtual {v0, v2}, Lcom/google/firebase/analytics/FirebaseAnalytics;->setUserId(Ljava/lang/String;)V"
    func run(_ instructions: [String]) -> UniversalStorageAudit {
        let text = ([".method public f()V",".locals 8"]+instructions+["return-void",".end method"]).joined(separator:"\n")
        var audit = UniversalStorageAudit()
        var privacy: UniversalPrivacy.Accumulator? = .init()
        UniversalStorageFlow.scan(text,file:"a.smali",summaries:[:],audit:&audit,privacy:&privacy)
        return audit
    }
    func testFieldsAndArrayAliases() {
        let field = [source,"iput-object v1, p0, La;->x:Ljava/lang/String;"]
        let read = ["iget-object v2, p0, La;->x:Ljava/lang/String;",sink]
        XCTAssertEqual(run(field+read).findings,1)
        XCTAssertEqual(run(field+["const-string v1, \"other\"","iput-object v1, p0, La;->x:Ljava/lang/String;"]+read).findings,0)
        XCTAssertEqual(run(field+["iput-object v1, v4, La;->x:Ljava/lang/String;"]+read).findings,0)
        let array = ["const/4 v4, 0x2","new-array v3, v4, [Ljava/lang/String;","move-object v5, v3",source,"const/4 v4, 0x0","aput-object v1, v3, v4"]
        XCTAssertEqual(run(array+["aget-object v2, v5, v4",sink]).findings,1)
        XCTAssertEqual(run(array+["const/4 v4, 0x1","aget-object v2, v5, v4",sink]).findings,0)
    }
    func testBundleAndInvalidations() {
        let prefix = ["new-instance v3, Landroid/os/Bundle;","invoke-direct {v3}, Landroid/os/Bundle;-><init>()V",source,"const-string v4, \"id\"",
                      "invoke-virtual {v3, v4, v1}, Landroid/os/Bundle;->putString(Ljava/lang/String;Ljava/lang/String;)V"]
        let sink = "invoke-virtual {v0, v5, v3}, Lcom/google/firebase/analytics/FirebaseAnalytics;->logEvent(Ljava/lang/String;Landroid/os/Bundle;)V"
        XCTAssertEqual(run(prefix+[sink]).findings,1)
        XCTAssertEqual(run(prefix+["invoke-virtual {v3}, Landroid/os/Bundle;->clear()V",sink]).findings,0)
        XCTAssertEqual(run(prefix+["invoke-virtual {v3, v6, v1}, Landroid/os/Bundle;->putString(Ljava/lang/String;Ljava/lang/String;)V",sink]).findings,0)
        XCTAssertEqual(run(prefix+["invoke-static {v3}, La;->escape(Ljava/lang/Object;)V",sink]).findings,0)
        XCTAssertEqual(run(prefix+["goto :end",":end",sink]).skipped,1)
    }
    func testMapAndJSON() {
        let map = ["new-instance v3, Ljava/util/HashMap;","invoke-direct {v3}, Ljava/util/HashMap;-><init>()V",source,"const-string v4, \"id\"",
                   "invoke-interface {v3, v4, v1}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;",
                   "invoke-static {v5, v3}, Lio/appmetrica/analytics/AppMetrica;->reportEvent(Ljava/lang/String;Ljava/util/Map;)V"]
        XCTAssertEqual(run(map).findings,1)
        let json = ["new-instance v3, Lorg/json/JSONObject;","invoke-direct {v3}, Lorg/json/JSONObject;-><init>()V",source,"const-string v4, \"id\"",
                    "invoke-virtual {v3, v4, v1}, Lorg/json/JSONObject;->put(Ljava/lang/String;Ljava/lang/Object;)Lorg/json/JSONObject;",
                    "invoke-virtual {v3}, Lorg/json/JSONObject;->toString()Ljava/lang/String;","move-result-object v2",sink]
        XCTAssertEqual(run(json).findings,1)
    }
}
