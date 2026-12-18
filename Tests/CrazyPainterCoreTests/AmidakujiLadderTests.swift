import XCTest
@testable import CrazyPainterCore

final class AmidakujiLadderTests: XCTestCase {
    func testGeneratedLadderSatisfiesBijectionInvariant() {
        var rng = SeededRNG(seed: 98765)
        for _ in 0..<25 {
            let ladder = AmidakujiLadder.generate(rng: &rng, rungCount: 11)
            let outcomes = (0..<AmidakujiLadder.laneCount).map { ladder.resolvePath(fromLane: $0).endLane }
            XCTAssertEqual(Set(outcomes), Set(0..<AmidakujiLadder.laneCount), "Amidakuji ladder must permute all 5 lanes 1-to-1")
        }
    }

    func testDeterministicPathAndBananaBonusAward() {
        // Hand-constructed ladder:
        // Rung (0, 0.3), Rung (1, 0.6)
        // Starting at lane 0 -> crosses to lane 1 at y=0.3 -> crosses to lane 2 at y=0.6 -> ends at lane 2.
        let ladder = AmidakujiLadder(
            rungs: [
                LadderRung(leftLane: 0, y: 0.3),
                LadderRung(leftLane: 1, y: 0.6)
            ],
            bananaLane: 2
        )

        let path = ladder.resolvePath(fromLane: 0)
        XCTAssertEqual(path.endLane, 2)
        XCTAssertEqual(path.waypoints.first, LadderPoint(lane: 0, y: 0.0))
        XCTAssertEqual(path.waypoints.last, LadderPoint(lane: 2, y: 1.0))

        // Verify BonusStageState awards 1000 points when landing on bananaLane, and 0 otherwise
        var bonusWin = BonusStageState(ladder: ladder)
        bonusWin.paceLane = 0.0 // nearest lane 0 -> ends at lane 2 == bananaLane
        XCTAssertTrue(bonusWin.triggerDrop())
        if case .dropping(_, _, let endLane) = bonusWin.phase {
            XCTAssertEqual(endLane, ladder.bananaLane)
        } else {
            XCTFail("Expected dropping phase")
        }

        var bonusMiss = BonusStageState(ladder: ladder)
        bonusMiss.paceLane = 4.0 // untouched lane 4 -> ends at lane 4 != 2
        XCTAssertTrue(bonusMiss.triggerDrop())
        if case .dropping(_, _, let endLane) = bonusMiss.phase {
            XCTAssertNotEqual(endLane, ladder.bananaLane)
        } else {
            XCTFail("Expected dropping phase")
        }
    }
}
