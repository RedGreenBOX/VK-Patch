import XCTest
@testable import PatchCore
final class UniversalSDKRootPathsTests:XCTestCase {
    func testShortestPathAndStableRootChoice() {
        let graph:[String:Set<String>] = ["A":["C"],"B":["C"],"C":["D"],"D":["C"],"unused":[]]
        let result = UniversalSDKRootPaths.analyze(graph:graph,roots:["manifest":["B"],"app":["A"],"native":["A"]],
            expected:["A","B","C","D"],graphComplete:true)
        XCTAssertFalse(result.limited)
        XCTAssertEqual(result.direct,2)
        XCTAssertEqual(result.indirect,2)
        XCTAssertEqual(result.maxHops,2)
        XCTAssertEqual(result.examples.first?.path,["A","C","D"])
        XCTAssertEqual(result.examples.first?.reasons,["app","native"])
    }
    func testIncompleteAndMismatchedGraph() {
        let graph:[String:Set<String>] = ["A":["B"],"B":[]]
        for result in [
            UniversalSDKRootPaths.analyze(graph:graph,roots:["app":["A"]],expected:["A"],graphComplete:true),
            UniversalSDKRootPaths.analyze(graph:graph,roots:["app":["A"]],expected:["A","B"],graphComplete:false),
            UniversalSDKRootPaths.analyze(graph:graph,roots:["app":["A"]],expected:["A","B"],graphComplete:true,edgeBudget:0)
        ] {
            XCTAssertTrue(result.limited)
            XCTAssertTrue(result.examples.isEmpty)
        }
    }
    func testLongPathBounded() {
        var graph: [String: Set<String>] = [:]
        graph.reserveCapacity(1000)
        for i in 0..<1000 {
            let edges: Set<String> = i == 999 ? [] : [String(i + 1)]
            graph[String(i)] = edges
        }
        let result = UniversalSDKRootPaths.analyze(graph:graph,roots:["app":["0"]],expected:Set(graph.keys),graphComplete:true)
        XCTAssertEqual(result.maxHops,999)
        XCTAssertEqual(result.examples.first?.target,"999")
        XCTAssertEqual(result.examples.first?.root,"0")
        XCTAssertEqual(result.examples.first?.truncated,true)
        XCTAssertLessThanOrEqual(result.examples.count,64)
    }
}
