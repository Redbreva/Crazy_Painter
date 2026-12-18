import Foundation

public enum GameEvent: Equatable, Sendable {
    case gameStarted
    case paintTick
    case edgePainted
    case cellFilled(isStage2: Bool, points: Int, worldPos: GridPoint)
    case commitmentBlocked
    case powerModeStarted
    case powerModeEnded
    case enemyCaptured(points: Int, worldPos: GridPoint)
    case jumpActivated
    case lifeLost
    case extraLife
    case stageCleared
    case bonusDrop
    case bonusWon(points: Int)
    case bonusMissed
    case gameOver
}

public struct FloatingPopup: Identifiable, Equatable, Sendable {
    public let id: Int
    public let text: String
    public var worldPos: GridPoint
    public var remainingTime: Double
    public let isUrgent: Bool
}

public struct PlayerInput: Sendable {
    public var heldDirection: Direction?
    public var pressedDirection: Direction?
    public var jumpPressed: Bool

    public init(heldDirection: Direction? = nil, pressedDirection: Direction? = nil, jumpPressed: Bool = false) {
        self.heldDirection = heldDirection
        self.pressedDirection = pressedDirection
        self.jumpPressed = jumpPressed
    }
}
