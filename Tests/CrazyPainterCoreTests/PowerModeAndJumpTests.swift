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

    func testJumpLeavesTheRailAndComesBack() {
        let engine = GameEngine(highScoreStore: HighScoreStore(fileURL: nil), seed: 42)
        engine.startNewGame()
        while engine.screen != .playing { engine.step(dt: GameConfig.fixedDeltaTime, input: PlayerInput()) }
        XCTAssertEqual(engine.player.jumpHeight, 0)
        XCTAssertTrue(engine.triggerJump())
        var highest = 0.0
        while engine.player.isJumping {
            highest = max(highest, engine.player.jumpHeight)
            engine.step(dt: GameConfig.fixedDeltaTime, input: PlayerInput())
        }
        XCTAssertEqual(highest, 1, accuracy: 0.001)
        XCTAssertEqual(engine.player.jumpHeight, 0)
    }

    /// Over many games, jumping whenever an enemy is close: nobody is caught in the air or on landing.
    func testJumpsClearTheEnemyAndLandSafely() {
        var jumps = 0, passed = 0, caughtLanding = 0
        for seed in 1 ... 60 {
            let engine = GameEngine(highScoreStore: HighScoreStore(fileURL: nil), seed: UInt64(seed))
            var rng = SeededRNG(seed: UInt64(seed) &* 77)
            engine.startNewGame()
            var way = Direction.right, sinceLanding = 99.0
            for tick in 0 ..< 60 * 60 {
                guard engine.lives > 0 else { break }
                if tick % 40 == 0 { way = [.left, .right, .up, .down][rng.nextInt(in: 0 ... 3)] }
                let near = engine.enemies.contains { $0.mode == .chasing && engine.board.worldPosition(of: $0.rail).distance(to: engine.board.worldPosition(of: engine.player.rail)) < 70 }
                let wasPlaying = engine.screen == .playing, wasUp = engine.player.isJumping
                if wasPlaying, near, engine.triggerJump() { jumps += 1 }
                engine.step(dt: GameConfig.fixedDeltaTime, input: PlayerInput(heldDirection: way))
                if engine.player.isJumping {
                    sinceLanding = 0
                    if engine.enemies.contains(where: { $0.mode == .chasing && engine.board.worldPosition(of: $0.rail).distance(to: engine.board.worldPosition(of: engine.player.rail)) < GameConfig.collisionRadius }) {
                        passed += 1
                        XCTAssertEqual(engine.screen, .playing)
                    }
                } else { sinceLanding += GameConfig.fixedDeltaTime }
                if wasPlaying, engine.screen != .playing, case .lifeLost = engine.screen, wasUp || sinceLanding < 0.3 { caughtLanding += 1 }
            }
        }
        print("jumps \(jumps), ticks over an enemy \(passed), caught landing \(caughtLanding)")
        XCTAssertGreaterThan(passed, 100)
        XCTAssertEqual(caughtLanding, 0)
    }
}
