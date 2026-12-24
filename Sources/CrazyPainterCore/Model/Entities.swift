import Foundation

/// Deterministic SplitMix64 PRNG implementing RandomNumberGenerator for reproducible simulation and AI.
public struct SeededRNG: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    public mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(next() % span)
    }

    public mutating func nextDouble() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}

public struct PlayerState: Sendable {
    public static let maxJumpCharges = 3
    public static let jumpDuration: Double = 1.25
    /// How long leaving the rail and coming back to it take, at each end of a jump.
    public static let jumpRise: Double = 0.14
    public static let jumpFall: Double = 0.20
    /// The longest a jump is drawn out so as not to land on an enemy.
    public static let maxJumpExtension: Double = 1.5
    /// He is safe, and flashes, for a moment after landing in case an enemy has turned the corner beneath him.
    public static let landingGrace: Double = 0.4
    public static let spawnInvulnDuration: Double = 1.4

    public var rail: RailPosition
    public var direction: Direction
    public var bufferedInput: BufferedInput?
    public var jumpCharges: Int
    public var jumpTimer: Double
    public var jumpExtension: Double = 0
    public var spawnInvulnTimer: Double
    public var animPhase: Double
    public var isMoving: Bool = false

    public var isJumping: Bool { jumpTimer > 0 }
    /// How far off the rail a jump has taken him, from 0 to 1.
    public var jumpHeight: Double {
        guard jumpTimer > 0 else { return 0 }
        let t = max(0, min(1, (PlayerState.jumpDuration - jumpTimer) / PlayerState.jumpRise, jumpTimer / PlayerState.jumpFall))
        return t * (2 - t)
    }
    public var isInvulnerable: Bool { jumpTimer > 0 || spawnInvulnTimer > 0 }

    public init(rail: RailPosition, direction: Direction, jumpCharges: Int = PlayerState.maxJumpCharges) {
        self.rail = rail
        self.direction = direction
        self.bufferedInput = nil
        self.jumpCharges = jumpCharges
        self.jumpTimer = 0
        self.spawnInvulnTimer = PlayerState.spawnInvulnDuration
        self.animPhase = 0
    }
}

public enum EnemyPersonality: Sendable {
    case chaser
    case flanker
    case patroller
}

public enum EnemyMode: Equatable, Sendable {
    case chasing
    case vulnerable
    case respawning(timer: Double)
}

public struct EnemyState: Sendable {
    public let id: Int
    public var rail: RailPosition
    public var direction: Direction
    public let personality: EnemyPersonality
    public var mode: EnemyMode
    public var animPhase: Double
    public let spawnGridX: Int
    public let spawnGridY: Int
    public let spawnDirection: Direction

    public init(
        id: Int,
        rail: RailPosition,
        direction: Direction,
        personality: EnemyPersonality,
        spawnGridX: Int,
        spawnGridY: Int
    ) {
        self.id = id
        self.rail = rail
        self.direction = direction
        self.personality = personality
        self.mode = .chasing
        self.animPhase = Double(id) * 0.37
        self.spawnGridX = spawnGridX
        self.spawnGridY = spawnGridY
        self.spawnDirection = direction
    }
}
