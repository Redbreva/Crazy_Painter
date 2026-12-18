import Foundation

public struct GameConfig: Sendable {
    public static let fixedDeltaTime: Double = 1.0 / 60.0
    public static let initialLives: Int = 3
    public static let extraLifeScore: Int = 10_000
    public static let collisionRadius: Double = 22.0
    public static let baseCapturePoints: Int = 200

    public static func playerSpeed(loop: Int) -> Double {
        min(215.0, 152.0 + Double(loop - 1) * 10.0)
    }

    public static func enemySpeed(loop: Int, stageKind: StageKind, mode: EnemyMode) -> Double {
        let base = 114.0 + Double(loop - 1) * 13.0 + (stageKind == .stage2Roller ? 6.0 : 0.0)
        switch mode {
        case .chasing:
            return min(195.0, base)
        case .vulnerable:
            return min(125.0, base * 0.68)
        case .respawning:
            return 0.0
        }
    }

    public static func powerModeDuration(loop: Int) -> Double {
        max(4.5, 8.0 - Double(loop - 1) * 0.6)
    }

    public static func enemyCount(loop: Int) -> Int {
        min(6, 4 + (loop - 1) / 2)
    }
}
