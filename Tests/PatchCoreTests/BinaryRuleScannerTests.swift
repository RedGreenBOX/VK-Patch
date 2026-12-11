import XCTest
@testable import PatchCore

final class BinaryRuleScannerTests: XCTestCase {
    func testReviewedCatalogIncludesAliases() throws {
        let selected: Set<Patch> = [.telemetry]
        let owners = try XCTUnwrap(Pipeline.selectiveAnalysisOwners(profile: .vk, selected: selected,
            analysis: true, universal: false, split: false))
        let ids = try XCTUnwrap(BinaryRuleScanner.identities(selected: selected, owners: owners))
        let alias = "Lcom/google/firebase/crashlytics/FirebaseCrashlytics;->recordException(Ljava/lang/Throwable;Lxsna/aip;)V"
        XCTAssertEqual(ids[alias], VK62293Aliases.canonical[alias])
        XCTAssertEqual(Set(ids.values), CompatibilityCatalog.expected(.telemetry))
        for (alias, canonical) in PrivacyProfile.aliases where ids[canonical] != nil {
            XCTAssertEqual(ids[alias],canonical,alias)
        }
        XCTAssertNil(BinaryRuleScanner.identities(selected: selected, owners: []))
    }

    func testSimpleNoReportBodyAndMetadata() throws {
        let id = PrivacyProfile.metrica + "->reportAnr(Ljava/util/Map;)V"
        func state(_ words:[UInt16], flags:Int = 9, registers:Int = 2,
                   incoming:Int = 1, outgoing:Int = 0, tries:Int = 0,
                   debug:Int = 0, annotations:Int = 0) throws -> BinaryRuleBody.State {
            try BinaryRuleBody.classify(actualID:id,header:.init(flags:flags,registers:registers,
                incoming:incoming,outgoing:outgoing,tries:tries,debugInfo:debug,annotations:annotations),
                words:words) { _ in "Lexample/Target;->accept(Ljava/util/Map;)V" }
        }
        XCTAssertEqual(try state([0x0012,0x000e]),.confirmed)
        XCTAssertEqual(try state([0x000e],registers:1),.alreadyStub)
        XCTAssertEqual(try state([0x000e]),.confirmed)
        XCTAssertEqual(try state([0x0212,0x000e]),.needsSmali)
        XCTAssertEqual(try state([0x0028,0x000e]),.needsSmali)
        XCTAssertEqual(try state([0x000e,0x0000]),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],debug:1),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],annotations:1),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],tries:1),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],flags:0x29),.needsSmali)
        XCTAssertEqual(try state([0x0012,0x000e],incoming:0),.needsSmali)
        XCTAssertEqual(try state([0x1071,0,1,0x000e],outgoing:1),.confirmed)
        XCTAssertEqual(try state([0x0177,0,1,0x000e],outgoing:1),.confirmed)
        XCTAssertEqual(try state([0x2071,0,1,0x000e],outgoing:2),.needsSmali)
        XCTAssertEqual(try state([0x1071,0,2,0x000e],outgoing:1),.needsSmali)
        XCTAssertEqual(try state([0x1071,0,1,0x000e]),.needsSmali)
        XCTAssertEqual(BinaryRuleBody.argumentWidths("Lx;->f(J[D[[JLjava/lang/String;D)V"),[2,1,1,1,2])
    }

    func testForwardControlFlowAndFieldArrayRegisters() throws {
        let id = PrivacyProfile.metrica + "->reportAnr(Ljava/util/Map;)V"
        let header = BinaryRuleBody.Header(flags:9,registers:4,incoming:1,outgoing:0,tries:0,debugInfo:0,annotations:0)
        func state(_ words:[UInt16], type:String = "I") throws -> BinaryRuleBody.State {
            try BinaryRuleBody.classify(actualID:id,header:header,words:words,field:{ _ in "Lexample/Field;->value:"+type }) { _ in "" }
        }
        // if-eqz v0, +3; return-void; return-void.
        XCTAssertEqual(try state([0x0038,3,0x000e,0x000e]),.confirmed)
        XCTAssertEqual(try state([0x0038,1,0x000e,0x000e]),.needsSmali) // operand target
        XCTAssertEqual(try state([0x0038,4,0x000e,0x000e]),.needsSmali) // outside
        XCTAssertEqual(try state([0x0438,3,0x000e,0x000e]),.needsSmali) // register
        XCTAssertEqual(try state([0x0012,0xff28,0x000e]),.needsSmali) // back edge
        XCTAssertEqual(try state([0x0228,0x0012,0x000e]),.needsSmali) // dead code
        XCTAssertEqual(try state([0x0038,2,0x0012]),.needsSmali) // fall off end
        XCTAssertEqual(try state([0x1052,0,0x000e]),.confirmed) // iget v0,v1
        XCTAssertEqual(try state([0x1052,0,0x000e],type:"J"),.needsSmali)
        XCTAssertEqual(try state([0x0361,0,0x000e],type:"J"),.needsSmali) // wide v3 exceeds frame
        XCTAssertEqual(try state([0x0261,0,0x000e],type:"J"),.confirmed)
        XCTAssertEqual(try state([0x0044,0x0201,0x000e]),.confirmed)
        XCTAssertEqual(try state([0x0345,0x0201,0x000e]),.needsSmali)
        XCTAssertEqual(try state([0x1044,0x0201,0x000e]),.needsSmali)
        XCTAssertEqual(try state([0x0016,0,0x000e]),.confirmed)
        XCTAssertEqual(try state([0x0316,0,0x000e]),.needsSmali)
    }

    func testLoopsSwitchAndArrayPayloads() throws {
        let id = PrivacyProfile.metrica + "->reportAnr(Ljava/util/Map;)V"
        let header = BinaryRuleBody.Header(flags:9,registers:2,incoming:1,outgoing:0,tries:0,debugInfo:0,annotations:0)
        func state(_ words:[UInt16]) throws -> BinaryRuleBody.State {
            try BinaryRuleBody.classify(actualID:id,header:header,words:words) { _ in "" }
        }
        // 0: const; 1: if-eqz +3; 3: goto -3; 4: return.
        XCTAssertEqual(try state([0x0012,0x0038,3,0xfd28,0x000e]),.confirmed)
        XCTAssertEqual(try state([0x0012,0xff28]),.needsSmali)
        // 0: switch +6; 3: return; 4: return; 5: alignment;
        // 6: packed-switch payload with one case jumping to 4.
        let packed:[UInt16] = [0x002b,6,0,0x000e,0x000e,0,0x0100,1,0,0,4,0]
        XCTAssertEqual(try state(packed),.confirmed)
        var wrong = packed; wrong[10] = 1
        XCTAssertEqual(try state(wrong),.needsSmali) // branch into operand
        wrong = packed; wrong[10] = 6
        XCTAssertEqual(try state(wrong),.needsSmali) // branch into data
        wrong = packed; wrong[1] = 5
        XCTAssertEqual(try state(wrong),.needsSmali) // unaligned payload
        wrong = packed; wrong[0] = 0x002c
        XCTAssertEqual(try state(wrong),.needsSmali) // wrong payload kind
        // sparse-switch: one signed key and one case.
        let sparse:[UInt16] = [0x002c,6,0,0x000e,0x000e,0,0x0200,1,0xffff,0xffff,4,0]
        XCTAssertEqual(try state(sparse),.confirmed)
        // fill-array-data +4; return; one byte and its zero padding.
        let array:[UInt16] = [0x0026,4,0,0x000e,0x0300,1,1,0,42]
        XCTAssertEqual(try state(array),.confirmed)
        wrong = array; wrong[8] = 0x012a
        XCTAssertEqual(try state(wrong),.needsSmali)
        XCTAssertEqual(try state([0x000e,0,0x0100,1,0,0,1,0]),.needsSmali) // orphan
    }

    func testBoundedExceptionRegions() throws {
        let id = PrivacyProfile.metrica + "->reportAnr(Ljava/util/Map;)V"
        let header = BinaryRuleBody.Header(flags:9,registers:2,incoming:1,outgoing:0,tries:1,debugInfo:0,annotations:0)
        // 0: invoke-static {v1}, 3: return, 4: move-exception v0, 5: return.
        let callHeader = BinaryRuleBody.Header(flags:9,registers:2,incoming:1,outgoing:1,tries:1,debugInfo:0,annotations:0)
        let words:[UInt16] = [0x1071,0,1,0x000e,0x000d,0x000e]
        // try_item start=0, length=3, handler_off=1; one catch-all at 4.
        let bytes:[UInt8] = [0,0,0,0,3,0,1,0,1,0,4]
        func state(_ code:[UInt16], _ table:[UInt8]) throws -> BinaryRuleBody.State {
            try BinaryRuleBody.classify(actualID:id,header:callHeader,words:code,exceptions:{ layout in
                try MAXExceptionDEX.parse(table,body:layout) { _ in "Ljava/lang/Exception;" }
            }) { _ in "Lexample/Target;->accept(Ljava/util/Map;)V" }
        }
        XCTAssertEqual(try state(words,bytes),.confirmed)
        var wrong = bytes; wrong[10] = 1
        XCTAssertThrowsError(try state(words,wrong)) // handler in operand
        wrong = bytes; wrong[10] = 3
        XCTAssertEqual(try state(words,wrong),.needsSmali) // normal entry
        wrong = bytes; wrong[4] = 2
        XCTAssertThrowsError(try state(words,wrong)) // range ends in operand
        var bad = words; bad[4] = 0x0012
        XCTAssertEqual(try state(bad,bytes),.needsSmali) // no move-exception
        XCTAssertEqual(try BinaryRuleBody.classify(actualID:id,header:header,words:[0x000e]) { _ in "" },.needsSmali)
    }

    func testMobileVideoSelectionCoversAllCurrentCategories() throws {
        let selected = Set(ApplicationProfile.video.patches)
        let plan = try XCTUnwrap(Pipeline.mobileVideoSelection(profile:.video,selected:selected,universal:false,split:false))
        let scan = Engine.ScanPlan(selected:selected,structuralOnly:false)
        XCTAssertTrue(Set(plan.owners).isSuperset(of:scan.exactOwners.union(scan.listOwners)))
        XCTAssertTrue(Set(plan.owners).isSuperset(of:Set(ListFilterProfile.rules.flatMap(\.excluded))))
        XCTAssertEqual(Set(plan.flags),scan.candidateFlags)
        XCTAssertTrue(plan.references.contains("Landroid/content/pm/PackageManager;"))
        XCTAssertTrue(plan.references.contains("Landroid/os/Build;"))
        XCTAssertTrue(plan.references.contains("Lcom/vk/video/channel/channelscreen/ui/entity/ChannelTabType;"))
        XCTAssertNil(Pipeline.mobileVideoSelection(profile:.video,selected:selected,universal:true,split:false))
        XCTAssertNil(Pipeline.mobileVideoSelection(profile:.video,selected:selected.union([.music]),universal:false,split:false))
    }

    func testScalarRegisterFlowMergesBranchesAndLoops() {
        let h = BinaryRuleBody.Header(flags:9,registers:2,incoming:1,outgoing:0,tries:0,debugInfo:0,annotations:0)
        // v0 = 1; move v1,v0; return v1
        let linear = BinaryDEXRegisterFlow.inspect([0x1012,0x0101,0x010f],header:h)
        XCTAssertEqual(linear?.constantReads,2)
        XCTAssertEqual(linear?.maybeUndefinedReads,0)
        // v1 is a parameter. Only one branch initializes v0.
        let branch = BinaryDEXRegisterFlow.inspect([0x0138,3,0x1012,0x000f],header:h)
        XCTAssertEqual(branch?.maybeUndefinedReads,1)
        XCTAssertEqual(branch?.constantReads,0)
        // Both branches initialize v0 with the same literal.
        let same = BinaryDEXRegisterFlow.inspect([0x0138,4,0x1012,0x0228,0x1012,0x000f],header:h)
        XCTAssertEqual(same?.constantReads,1)
        XCTAssertEqual(same?.maybeUndefinedReads,0)
        let loop = BinaryDEXRegisterFlow.inspect([0x0012,0x0138,3,0xfd28,0x000f],header:h)
        XCTAssertEqual(loop?.constantReads,1)
        XCTAssertEqual(loop?.maybeUndefinedReads,0)
        XCTAssertNil(BinaryDEXRegisterFlow.inspect([0x0212,0x000e],header:h))
        XCTAssertNil(BinaryDEXRegisterFlow.inspect([0x0071,0,0,0x000e],header:h))
    }

    func testRegisterFlowWideFieldsArraysAndInvokes() {
        let h = BinaryRuleBody.Header(flags:9,registers:4,incoming:1,outgoing:2,tries:0,debugInfo:0,annotations:0)
        let wide = BinaryDEXRegisterFlow.inspect([0x0016,7,0x0104,0x0110],header:h)
        XCTAssertEqual(wide?.constantReads,4) // two words read by move-wide and return-wide
        XCTAssertEqual(wide?.maybeUndefinedReads,0)
        XCTAssertNil(BinaryDEXRegisterFlow.inspect([0x0316,7,0x000e],header:h))
        let fields = BinaryDEXRegisterFlow.inspect([0x3054,0,0x0011],header:h,field:{ _ in "LExample;->field:Ljava/lang/Object;" })
        XCTAssertEqual(fields?.maybeUndefinedReads,0)
        XCTAssertNil(BinaryDEXRegisterFlow.inspect([0x3054,0,0x0011],header:h,field:{ _ in "LExample;->field:J" }))
        // index = 0; aget v1,v3,v0; return v1
        let array = BinaryDEXRegisterFlow.inspect([0x0012,0x0144,0x0003,0x010f],header:h)
        XCTAssertEqual(array?.constantReads,1)
        XCTAssertEqual(array?.maybeUndefinedReads,0)
        let invoke:[UInt16] = [0x1012,0x2071,0,0x0030,0x010a,0x010f]
        let called = BinaryDEXRegisterFlow.inspect(invoke,header:h,resolve:{ _ in "LExample;->read(ILjava/lang/Object;)I" })
        XCTAssertEqual(called?.constantReads,1)
        XCTAssertEqual(called?.maybeUndefinedReads,0)
        XCTAssertNil(BinaryDEXRegisterFlow.inspect(invoke,header:h,resolve:{ _ in "LExample;->read(J)J" }))
        XCTAssertNil(BinaryDEXRegisterFlow.inspect([0x000a,0x000f],header:h))
        XCTAssertNil(BinaryDEXRegisterFlow.inspect([0x0338,5,0x0071,0,0,0x000a,0x000f],header:h,resolve:{ _ in "LExample;->read()I" }))
    }

    func testDirectWritePlanRequiresFullDigestsAndEligibleBodies() {
        let id = PrivacyProfile.metrica + "->reportAnr(Ljava/util/Map;)V"
        let rule = PrivacyProfile.resolve(id)!
        var audit = BinaryRuleAudit(expected:[rule.id],expectedPartitions:2)
        audit.partitions = 2
        audit.sites = [.init(ruleID:rule.id,actualID:id,dex:"classes.dex",flags:9,codeWords:2,
            state:"confirmed",inPlaceEligible:true)]
        XCTAssertNil(audit.writePlan(applied:[rule.patch]))
        audit.sourceHashes = ["classes.dex":String(repeating:"a",count:64),"classes2.dex":String(repeating:"b",count:64)]
        let plan = audit.writePlan(applied:[rule.patch])
        XCTAssertEqual(plan?["classes.dex"]?.methods,[id])
        XCTAssertEqual(plan?["classes2.dex"]?.methods,[])
        let mixed = audit.writePlan(applied:[rule.patch,.manifestPrivacy])
        XCTAssertEqual(mixed?["classes.dex"]?.methods,[id])
        XCTAssertNil(audit.writePlan(applied:[.manifestPrivacy]))
        audit.sites[0].inPlaceEligible = false
        XCTAssertNil(audit.writePlan(applied:[rule.patch]))
        audit.sites[0].inPlaceEligible = true
        audit.partitions = 1
        XCTAssertNil(audit.writePlan(applied:[rule.patch]))
    }

    func testRegisterFlowArithmeticAndSwitch() {
        let h = BinaryRuleBody.Header(flags:9,registers:4,incoming:0,outgoing:0,tries:0,debugInfo:0,annotations:0)
        // v0=1; v1=2; add-int v2,v0,v1; return v2
        let add = BinaryDEXRegisterFlow.inspect([0x1012,0x2112,0x0290,0x0100,0x020f],header:h)
        XCTAssertEqual(add?.constantReads,3)
        XCTAssertEqual(add?.maybeUndefinedReads,0)
        // rsub-int/lit8 v1,v0,3; result = 3-1
        let reverse = BinaryDEXRegisterFlow.inspect([0x1012,0x01d9,0x0300,0x010f],header:h)
        XCTAssertEqual(reverse?.constantReads,2)
        // divide by zero: unknown value, not a crash or a known constant.
        let zero = BinaryDEXRegisterFlow.inspect([0x1012,0x01db,0,0x010f],header:h)
        XCTAssertEqual(zero?.constantReads,1)
        let undef = BinaryDEXRegisterFlow.inspect([0x0190,0,0x010f],header:h)
        XCTAssertEqual(undef?.maybeUndefinedReads,3)
        // const-wide; add-long v2,v0,v0; return-wide v2
        let wide = BinaryDEXRegisterFlow.inspect([0x0016,7,0x029b,0,0x0210],header:h)
        XCTAssertEqual(wide?.constantReads,4)
        XCTAssertEqual(wide?.maybeUndefinedReads,0)
        XCTAssertNil(BinaryDEXRegisterFlow.inspect([0x039b,0,0x0310],header:h))
        let switchCode:[UInt16] = [0x0012,0x002b,5,0,0x000f,0x000f,0x0100,1,0,0,4,0]
        let flow = BinaryDEXRegisterFlow.inspect(switchCode,header:h)
        XCTAssertEqual(flow?.constantReads,3)
        XCTAssertEqual(flow?.reachableInstructions,4)
    }

    func testIncompleteAuditNeverReportsAbsence() {
        var audit = BinaryRuleAudit(expected: ["rule"], expectedPartitions: 2)
        audit.partitions = 1
        XCTAssertFalse(audit.complete)
        XCTAssertTrue(audit.missing.isEmpty)
        audit.partitions = 2
        XCTAssertTrue(audit.complete)
        XCTAssertEqual(audit.missing, ["rule"])
        audit.error = "invalid"
        XCTAssertTrue(audit.missing.isEmpty)
    }

    func testUnsupportedMixedCategoryDoesNotUseReviewedPath() {
        XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile: .vk, selected: [.telemetry,.music],
            analysis: true, universal: false, split: false))
        XCTAssertNil(Pipeline.selectiveAnalysisOwners(profile: .vk, selected: [.telemetry],
            analysis: false, universal: false, split: false))
    }
}
