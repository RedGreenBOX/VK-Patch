import XCTest
@testable import PatchCore
final class UniversalSDKGroupsTests:XCTestCase {
    func testCyclesAndExternalDependencies() {
        let graph:[String:Set<String>] = ["A":["B"],"B":["A","C"],"C":["D"],"D":["C"],"E":["A"],"F":["G"],"G":["F"]]
        let families = ["A":"analytics","B":"analytics","C":"crashes","D":"crashes","E":"analytics","F":"telemetry","G":"telemetry"]
        let audit = UniversalSDKGroups.analyze(graph:graph,families:families,roots:["application":["E"]],
            reachable:["E","A","B","C","D"],externalDynamic:0,binaryComplete:true,graphComplete:true)
        XCTAssertEqual(audit.components,4)
        XCTAssertEqual(audit.cyclicGroups,3)
        XCTAssertEqual(audit.cyclicClasses,6)
        XCTAssertEqual(audit.reviewGroups,1)
        XCTAssertEqual(audit.examples.first?.members,["F","G"])
        let a = audit.examples.first { $0.members == ["A","B"] }
        XCTAssertEqual(a?.incomingEdges,1)
        XCTAssertEqual(a?.outgoingEdges,1)
        XCTAssertEqual(a?.internalEdges,2)
        XCTAssertEqual(a?.reachable,true)
    }
    func testRootsUnresolvedAndBudgets() {
        let graph:[String:Set<String>] = ["A":["B","missing"],"B":["A"]]
        let audit = UniversalSDKGroups.analyze(graph:graph,families:[:],roots:["manifest":["B"]],reachable:["A","B"],
            externalDynamic:0,binaryComplete:true,graphComplete:true)
        XCTAssertEqual(audit.examples.first?.rootReasons,["manifest"])
        XCTAssertEqual(audit.examples.first?.unresolvedEdges,1)
        XCTAssertEqual(audit.reviewGroups,0)
        let incomplete = UniversalSDKGroups.analyze(graph:graph,families:[:],roots:[:],reachable:[],
            externalDynamic:1,binaryComplete:false,graphComplete:true)
        XCTAssertNil(incomplete.reviewGroups)
        XCTAssertFalse(incomplete.examples.first?.reviewOnly ?? true)
        let limited = UniversalSDKGroups.analyze(graph:graph,families:[:],roots:[:],reachable:[],
            externalDynamic:0,binaryComplete:true,graphComplete:true,edgeBudget:1)
        XCTAssertTrue(limited.limited)
        XCTAssertTrue(limited.examples.isEmpty)
    }
    func testDeepChainDoesNotUseRecursion() {
        var graph: [String: Set<String>] = [:]
        graph.reserveCapacity(10000)
        for i in 0..<10000 {
            let edges: Set<String> = i == 9999 ? [] : [String(i + 1)]
            graph[String(i)] = edges
        }
        let audit = UniversalSDKGroups.analyze(graph:graph,families:[:],roots:[:],reachable:[],
            externalDynamic:0,binaryComplete:true,graphComplete:true)
        XCTAssertEqual(audit.components,10000)
        XCTAssertEqual(audit.cyclicGroups,0)
    }
}
