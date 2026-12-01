import XCTest
@testable import PatchCore
final class UniversalSDKNativeDependenciesTests:XCTestCase {
    func testNoNativeAndUnsupportedABI() {
        let entry = APKArchive.Entry(size:64,crc:0,method:0)
        let archive = APKArchive(entries:["classes.dex":entry],archiveSize:64)
        XCTAssertTrue(UniversalSDKNativeDependencies.evaluate(archive:archive,elf:nil,binary:nil,definitions:[],expectedClasses:1).inventoryComplete)
        let mixed = APKArchive(entries:["classes.dex":entry,"lib/x86/libtest.so":entry],archiveSize:128)
        let audit = UniversalSDKNativeDependencies.evaluate(archive:mixed,elf:nil,binary:nil,definitions:[],expectedClasses:1)
        XCTAssertFalse(audit.inventoryComplete)
        XCTAssertEqual(audit.otherLibraries,1)
        XCTAssertEqual(audit.missingLibraries,["lib/x86/libtest.so"])
    }
    func testRootsSurviveIncompleteInventory() {
        let owner = "Lio/sentry/NativeBridge;"
        let entry = APKArchive.Entry(size:64,crc:0,method:0)
        let path = "lib/arm64-v8a/libtest.so"
        let archive = APKArchive(entries:["classes.dex":entry,path:entry],archiveSize:128)
        var index = UniversalJNIBridge.Index()
        index.collect(".method public native run()V\n.end method",owner:owner,file:"test.smali")
        var elf = UniversalNativeAudit()
        elf.expectedARM64 = 1
        elf.libraries = [.init(path:path,dynamicSymbols:1,importedFunctions:0,jniExports:1,jniExamples:[],
            exportSymbols:[.init(name:"Java_io_sentry_NativeBridge_run",functionVA:1)],exportSymbolsLimited:false,
            imports:[],xrefCandidates:0,xrefFeatures:nil,xrefScanned:false,xrefTruncated:false,links:nil,error:nil)]
        elf.bridge = index.correlate(elf)
        let audit = UniversalSDKNativeDependencies.evaluate(archive:archive,elf:elf,binary:nil,definitions:[owner],expectedClasses:1)
        XCTAssertFalse(audit.inventoryComplete)
        XCTAssertEqual(audit.exportRoots,[owner])
        XCTAssertEqual(audit.indexedARM64,0)
        XCTAssertEqual(audit.parsedARM64,1)
    }
}
