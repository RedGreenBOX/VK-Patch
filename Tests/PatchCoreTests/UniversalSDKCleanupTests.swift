import XCTest
@testable import PatchCore
final class UniversalSDKCleanupTests: XCTestCase {
    func testChainsCyclesSingletonsAndRetainedEdges() {
        let graph: [String:Set<String>] = [
            "a":["b"],"b":["c"],"c":["b","root"],"solo":[],
            "root":[],"x":["missing"],"blocked":[],"fromRoot":["blocked"]
        ]
        let families = graph.mapValues { _ in "SDK" }
        let sizes = graph.mapValues { _ in UInt64(10) }
        let result = UniversalSDKCleanup.analyze(graph:graph,families:families,sizes:sizes,
            protected:["root","fromRoot"],external:[],graphComplete:true,binaryComplete:true,externalDynamic:0)
        XCTAssertEqual(result.consideredClasses,6)
        XCTAssertEqual(result.groups,4)
        XCTAssertEqual(result.eligibleGroups,2)
        XCTAssertEqual(result.eligibleClasses,4)
        XCTAssertEqual(result.eligibleSmaliBytes,40)
        XCTAssertEqual(result.blockedIncoming,1)
        XCTAssertEqual(result.blockedUnknown,1)
        XCTAssertEqual(result.batches.first?.members,["a","b","c"])
        XCTAssertEqual(result.batches.first?.outgoingToRetained,1)
        XCTAssertEqual(result.batches.first?.internalEdges,3)
    }

    func testBlockedExamplesPreserveAllReasonsAndWitnesses() {
        let graph: [String:Set<String>] = ["root":["a"],"a":["b","missingA"],"b":["a","missingB"]]
        let families = graph.mapValues { _ in "SDK" }
        let sizes = graph.mapValues { _ in UInt64(3*1024*1024) }
        let result = UniversalSDKCleanup.analyze(graph:graph,families:families,sizes:sizes,
            protected:["root"],external:[],graphComplete:true,binaryComplete:false,externalDynamic:1)
        XCTAssertEqual(result.groups,1)
        XCTAssertEqual(result.blockedIncoming,1)
        XCTAssertEqual(result.blockedUnknown,0)
        XCTAssertEqual(result.eligibleGroups,0)
        let example = result.blockedExamples?.first
        XCTAssertEqual(example?.members,["a","b"])
        XCTAssertEqual(example?.reasons.count,5)
        XCTAssertEqual(example?.incomingExamples.first?.from,"root")
        XCTAssertEqual(example?.incomingExamples.first?.to,"a")
        XCTAssertEqual(example?.missingExamples.map(\.to),["missingA","missingB"])
    }

    func testCoverageAndByteLimits() {
        let graph: [String:Set<String>] = ["a":["b"],"b":[]]
        let families = graph.mapValues { _ in "SDK" }
        let sizes = graph.mapValues { _ in UInt64(3*1024*1024) }
        let large = UniversalSDKCleanup.analyze(graph:graph,families:families,sizes:sizes,
            protected:[],external:[],graphComplete:true,binaryComplete:true,externalDynamic:0)
        XCTAssertEqual(large.blockedSize,1)
        XCTAssertEqual(large.eligibleGroups,0)
        let incomplete = UniversalSDKCleanup.analyze(graph:graph,families:families,sizes:sizes,
            protected:[],external:[],graphComplete:true,binaryComplete:false,externalDynamic:1)
        XCTAssertEqual(incomplete.blockedCoverage,1)
        XCTAssertTrue(incomplete.batches.isEmpty)
        let missing = UniversalSDKCleanup.analyze(graph:graph,families:families,sizes:[:],
            protected:[],external:[],graphComplete:true,binaryComplete:true,externalDynamic:0)
        XCTAssertTrue(missing.limited)
        XCTAssertTrue(missing.batches.isEmpty)
    }
}
