import Foundation

public enum EnemyAI {
    /// Chooses an outgoing direction for an enemy arriving at `nodeID`.
    /// Uses directional bias toward (or away from) the player, slight randomness, and an anti-stacking penalty.
    public static func chooseNextDirection(
        for enemy: EnemyState,
        at nodeID: NodeID,
        incomingDirection: Direction,
        playerWorldPos: GridPoint,
        playerDirection: Direction,
        allEnemies: [EnemyState],
        board: BoardGraph,
        rng: inout SeededRNG
    ) -> Direction {
        let node = board.node(nodeID)
        let allDirections = Array(node.neighbors.keys)
        guard !allDirections.isEmpty else { return incomingDirection }

        // Avoid immediate 180° U-turn unless at a dead end
        let nonReverse = allDirections.filter { $0 != incomingDirection.opposite }
        let candidates = nonReverse.isEmpty ? allDirections : nonReverse

        // Target point adjusted by personality
        let targetPos: GridPoint
        switch enemy.personality {
        case .chaser:
            targetPos = playerWorldPos
        case .flanker:
            let vec = playerDirection.unitVector
            targetPos = GridPoint(
                x: playerWorldPos.x + vec.x * 130.0,
                y: playerWorldPos.y + vec.y * 110.0
            )
        case .patroller:
            // Blend between player and opposite quadrant to cut off loops
            let dist = node.position.manhattanDistance(to: playerWorldPos)
            if dist < 240.0 {
                targetPos = playerWorldPos
            } else {
                targetPos = GridPoint(
                    x: BoardGraph.worldWidth - playerWorldPos.x * 0.5,
                    y: BoardGraph.worldHeight - playerWorldPos.y * 0.5
                )
            }
        }

        var bestDir = candidates[0]
        var bestScore = -Double.infinity

        for dir in candidates {
            guard let link = node.neighbors[dir] else { continue }
            let nextPos = board.node(link.node).position
            let distToTarget = nextPos.manhattanDistance(to: targetPos)

            // Anti-stacking: penalize edges already occupied by another enemy moving the same way
            var congestionPenalty = 0.0
            for other in allEnemies where other.id != enemy.id {
                if case .respawning = other.mode { continue }
                if other.rail.edgeID == link.edge {
                    congestionPenalty += (other.rail.fromNode == nodeID) ? 420.0 : 140.0
                }
            }

            let jitter = rng.nextDouble() * 85.0
            let score: Double
            switch enemy.mode {
            case .chasing:
                score = -distToTarget - congestionPenalty + jitter
            case .vulnerable:
                // Run away from player while still spreading out
                let distFromPlayer = nextPos.manhattanDistance(to: playerWorldPos)
                score = distFromPlayer - congestionPenalty * 0.5 + jitter
            case .respawning:
                score = -distToTarget
            }

            if score > bestScore {
                bestScore = score
                bestDir = dir
            }
        }

        return bestDir
    }

    /// Reverses all active enemies mid-edge when Power Mode activates.
    public static func reverseActiveEnemies(_ enemies: inout [EnemyState]) {
        for i in enemies.indices {
            if case .respawning = enemies[i].mode { continue }
            enemies[i].rail.reverse()
            enemies[i].direction = enemies[i].direction.opposite
            enemies[i].mode = .vulnerable
        }
    }
}
