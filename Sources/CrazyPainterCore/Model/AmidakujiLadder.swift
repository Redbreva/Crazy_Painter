import Foundation

public struct LadderRung: Equatable, Sendable {
    /// Connects vertical lane `leftLane` and `leftLane + 1` (valid: 0...3).
    public let leftLane: Int
    /// Normalized vertical position from 0.0 (top) to 1.0 (bottom).
    public let y: Double

    public init(leftLane: Int, y: Double) {
        self.leftLane = leftLane
        self.y = y
    }
}

public struct LadderPoint: Equatable, Sendable {
    public let lane: Double
    public let y: Double

    public init(lane: Double, y: Double) {
        self.lane = lane
        self.y = y
    }
}

public struct AmidakujiLadder: Equatable, Sendable {
    public static let laneCount = 5
    public static let bonusPoints = 1000

    public let rungs: [LadderRung]
    public let bananaLane: Int

    public init(rungs: [LadderRung], bananaLane: Int) {
        self.rungs = rungs.sorted { $0.y < $1.y }
        self.bananaLane = bananaLane
    }

    /// Generates a randomized 5-lane Amidakuji ladder where no two rungs share the same height on adjacent lanes.
    public static func generate(rng: inout SeededRNG, rungCount: Int = 10) -> AmidakujiLadder {
        let levelCount = 12
        let yLevels = (0..<levelCount).map { 0.14 + Double($0) * (0.72 / Double(levelCount - 1)) }
        var usedAtLevel: [Int: Set<Int>] = [:]
        var rungs: [LadderRung] = []

        // Guarantee at least one rung per adjacent lane pair so every lane swaps cleanly
        var pairQueue = [0, 1, 2, 3]
        pairQueue.shuffle(using: &rng)
        while rungs.count < rungCount {
            let leftLane = pairQueue.isEmpty ? rng.nextInt(in: 0...3) : pairQueue.removeFirst()
            var placed = false
            var candidateLevels = Array(0..<levelCount)
            candidateLevels.shuffle(using: &rng)

            for lvl in candidateLevels {
                let existing = usedAtLevel[lvl] ?? []
                // Avoid same lane or adjacent lane at the exact same y-level
                let conflicts = existing.contains(leftLane) || existing.contains(leftLane - 1) || existing.contains(leftLane + 1)
                if !conflicts {
                    usedAtLevel[lvl, default: []].insert(leftLane)
                    rungs.append(LadderRung(leftLane: leftLane, y: yLevels[lvl]))
                    placed = true
                    break
                }
            }
            if !placed {
                break
            }
        }

        let bananaLane = rng.nextInt(in: 0...(laneCount - 1))
        return AmidakujiLadder(rungs: rungs, bananaLane: bananaLane)
    }

    /// Computes the exact traversal polyline and resulting bottom lane when dropping from `fromLane` (0...4).
    public func resolvePath(fromLane startLane: Int) -> (endLane: Int, waypoints: [LadderPoint]) {
        var currentLane = max(0, min(Self.laneCount - 1, startLane))
        var waypoints: [LadderPoint] = [LadderPoint(lane: Double(currentLane), y: 0.0)]

        for rung in rungs.sorted(by: { $0.y < $1.y }) {
            if rung.leftLane == currentLane {
                waypoints.append(LadderPoint(lane: Double(currentLane), y: rung.y))
                currentLane += 1
                waypoints.append(LadderPoint(lane: Double(currentLane), y: rung.y))
            } else if rung.leftLane == currentLane - 1 {
                waypoints.append(LadderPoint(lane: Double(currentLane), y: rung.y))
                currentLane -= 1
                waypoints.append(LadderPoint(lane: Double(currentLane), y: rung.y))
            }
        }

        waypoints.append(LadderPoint(lane: Double(currentLane), y: 1.0))
        return (currentLane, waypoints)
    }
}

public struct BonusStageState: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case pacing
        case dropping(progress: Double, waypoints: [LadderPoint], endLane: Int)
        case result(won: Bool, timer: Double, waypoints: [LadderPoint], endLane: Int)
    }

    public var ladder: AmidakujiLadder
    public var paceLane: Double
    public var paceDirection: Double
    public var phase: Phase

    public init(ladder: AmidakujiLadder) {
        self.ladder = ladder
        self.paceLane = 0.0
        self.paceDirection = 1.0
        self.phase = .pacing
    }

    public var nearestLane: Int {
        max(0, min(AmidakujiLadder.laneCount - 1, Int(paceLane.rounded())))
    }

    public mutating func triggerDrop() -> Bool {
        guard case .pacing = phase else { return false }
        let startLane = nearestLane
        paceLane = Double(startLane)
        let (endLane, waypoints) = ladder.resolvePath(fromLane: startLane)
        phase = .dropping(progress: 0.0, waypoints: waypoints, endLane: endLane)
        return true
    }

    /// Interpolates the current monkey position along `waypoints` at normalized `progress` (0...1).
    public static func samplePath(waypoints: [LadderPoint], progress rawProgress: Double) -> (current: LadderPoint, trail: [LadderPoint]) {
        guard waypoints.count >= 2 else {
            return (waypoints.first ?? LadderPoint(lane: 0, y: 0), waypoints)
        }
        let progress = min(1.0, max(0.0, rawProgress))

        var segLengths: [Double] = []
        var totalLength = 0.0
        for i in 0..<(waypoints.count - 1) {
            let a = waypoints[i]
            let b = waypoints[i + 1]
            let dx = (b.lane - a.lane) * 0.25
            let dy = (b.y - a.y)
            let len = hypot(dx, dy)
            segLengths.append(len)
            totalLength += len
        }

        let targetDist = progress * totalLength
        var walked = 0.0
        var trail: [LadderPoint] = [waypoints[0]]

        for i in 0..<segLengths.count {
            let segLen = segLengths[i]
            let a = waypoints[i]
            let b = waypoints[i + 1]
            if walked + segLen >= targetDist || i == segLengths.count - 1 {
                let localT = segLen > 1e-9 ? min(1.0, max(0.0, (targetDist - walked) / segLen)) : 1.0
                let cur = LadderPoint(
                    lane: a.lane + (b.lane - a.lane) * localT,
                    y: a.y + (b.y - a.y) * localT
                )
                trail.append(cur)
                return (cur, trail)
            } else {
                walked += segLen
                trail.append(b)
            }
        }

        return (waypoints.last!, waypoints)
    }
}
