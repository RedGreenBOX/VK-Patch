import Foundation
import XCTest
@testable import PatchCore

final class BinaryManifestPrivacyTests: XCTestCase {
    private func fixture(utf8: Bool, yandex: Bool = false) -> Data {
        let strings = ["name","value","manifest","package",yandex ? "com.yandex.browser" : "com.vkontakte.android","http://schemas.android.com/apk/res/android","android","application","uses-permission","com.google.android.gms.permission.AD_ID","android.permission.INTERNET","meta-data","firebase_crashlytics_collection_enabled","unrelated_metadata","kept","android.permission.QUERY_ALL_PACKAGES","android.permission.ACCESS_ADSERVICES_AD_ID","activity",".activities.AssistantSendMsgActivity","intent-filter","com.vk.clips.edit.editor.ClipsChoosePreviewActivity","service","com.yandex.browser.speech.alice.wakeup.AliceRealmeWakeupService","com.yandex.browser.standalonecloud.enter.StandaloneCloudInteractionService","com.yandex.browser.standalonecloud.StandaloneCloudInteractionSessionService","com.yandex.browser.UnrelatedService"]
        let none = 0xffffffff
        func h(_ n: Int) -> [UInt8] { [UInt8(truncatingIfNeeded: n),UInt8(truncatingIfNeeded: n >> 8)] }
        func w(_ n: Int) -> [UInt8] { h(n)+h(n >> 16) }
        func chunk(_ k: Int,_ header: Int,_ payload: [UInt8]) -> [UInt8] { h(k)+h(header)+w(payload.count+8)+payload }
        var offsets: [UInt8] = [], data: [UInt8] = []
        for string in strings {
            offsets += w(data.count)
            if utf8 { data += [UInt8(string.utf16.count),UInt8(string.utf8.count)] + Array(string.utf8) + [0] }
            else {
                data += h(string.utf16.count)
                for unit in string.utf16 { data += h(Int(unit)) }
                data += [0,0]
            }
        }
        while data.count % 4 != 0 { data.append(0) }
        var pool = w(strings.count)+w(0)+w(utf8 ? 0x100 : 0)+w(28+offsets.count)+w(0)
        pool += offsets; pool += data
        let head = w(1)+w(none)
        func attr(_ ns: Int,_ key: Int,_ type: Int,_ value: Int) -> [UInt8] {
            w(ns)+w(key)+w(type == 3 ? value : none)+h(8)+[0,UInt8(type)]+w(value)
        }
        func start(_ name: Int,_ attrs: [[UInt8]]) -> [UInt8] {
            var p = head+w(none)+w(name)+h(20)+h(20)+h(attrs.count)+h(0)+h(0)+h(0)
            for a in attrs { p += a }
            return chunk(0x102,16,p)
        }
        func end(_ name: Int) -> [UInt8] { chunk(0x103,16,head+w(none)+w(name)) }
        var result = chunk(1,28,pool)+chunk(0x180,8,w(0x01010003)+w(0x01010024))
        result += chunk(0x100,16,head+w(6)+w(5))
        result += start(2,[attr(none,3,3,4)])
        result += start(8,[attr(5,0,3,9)])+end(8)
        result += start(8,[attr(5,0,3,10)])+end(8)
        result += start(8,[attr(5,0,3,15)])+end(8)
        result += start(8,[attr(5,0,3,16)])+end(8)
        result += start(7,[])
        result += start(11,[attr(5,0,3,12),attr(5,1,0x12,none)])+end(11)
        result += start(11,[attr(5,0,3,13),attr(5,1,3,14)])+end(11)
        result += start(17,[attr(5,0,3,18)])+start(19,[])+end(19)+end(17)
        result += start(17,[attr(5,0,3,20)])+end(17)
        if yandex {
            for i in 22...24 {
                result += start(21,[attr(5,0,3,i)])+start(19,[])+end(19)+end(21)
            }
            result += start(21,[attr(5,0,3,25)])+end(21)
        }
        result += end(7)+end(2)+chunk(0x101,16,head+w(6)+w(5))
        return Data(chunk(3,8,result))
    }

    func testBinaryPrivacyBothEncodingsAndIdempotence() throws {
        for utf8 in [true,false] {
            let input = fixture(utf8: utf8)
            let plan = try BinaryManifestPrivacy.plan(input)
            let updated = try XCTUnwrap(plan.updated)
            XCTAssertEqual(Set(plan.hits.compactMap(\.ruleID)), ManifestPrivacy.ruleIDs)
            XCTAssertEqual(try APKInspector.parse(input), try APKInspector.parse(updated))
            XCTAssertNil(try BinaryManifestPrivacy.plan(updated).updated)
            XCTAssertThrowsError(try BinaryManifestPrivacy.plan(Data(input.dropLast())))
        }
    }

    func testUniversalStartupDoesNotRemovePermissionsOrOtherMetadata() throws {
        for utf8 in [true,false] {
            let input = fixture(utf8:utf8)
            let owners: Set<String> = ["Lcom/google/firebase/crashlytics/FirebaseCrashlytics;"]
            let preview = try UniversalStartup.plan(input,owners:owners,apply:false)
            XCTAssertEqual(preview.audit.available,1)
            XCTAssertNil(preview.updated)
            let applied = try UniversalStartup.plan(input,owners:owners,apply:true)
            let updated = try XCTUnwrap(applied.updated)
            XCTAssertEqual(applied.audit.changed,1)
            XCTAssertEqual(try APKInspector.parse(input),try APKInspector.parse(updated))
            var names: [String] = []
            _ = try APKInspector.parse(updated) { node in
                if let name = node.androidStrings["name"] { names.append(name) }
            }
            XCTAssertTrue(names.contains("com.google.android.gms.permission.AD_ID"))
            XCTAssertTrue(names.contains("unrelated_metadata"))
            XCTAssertTrue(names.contains(".activities.AssistantSendMsgActivity"))
            XCTAssertEqual(try UniversalStartup.plan(updated,owners:owners,apply:true).audit.available,0)
            XCTAssertNil(try UniversalStartup.plan(input,owners:[],apply:true).updated)
        }
    }

    func testFeatureManifestRemovesOnlySelectedComponentSubtrees() throws {
        let input = fixture(utf8: true)
        let assistant = try BinaryManifestPrivacy.plan(input, selected: [.vkMarusia])
        let withoutAssistant = try XCTUnwrap(assistant.updated)
        XCTAssertEqual(assistant.hits.count, 2)
        XCTAssertNil(try BinaryManifestPrivacy.plan(withoutAssistant, selected: [.vkMarusia]).updated)
        let clips = try BinaryManifestPrivacy.plan(withoutAssistant, selected: [.vkClips])
        let withoutClips = try XCTUnwrap(clips.updated)
        XCTAssertEqual(try APKInspector.parse(input), try APKInspector.parse(withoutClips))
        XCTAssertNil(try BinaryManifestPrivacy.plan(withoutClips, selected: [.vkMarusia, .vkClips]).updated)
        XCTAssertNotNil(try BinaryManifestPrivacy.plan(withoutClips).updated)
    }

    func testYandexSystemAssistantOnlyRemovesDedicatedServices() throws {
        for utf8 in [true, false] {
            let input = fixture(utf8: utf8, yandex: true)
            let plan = try BinaryManifestPrivacy.plan(input, selected: [.yandexAliceSystemAssistant])
            let updated = try XCTUnwrap(plan.updated)
            let expected = FeatureManifest.rules.filter { $0.patch == .yandexAliceSystemAssistant }
            XCTAssertEqual(Set(plan.hits.compactMap(\.ruleID)), Set(expected.map(\.id)))
            XCTAssertEqual(try APKInspector.parse(input), try APKInspector.parse(updated))
            var names: [String] = []
            _ = try APKInspector.parse(updated) { node in
                if let name = node.androidStrings["name"] { names.append(name) }
            }
            XCTAssertTrue(expected.allSatisfy { !names.contains($0.component) })
            XCTAssertTrue(names.contains("com.yandex.browser.UnrelatedService"))
            XCTAssertTrue(names.contains("android.permission.INTERNET"))
            XCTAssertTrue(names.contains("com.google.android.gms.permission.AD_ID"))
            XCTAssertTrue(names.contains("unrelated_metadata"))
            XCTAssertNil(try BinaryManifestPrivacy.plan(updated, selected: [.yandexAliceSystemAssistant]).updated)
            XCTAssertNil(try BinaryManifestPrivacy.plan(input, selected: [.yandexAliceWakeup]).updated)
        }
    }

    func testRawEngineAppliesBinaryManifestWithoutResourceChanges() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let res = root.appendingPathComponent("res")
        try FileManager.default.createDirectory(at: res, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = fixture(utf8: false), identity = try APKInspector.parse(input)
        let manifest = root.appendingPathComponent("AndroidManifest.xml")
        try input.write(to: manifest)
        let untouched = Data([1,2,3])
        let resource = res.appendingPathComponent("resource.bin")
        try untouched.write(to: resource)
        let preview = try Engine.inspect(root: root, selected: [.manifestPrivacy], analysisOnly: true, identity: identity, preserveResources: true)
        XCTAssertTrue(preview.canApply)
        XCTAssertEqual(try Data(contentsOf: manifest), input)
        let report = try Engine.inspect(root: root, selected: [.manifestPrivacy], analysisOnly: false, identity: identity, preserveResources: true)
        XCTAssertTrue(report.canPublish)
        XCTAssertEqual(try Data(contentsOf: manifest), try BinaryManifestPrivacy.plan(input).updated)
        XCTAssertEqual(try Data(contentsOf: resource), untouched)
    }
    func testManifestOnlyFastPathIsNarrowAndEquivalent() throws {
        for profile in ApplicationProfile.allCases {
            let expected = profile == .vk || profile == .video || profile == .yandexBrowser
            XCTAssertEqual(Pipeline.canAnalyzeManifestOnly(profile:profile,selected:[.manifestPrivacy],
                analysis:true,universal:false,split:false),expected)
            XCTAssertFalse(Pipeline.canAnalyzeManifestOnly(profile:profile,selected:[.manifestPrivacy,.video],
                analysis:true,universal:false,split:false))
            XCTAssertFalse(Pipeline.canAnalyzeManifestOnly(profile:profile,selected:[.manifestPrivacy],
                analysis:false,universal:false,split:false))
            XCTAssertFalse(Pipeline.canAnalyzeManifestOnly(profile:profile,selected:[.manifestPrivacy],
                analysis:true,universal:true,split:false))
            XCTAssertFalse(Pipeline.canAnalyzeManifestOnly(profile:profile,selected:[.manifestPrivacy],
                analysis:true,universal:false,split:true))
        }
        XCTAssertFalse(Pipeline.canAnalyzeManifestOnly(profile:nil,selected:[.manifestPrivacy],
            analysis:true,universal:false,split:false))
        for yandex in [false,true] {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            defer { try? FileManager.default.removeItem(at:root) }
            let bytes = fixture(utf8:true,yandex:yandex)
            let identity = try APKInspector.parse(bytes)
            try bytes.write(to:root.appendingPathComponent("AndroidManifest.xml"))
            let fast = try Engine.inspect(root:root,selected:[.manifestPrivacy],analysisOnly:true,
                identity:identity,preserveResources:true)
            let smali = root.appendingPathComponent("smali")
            try FileManager.default.createDirectory(at:smali,withIntermediateDirectories:false)
            try ".class public LExample;\n.super Ljava/lang/Object;\n".write(
                to:smali.appendingPathComponent("Example.smali"),atomically:true,encoding:.utf8)
            let full = try Engine.inspect(root:root,selected:[.manifestPrivacy],analysisOnly:true,
                identity:identity,preserveResources:true)
            XCTAssertEqual(fast.hits,full.hits)
            XCTAssertEqual(fast.canApply,full.canApply)
            XCTAssertEqual(fast.compatiblePatches,full.compatiblePatches)
            XCTAssertEqual(fast.scannedFiles,0)
            XCTAssertEqual(full.scannedFiles,1)
            XCTAssertEqual(fast.skippedFiles,0)
            XCTAssertFalse(fast.canPublish)
        }
    }

    func testSelectiveClassPlanRejectsGlobalRulesAndModification() {
        let selection: Set<Patch> = [.telemetry,.tracking,.manifestPrivacy]
        let owners = Pipeline.selectiveAnalysisOwners(profile:.vk,selected:selection,
            analysis:true,universal:false,split:false)
        XCTAssertNotNil(owners)
        XCTAssertTrue(owners?.contains(PrivacyProfile.metrica) == true)
        for extra in [Patch.music,.deviceData,.installedApps,.vkSmartFeed,.vkRecommendations,.vkClips,.vkPopups] {
            XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile:.vk,selected:selection.union([extra]),
                analysis:true,universal:false,split:false))
        }
        XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile:.vk,selected:selection,
            analysis:false,universal:false,split:false))
        XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile:.vk,selected:selection,
            analysis:true,universal:true,split:false))
        XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile:.vk,selected:selection,
            analysis:true,universal:false,split:true))
        XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile:.maxMessenger,selected:[.videoMyTracker],
            analysis:true,universal:false,split:false))
    }

}
