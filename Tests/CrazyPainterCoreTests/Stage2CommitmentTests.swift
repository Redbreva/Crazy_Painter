import XCTest
@testable import CrazyPainterCore

final class Stage2CommitmentTests: XCTestCase {
    func testOuterCellCommitmentBlocksOtherCellsUntilFinished() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        var rules = StageRuleEngine(stageKind: .stage2Roller)

        // Bottom-left corner cell (adjacent to only 1 cell on its outer bottom edge)
        let cellA = board.cells.first { $0.column == 0 && $0.row == 0 }!
        let cellB = board.cells.first { $0.column == 4 && $0.row == 3 }!

        let outerEdgeA = cellA.boundaryEdges.first { board.edge($0).adjacentCells.count == 1 }!
        let outerEdgeB = cellB.boundaryEdges.first { board.edge($0).adjacentCells.count == 1 }!

        // Start painting outerEdgeA -> commits strictly to cellA
        let eA = board.edge(outerEdgeA)
        _ = rules.applyTraversal(
            segments: [TraversalSegment(edgeID: outerEdgeA, fromNode: eA.nodeA, toNode: eA.nodeB, startT: 0, endT: 1, arrivedAtNode: eA.nodeB)],
            on: &board
        )
        XCTAssertEqual(rules.committedCandidates, [cellA.id])

        // Try painting an edge belonging solely to cellB -> must be blocked and remain unpainted
        let eB = board.edge(outerEdgeB)
        let blockedResult = rules.applyTraversal(
            segments: [TraversalSegment(edgeID: outerEdgeB, fromNode: eB.nodeA, toNode: eB.nodeB, startT: 0, endT: 1, arrivedAtNode: eB.nodeB)],
            on: &board
        )
        XCTAssertTrue(blockedResult.commitmentBlocked)
        XCTAssertEqual(board.edge(outerEdgeB).paintState, .unpainted)

        // Finish remaining edges of cellA -> fills cellA, awards exact stage2Points, clears commitment
        var totalCompletedPoints = 0
        for eid in cellA.boundaryEdges where eid != outerEdgeA {
            let e = board.edge(eid)
            let res = rules.applyTraversal(
                segments: [TraversalSegment(edgeID: eid, fromNode: e.nodeA, toNode: e.nodeB, startT: 0, endT: 1, arrivedAtNode: e.nodeB)],
                on: &board
            )
            for c in res.completedCells where c.cellID == cellA.id {
                totalCompletedPoints += c.points
            }
        }
        XCTAssertTrue(board.cell(cellA.id).isFilled)
        XCTAssertEqual(totalCompletedPoints, cellA.stage2Points)
        XCTAssertTrue(rules.committedCandidates.isEmpty)

        // Now outerEdgeB is allowed
        let resB = rules.applyTraversal(
            segments: [TraversalSegment(edgeID: outerEdgeB, fromNode: eB.nodeA, toNode: eB.nodeB, startT: 0, endT: 1, arrivedAtNode: eB.nodeB)],
            on: &board
        )
        XCTAssertFalse(resB.commitmentBlocked)
        XCTAssertEqual(board.edge(outerEdgeB).paintState, .painted)
    }

    func testSharedInteriorEdgeDisambiguatesAndNoSoftlock() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        var rules = StageRuleEngine(stageKind: .stage2Roller)

        // Find a shared edge between two unfilled cells
        let sharedEdge = board.edges.first { $0.adjacentCells.count == 2 }!
        let cell0 = sharedEdge.adjacentCells[0]
        let cell1 = sharedEdge.adjacentCells[1]

        let res0 = rules.applyTraversal(
            segments: [TraversalSegment(edgeID: sharedEdge.id, fromNode: sharedEdge.nodeA, toNode: sharedEdge.nodeB, startT: 0, endT: 1, arrivedAtNode: sharedEdge.nodeB)],
            on: &board
        )
        XCTAssertFalse(res0.commitmentBlocked)
        XCTAssertEqual(rules.committedCandidates, Set([cell0, cell1]))

        // Pick an edge that belongs ONLY to cell0 (not cell1) to narrow commitment to cell0
        let cell0Exclusive = board.cell(cell0).boundaryEdges.first { !board.cell(cell1).boundaryEdges.contains($0) }!
        let e0 = board.edge(cell0Exclusive)
        _ = rules.applyTraversal(
            segments: [TraversalSegment(edgeID: cell0Exclusive, fromNode: e0.nodeA, toNode: e0.nodeB, startT: 0, endT: 1, arrivedAtNode: e0.nodeB)],
            on: &board
        )
        XCTAssertEqual(rules.committedCandidates, [cell0])

        // Finish cell0
        for eid in board.cell(cell0).boundaryEdges where board.edge(eid).paintState == .unpainted {
            let e = board.edge(eid)
            _ = rules.applyTraversal(
                segments: [TraversalSegment(edgeID: eid, fromNode: e.nodeA, toNode: e.nodeB, startT: 0, endT: 1, arrivedAtNode: e.nodeB)],
                on: &board
            )
        }
        XCTAssertTrue(board.cell(cell0).isFilled)
        XCTAssertTrue(rules.committedCandidates.isEmpty)

        // Verify completing all remaining edges of the entire board never deadlocks
        for cell in board.cells where !cell.isFilled {
            for eid in cell.boundaryEdges where board.edge(eid).paintState == .unpainted {
                let e = board.edge(eid)
                let r = rules.applyTraversal(
                    segments: [TraversalSegment(edgeID: eid, fromNode: e.nodeA, toNode: e.nodeB, startT: 0, endT: 1, arrivedAtNode: e.nodeB)],
                    on: &board
                )
                XCTAssertFalse(r.commitmentBlocked, "Painting committed cell edges must never be blocked")
            }
        }
        XCTAssertTrue(board.allCellsFilled)
    }
}
