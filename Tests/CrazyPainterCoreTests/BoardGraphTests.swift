import XCTest
@testable import CrazyPainterCore

final class BoardGraphTests: XCTestCase {
    func testStaggeredTopologyAndEulerInvariant() {
        for variant in [0, 1] {
            let board = BoardGraph.staggeredClassic(variant: variant)
            XCTAssertEqual(board.cornerCellIDs.count, 4, "Board variant \(variant) must have exactly 4 corners")
            let columns = Set(board.cells.map(\.column))
            XCTAssertEqual(columns, [0, 1, 2, 3, 4], "Board must have 5 columns")

            // Planar Euler invariant V - E + F = 2 (F = cells + 1 outer face)
            let v = board.nodes.count
            let e = board.edges.count
            let f = board.cells.count + 1
            XCTAssertEqual(v - e + f, 2, "Euler formula V - E + F == 2 failed for variant \(variant)")

            // Bidirectional consistency between cell.boundaryEdges and edge.adjacentCells
            for cell in board.cells {
                XCTAssertGreaterThanOrEqual(cell.boundaryEdges.count, 4)
                for edgeID in cell.boundaryEdges {
                    XCTAssertTrue(board.edge(edgeID).adjacentCells.contains(cell.id))
                }
            }
            for edge in board.edges {
                XCTAssertTrue((1...2).contains(edge.adjacentCells.count))
                XCTAssertGreaterThanOrEqual(edge.dots.count, 1)
                for cellID in edge.adjacentCells {
                    XCTAssertTrue(board.cell(cellID).boundaryEdges.contains(edge.id))
                }
            }
            for node in board.nodes {
                XCTAssertTrue(node.hasDot)
            }

            // Graph connectivity BFS from node 0
            var visited: Set<NodeID> = [board.nodes[0].id]
            var queue: [NodeID] = [board.nodes[0].id]
            while !queue.isEmpty {
                let cur = queue.removeFirst()
                for link in board.node(cur).neighbors.values {
                    if !visited.contains(link.node) {
                        visited.insert(link.node)
                        queue.append(link.node)
                    }
                }
            }
            XCTAssertEqual(visited.count, board.nodes.count, "All nodes must be reachable")
        }
    }

    func testPartialEdgePaintingAndStage1CellFill() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        var rules = StageRuleEngine(stageKind: .stage1Monkey)

        // Pick bottom-left corner cell (col 0, row 0)
        let targetCell = board.cells.first { $0.column == 0 && $0.row == 0 }!
        let boundary = Array(targetCell.boundaryEdges)
        XCTAssertEqual(boundary.count, 4)

        // Paint first 3 edges completely, and the 4th edge half from A and half from B
        for eid in boundary.dropLast() {
            let e = board.edge(eid)
            let seg = TraversalSegment(edgeID: eid, fromNode: e.nodeA, toNode: e.nodeB, startT: 0, endT: 1, arrivedAtNode: e.nodeB)
            let res = rules.applyTraversal(segments: [seg], on: &board)
            XCTAssertTrue(res.completedCells.isEmpty)
            XCTAssertFalse(board.cell(targetCell.id).isFilled)
        }

        let lastID = boundary.last!
        let lastEdge = board.edge(lastID)

        // Half from A
        let segA = TraversalSegment(edgeID: lastID, fromNode: lastEdge.nodeA, toNode: lastEdge.nodeB, startT: 0, endT: 0.5, arrivedAtNode: nil)
        let resA = rules.applyTraversal(segments: [segA], on: &board)
        XCTAssertGreaterThan(resA.paintPointsEarned, 0)
        XCTAssertEqual(board.edge(lastID).paintState, .unpainted)
        XCTAssertFalse(board.cell(targetCell.id).isFilled)

        // Half from B completes the edge and fills the cell
        let segB = TraversalSegment(edgeID: lastID, fromNode: lastEdge.nodeB, toNode: lastEdge.nodeA, startT: 0, endT: 0.55, arrivedAtNode: nil)
        let resB = rules.applyTraversal(segments: [segB], on: &board)
        XCTAssertEqual(board.edge(lastID).paintState, .painted)
        XCTAssertTrue(board.cell(targetCell.id).isFilled)
        XCTAssertEqual(resB.completedCells.map(\.cellID), [targetCell.id])
    }

    func testReversingMidEdgeDoesNotAutoCompleteEdge() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        var rules = StageRuleEngine(stageKind: .stage1Monkey)

        // Start at (gridX: 0, gridY: 0) moving right along bottom-left horizontal edge (length 160)
        var pos = board.initialPosition(fromGridX: 0, gridY: 0, direction: .right)
        var dir = Direction.right
        let edgeID = pos.edgeID

        // Walk 30% (~48 units) toward nodeB
        let out1 = RailMover.advance(position: pos, currentDirection: dir, distance: 48.0, board: board, requestedDirection: .right)
        _ = rules.applyTraversal(segments: out1.segments, on: &board)
        pos = out1.position
        dir = out1.direction

        XCTAssertEqual(board.edge(edgeID).paintState, .unpainted)
        XCTAssertLessThan(board.edge(edgeID).paintedFraction, 0.40)

        // Reverse back to nodeA (48 units left)
        let out2 = RailMover.advance(position: pos, currentDirection: dir, distance: 48.0, board: board, requestedDirection: .left)
        _ = rules.applyTraversal(segments: out2.segments, on: &board)

        XCTAssertEqual(board.edge(edgeID).paintState, .unpainted)
        XCTAssertLessThan(board.edge(edgeID).paintedFraction, 0.40)
        for cellID in board.edge(edgeID).adjacentCells {
            XCTAssertFalse(board.cell(cellID).isFilled)
        }
    }

    func testLateTurnSnapBackDoesNotAutoCompleteEdge() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        var rules = StageRuleEngine(stageKind: .stage1Monkey)

        // Start at (gridX: 0, gridY: 0) moving right 8 units (5% of 160-unit edge)
        var pos = board.initialPosition(fromGridX: 0, gridY: 0, direction: .right)
        let edgeID = pos.edgeID
        let out1 = RailMover.advance(position: pos, currentDirection: .right, distance: 8.0, board: board, requestedDirection: .right)
        _ = rules.applyTraversal(segments: out1.segments, on: &board)
        pos = out1.position

        // Request perpendicular turn (.up) available at nodeA -> snaps back cleanly without completing edgeID
        let out2 = RailMover.advance(position: pos, currentDirection: out1.direction, distance: 12.0, board: board, requestedDirection: .up)
        _ = rules.applyTraversal(segments: out2.segments, on: &board)

        XCTAssertNotEqual(out2.position.edgeID, edgeID)
        XCTAssertEqual(out2.direction, .up)
        XCTAssertEqual(board.edge(edgeID).paintState, .unpainted)
        XCTAssertLessThanOrEqual(board.edge(edgeID).paintedFraction, 0.10)
    }

    func testEarlyBufferedTurnReachesEndBeforeCompleting() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        var rules = StageRuleEngine(stageKind: .stage1Monkey)

        // Walk from nodeA along bottom-left horizontal edge (length 160) up to 15 units before nodeB
        var pos = board.initialPosition(fromGridX: 0, gridY: 0, direction: .right)
        let edgeID = pos.edgeID
        let edgeLen = board.edge(edgeID).length
        let out0 = RailMover.advance(position: pos, currentDirection: .right, distance: edgeLen - 15.0, board: board, requestedDirection: .right)
        _ = rules.applyTraversal(segments: out0.segments, on: &board)
        pos = out0.position

        // Advance only 5 units while holding perpendicular .up -> must NOT teleport to nodeB
        let out1 = RailMover.advance(position: pos, currentDirection: out0.direction, distance: 5.0, board: board, requestedDirection: .up)
        _ = rules.applyTraversal(segments: out1.segments, on: &board)

        XCTAssertEqual(out1.position.edgeID, edgeID)
        XCTAssertEqual(board.edge(edgeID).paintState, .unpainted)
        XCTAssertEqual(out1.position.t, (edgeLen - 10.0) / edgeLen, accuracy: 0.001)

        // Advance another 15 units -> reaches nodeB (completing edgeID) and turns .up
        let out2 = RailMover.advance(position: out1.position, currentDirection: out1.direction, distance: 15.0, board: board, requestedDirection: .up)
        _ = rules.applyTraversal(segments: out2.segments, on: &board)

        XCTAssertEqual(board.edge(edgeID).paintState, .painted)
        XCTAssertNotEqual(out2.position.edgeID, edgeID)
        XCTAssertEqual(out2.direction, .up)
    }

    func testNearCornerReversalAndPassingCornerClosesGapAndFillsCell() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        var rules = StageRuleEngine(stageKind: .stage1Monkey)

        // Top-left cell (col 0, row 3): nodes (0,9)-(0,12)-(2,12)-(2,9)
        let topLeftCell = board.cells.first { $0.column == 0 && $0.row == 3 }!
        let leftNodeBottom = board.node(gridX: 0, gridY: 9)!
        let leftEdgeID = leftNodeBottom.neighbors[.up]!.edge
        let bottomEdgeLink = leftNodeBottom.neighbors[.right]!

        // Collect all beads on the top and right sides (leaving (0,9) and bottomEdge uncollected)
        for eid in topLeftCell.boundaryEdges where eid != leftEdgeID && eid != bottomEdgeLink.edge {
            let e = board.edge(eid)
            let seg = TraversalSegment(edgeID: eid, fromNode: e.nodeA, toNode: e.nodeB, startT: 0, endT: 1, arrivedAtNode: e.nodeB)
            _ = rules.applyTraversal(segments: [seg], on: &board)
        }
        XCTAssertFalse(board.cell(topLeftCell.id).isFilled)
        XCTAssertTrue(board.node(leftNodeBottom.id).hasDot)

        // Walk leftEdge down from (0,12) to 9 units above (0,9) -> leaves (0,9) bead uncollected so leftEdge & cell stay incomplete
        let leftLen = board.edge(leftEdgeID).length // 144
        let stopT = (leftLen - 9.0) / leftLen
        let topNode = board.node(gridX: 0, gridY: 12)!
        let partialSeg = TraversalSegment(edgeID: leftEdgeID, fromNode: topNode.id, toNode: leftNodeBottom.id, startT: 0, endT: stopT, arrivedAtNode: nil)
        _ = rules.applyTraversal(segments: [partialSeg], on: &board)
        XCTAssertEqual(board.edge(leftEdgeID).paintState, .unpainted)
        XCTAssertFalse(board.cell(topLeftCell.id).isFilled)

        // Now traverse horizontally into (0,9) along the bottom horizontal edge of topLeftCell -> collects (0,9)'s bead, completes both edges, and fills the cell!
        let horizSeg = TraversalSegment(edgeID: bottomEdgeLink.edge, fromNode: bottomEdgeLink.node, toNode: leftNodeBottom.id, startT: 0, endT: 1, arrivedAtNode: leftNodeBottom.id)
        let res = rules.applyTraversal(segments: [horizSeg], on: &board)

        XCTAssertEqual(board.edge(leftEdgeID).paintState, .painted)
        XCTAssertTrue(board.cell(topLeftCell.id).isFilled)
        XCTAssertEqual(res.completedCells.map(\.cellID), [topLeftCell.id])
    }

    func testDiscreteBeadPickupAccuracy() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        let leftNodeBottom = board.node(gridX: 0, gridY: 9)!
        let leftNodeTop = board.node(gridX: 0, gridY: 12)!
        let leftEdgeID = leftNodeBottom.neighbors[.up]!.edge

        // Edge has 4 interior dots at 0.2, 0.4, 0.6, 0.8. Walking [0, 0.5] collects 0.2 & 0.4 only.
        let collected1 = board.edges[leftEdgeID.rawValue].collectDots(fromNode: leftNodeTop.id, startT: 0.0, endT: 0.5)
        XCTAssertEqual(collected1, 2)
        XCTAssertFalse(board.edges[leftEdgeID.rawValue].allInteriorDotsCollected)
        XCTAssertFalse(board.isEdgeCompletelyCleared(leftEdgeID))

        // Walking [0.5, 1.0] collects 0.6 & 0.8; clearing both endpoint nodes completes the edge.
        let collected2 = board.edges[leftEdgeID.rawValue].collectDots(fromNode: leftNodeTop.id, startT: 0.5, endT: 1.0)
        XCTAssertEqual(collected2, 2)
        XCTAssertTrue(board.edges[leftEdgeID.rawValue].allInteriorDotsCollected)
        XCTAssertFalse(board.isEdgeCompletelyCleared(leftEdgeID))

        board.nodes[leftNodeTop.id.rawValue].hasDot = false
        board.nodes[leftNodeBottom.id.rawValue].hasDot = false
        XCTAssertTrue(board.isEdgeCompletelyCleared(leftEdgeID))
    }
}
