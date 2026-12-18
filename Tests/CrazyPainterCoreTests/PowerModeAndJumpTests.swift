import XCTest
@testable import CrazyPainterCore

final class PowerModeAndJumpTests: XCTestCase {
    func testFourCornerCompletionTriggersPowerModeOnce() {
        var board = BoardGraph.staggeredClassic(variant: 0)
        var rules = StageRuleEngine(stageKind: .stage1Monkey)

        XCTAssertEqual(board.cornerCellIDs.count, 4)

        var powerTriggerCount = 0
        for (idx, cornerID) in board.cornerCellIDs.enumerated() {
            for eid in board.cell(cornerID).boundaryEdges where board.edge(eid).paintState == .unpainted {
                let e = board.edge(eid)
                let res = rules.applyTraversal(
                    segments: [TraversalSegment(edgeID: eid, fromNode: e.nodeA, toNode: e.nodeB, startT: 0, endT: 1, arrivedAtNode: e.nodeB)],
                    on: &board
                )
                if res.triggeredPowerMode {
                    powerTriggerCount += 1
                    XCTAssertEqual(idx, 3, "Power mode should trigger only when the 4th corner completes")
                }
            }
        }
        XCTAssertEqual(powerTriggerCount, 1)
        XCTAssertTrue(board.allCornersFilled)
    }

    func testJumpChargesAndVulnerabilityLifecycleInEngine() {
        let engine = GameEngine(highScoreStore: HighScoreStore(fileURL: nil), seed: 42)
        engine.startNewGame()

        // Step past stage intro
        for _ in 0..<100 {
            engine.step(dt: GameConfig.fixedDeltaTime, input: PlayerInput())
        }
        guard case .playing = engine.screen else {
            return XCTFail("Expected engine to be in .playing state")
        }

        XCTAssertEqual(engine.player.jumpCharges, 3)

        // Trigger 3 jumps, waiting for each jump timer to finish
        for expectedRemaining in [2, 1, 0] {
            XCTAssertTrue(engine.triggerJump())
            XCTAssertEqual(engine.player.jumpCharges, expectedRemaining)
            XCTAssertTrue(engine.player.isInvulnerable)
            for _ in 0..<90 {
                engine.step(dt: GameConfig.fixedDeltaTime, input: PlayerInput())
            }
            XCTAssertFalse(engine.player.isJumping)
        }

        // 4th jump must be rejected
        XCTAssertFalse(engine.triggerJump())
        XCTAssertEqual(engine.player.jumpCharges, 0)
    }
}
