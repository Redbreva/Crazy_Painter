import Foundation

public struct RailPosition: Equatable, Sendable {
    public var edgeID: EdgeID
    public var fromNode: NodeID
    public var toNode: NodeID
    public var t: Double // 0.0 at fromNode, 1.0 at toNode

    public init(edgeID: EdgeID, fromNode: NodeID, toNode: NodeID, t: Double) {
        self.edgeID = edgeID
        self.fromNode = fromNode
        self.toNode = toNode
        self.t = t
    }

    public mutating func reverse() {
        swap(&fromNode, &toNode)
        t = 1.0 - t
    }
}

public struct BufferedInput: Equatable, Sendable {
    public var direction: Direction
    public var remainingTime: Double

    public init(direction: Direction, remainingTime: Double = 0.18) {
        self.direction = direction
        self.remainingTime = remainingTime
    }
}

public struct TraversalSegment: Equatable, Sendable {
    public let edgeID: EdgeID
    public let fromNode: NodeID
    public let toNode: NodeID
    public let startT: Double
    public let endT: Double
    public let arrivedAtNode: NodeID?
}

public struct RailMoveOutput: Sendable {
    public var position: RailPosition
    public var direction: Direction
    public var segments: [TraversalSegment]
    public var consumedBufferedTurn: Bool
}

public enum RailMover {
    /// Advances an entity along the board graph by `distance` world units.
    /// Supports immediate mid-edge reversal, forgiving corner-turn snapping, and continuous straight-through traversal.
    public static func advance(
        position initialPos: RailPosition,
        currentDirection initialDir: Direction,
        distance: Double,
        board: BoardGraph,
        requestedDirection: Direction?,
        chooseAtIntersection: ((NodeID, Direction) -> Direction?)? = nil
    ) -> RailMoveOutput {
        var pos = initialPos
        var dir = board.direction(from: pos.fromNode, to: pos.toNode)
        var segments: [TraversalSegment] = []
        var consumedBufferedTurn = false
        var remainingDist = max(0.0, distance)

        if let req = requestedDirection {
            if req == dir.opposite {
                // Mid-edge reversal
                pos.reverse()
                dir = req
                consumedBufferedTurn = true
            } else if req != dir {
                // Late-turn snap-back: if just left `fromNode` and `req` is available there, snap back to `fromNode` and turn
                let edgeLen = max(1.0, board.edge(pos.edgeID).length)
                let snapBackDist = min(10.0, edgeLen * 0.12)
                let distFromStart = pos.t * edgeLen

                if distFromStart <= snapBackDist,
                   let link = board.node(pos.fromNode).neighbors[req] {
                    if pos.t > 0.0 {
                        segments.append(TraversalSegment(
                            edgeID: pos.edgeID,
                            fromNode: pos.toNode,
                            toNode: pos.fromNode,
                            startT: 1.0 - pos.t,
                            endT: 1.0,
                            arrivedAtNode: pos.fromNode
                        ))
                    }
                    pos = RailPosition(edgeID: link.edge, fromNode: pos.fromNode, toNode: link.node, t: 0.0)
                    dir = req
                    consumedBufferedTurn = true
                }
            }
        }

        // Guard loop against degenerate zero-length edges
        var safety = 0
        while remainingDist > 1e-6 && safety < 8 {
            safety += 1
            let edgeLen = max(1.0, board.edge(pos.edgeID).length)
            let distToNode = (1.0 - pos.t) * edgeLen

            if remainingDist < distToNode {
                let startT = pos.t
                pos.t += remainingDist / edgeLen
                segments.append(TraversalSegment(
                    edgeID: pos.edgeID,
                    fromNode: pos.fromNode,
                    toNode: pos.toNode,
                    startT: startT,
                    endT: pos.t,
                    arrivedAtNode: nil
                ))
                remainingDist = 0
                break
            } else {
                // Reach `pos.toNode`
                if pos.t < 1.0 {
                    segments.append(TraversalSegment(
                        edgeID: pos.edgeID,
                        fromNode: pos.fromNode,
                        toNode: pos.toNode,
                        startT: pos.t,
                        endT: 1.0,
                        arrivedAtNode: pos.toNode
                    ))
                }
                remainingDist -= distToNode
                let arrivedNode = pos.toNode
                let node = board.node(arrivedNode)

                // Choose next direction at intersection
                var nextDir: Direction?
                if let customChooser = chooseAtIntersection {
                    nextDir = customChooser(arrivedNode, dir)
                } else if let req = requestedDirection, node.neighbors[req] != nil {
                    nextDir = req
                    consumedBufferedTurn = true
                } else if node.neighbors[dir] != nil {
                    nextDir = dir
                }

                if let chosen = nextDir, let link = node.neighbors[chosen] {
                    pos = RailPosition(edgeID: link.edge, fromNode: arrivedNode, toNode: link.node, t: 0.0)
                    dir = chosen
                } else {
                    // Stop cleanly at intersection when no straight path and no turn requested
                    pos.t = 1.0
                    remainingDist = 0
                    break
                }
            }
        }

        // Handle zero-distance arrival check if parked on node (t == 1.0) and player holds a valid turn
        if distance == 0, pos.t >= 0.999, let req = requestedDirection {
            let node = board.node(pos.toNode)
            if let link = node.neighbors[req] {
                pos = RailPosition(edgeID: link.edge, fromNode: pos.toNode, toNode: link.node, t: 0.0)
                dir = req
                consumedBufferedTurn = true
            }
        }

        return RailMoveOutput(
            position: pos,
            direction: dir,
            segments: segments,
            consumedBufferedTurn: consumedBufferedTurn
        )
    }
}
