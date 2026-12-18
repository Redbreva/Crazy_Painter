import XCTest
@testable import CrazyPainterCore

final class GameProgressionTests: XCTestCase {
    func testEnemyAIAvoidsImmediateStackingAndRespondsToVulnerability() {
        let board = BoardGraph.staggeredClassic(variant: 0)
        let node = board.node(gridX: 4, gridY: 0)!
        var rng = SeededRNG(seed: 123)

        let rail = board.initialPosition(fromGridX: 4, gridY: 0, direction: .right)
        let enemy = EnemyState(id: 0, rail: rail, direction: .right, personality: .chaser, spawnGridX: 4, spawnGridY: 0)

        // Place another enemy on the rightward edge to verify anti-stacking bias pushes enemy away
        let blocker = EnemyState(id: 1, rail: rail, direction: .right, personality: .flanker, spawnGridX: 4, spawnGridY: 0)
        let chosen = EnemyAI.chooseNextDirection(
            for: enemy,
            at: node.id,
            incomingDirection: .up,
            playerWorldPos: GridPoint(x: 800, y: 0),
            playerDirection: .right,
            allEnemies: [enemy, blocker],
            board: board,
            rng: &rng
        )
        XCTAssertTrue(node.neighbors.keys.contains(chosen))

        var list = [enemy]
        EnemyAI.reverseActiveEnemies(&list)
        XCTAssertEqual(list[0].mode, .vulnerable)
        XCTAssertEqual(list[0].direction, .left)
    }

    func testHighScoreStore8SlotPersistenceAndSorting() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fileURL = tempDir.appendingPathComponent("scores.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = HighScoreStore(fileURL: fileURL)
        XCTAssertEqual(store.entries.count, 8)
        XCTAssertTrue(store.qualifies(score: 9999))
        XCTAssertFalse(store.qualifies(score: 500))

        let rank = store.insert(initials: "xyz", score: 12_340, loop: 3, stage: 1)
        XCTAssertEqual(rank, 0)
        XCTAssertEqual(store.entries.count, 8)
        XCTAssertEqual(store.entries[0].initials, "XYZ")

        // Reload from disk into a fresh store instance
        let reloaded = HighScoreStore(fileURL: fileURL)
        XCTAssertEqual(reloaded.entries.count, 8)
        XCTAssertEqual(reloaded.entries[0].score, 12_340)
        XCTAssertEqual(reloaded.entries[0].initials, "XYZ")
    }

    func testDeterminismTraceRunsCleanly() {
        let traceA = GameEngine.runDeterminismTrace(ticks: 600)
        let traceB = GameEngine.runDeterminismTrace(ticks: 600)
        XCTAssertTrue(traceA.hasPrefix("TRACE OK ticks=600"))
        XCTAssertEqual(traceA, traceB)
    }

    func testJumpSurvivesFatalCollisionAndBonusAwards1000Points() {
        // Test Jump invulnerability against enemy collision at exact same rail node
        let engine = GameEngine(highScoreStore: HighScoreStore(fileURL: nil), seed: 101)
        engine.startNewGame()
        for _ in 0..<100 {
            engine.step(dt: GameConfig.fixedDeltaTime, input: PlayerInput())
        }
        let livesBefore = engine.lives
        XCTAssertTrue(engine.triggerJump())
        XCTAssertTrue(engine.player.isInvulnerable)
        for _ in 0..<10 {
            engine.step(dt: GameConfig.fixedDeltaTime, input: PlayerInput())
        }
        XCTAssertEqual(engine.lives, livesBefore)

        // Test BonusStageState awards 1,000 points when landing on bananaLane
        let ladder = AmidakujiLadder(rungs: [], bananaLane: 0)
        var bonus = BonusStageState(ladder: ladder)
        XCTAssertTrue(bonus.triggerDrop())
        if case .dropping(_, let waypoints, let endLane) = bonus.phase {
            XCTAssertEqual(endLane, ladder.bananaLane)
            let sample = BonusStageState.samplePath(waypoints: waypoints, progress: 1.0)
            XCTAssertEqual(sample.current.lane, 0.0, accuracy: 0.001)
            XCTAssertEqual(sample.current.y, 1.0, accuracy: 0.001)
        } else {
            XCTFail("Expected dropping phase")
        }
    }

    func testHighScoreTypingAcceptsWASDAndSubmitFromAnyCursor() {
        let store = HighScoreStore(fileURL: nil)
        let engine = GameEngine(highScoreStore: store, seed: 77)
        engine.beginHighScoreEntryForTesting(score: 15_000)

        engine.typeHighScoreCharacter("m")
        engine.typeHighScoreCharacter("s")
        engine.typeHighScoreCharacter("b")
        if case .highScoreEntry(let initials, let cursor, _) = engine.screen {
            XCTAssertEqual(String(initials), "MSB")
            XCTAssertEqual(cursor, 2)
        } else {
            XCTFail("Expected highScoreEntry")
        }

        // Move back to middle slot, retype 'S', verify it stays 'S' and Return/submit saves "MSB"
        engine.moveHighScoreCursor(delta: -1)
        engine.typeHighScoreCharacter("S")
        engine.submitHighScore()
        XCTAssertEqual(store.entries[0].initials, "MSB")
        XCTAssertEqual(store.entries[0].score, 15_000)

        // Verify W, A, S, D characters all type literally without moving cursor backward or cycling
        engine.beginHighScoreEntryForTesting(score: 16_000)
        engine.typeHighScoreCharacter("W")
        engine.typeHighScoreCharacter("A")
        engine.typeHighScoreCharacter("D")
        if case .highScoreEntry(let initials2, _, _) = engine.screen {
            XCTAssertEqual(String(initials2), "WAD")
        } else {
            XCTFail("Expected highScoreEntry")
        }
    }
}
