import Foundation

public enum StageKind: Equatable, Sendable {
    case stage1Monkey
    case stage2Roller

    public var displayNumber: Int {
        switch self {
        case .stage1Monkey: return 1
        case .stage2Roller: return 2
        }
    }
}

public struct PaintStepResult: Equatable, Sendable {
    public var paintPointsEarned: Int = 0
    public var newlyCompletedEdges: [EdgeID] = []
    public var completedCells: [(cellID: CellID, points: Int)] = []
    public var triggeredPowerMode: Bool = false
    public var stageCompleted: Bool = false
    public var commitmentBlocked: Bool = false

    public static func == (lhs: PaintStepResult, rhs: PaintStepResult) -> Bool {
        lhs.paintPointsEarned == rhs.paintPointsEarned &&
        lhs.newlyCompletedEdges == rhs.newlyCompletedEdges &&
        lhs.completedCells.map(\.cellID) == rhs.completedCells.map(\.cellID) &&
        lhs.completedCells.map(\.points) == rhs.completedCells.map(\.points) &&
        lhs.triggeredPowerMode == rhs.triggeredPowerMode &&
        lhs.stageCompleted == rhs.stageCompleted &&
        lhs.commitmentBlocked == rhs.commitmentBlocked
    }
}

/// Encapsulates Stage 1 (Monkey) and Stage 2 (Paint Roller single-rectangle commitment) bead collection rules.
public struct StageRuleEngine: Sendable {
    public static let pointsPerBead: Int = 10

    public let stageKind: StageKind
    /// In Stage 2, holds the 1 or 2 candidate unfilled cells bordering the currently started rectangle.
    /// Empty when no rectangle is currently committed.
    public private(set) var committedCandidates: Set<CellID> = []
    public private(set) var powerModeTriggeredOnBoard: Bool = false

    public init(stageKind: StageKind) {
        self.stageKind = stageKind
    }

    public mutating func reset(for newStage: StageKind) {
        self = StageRuleEngine(stageKind: newStage)
    }

    public mutating func setCommittedForSnapshot(_ cells: Set<CellID>) {
        committedCandidates = cells
    }

    /// Processes all rail segments traversed during one simulation step.
    public mutating func applyTraversal(segments: [TraversalSegment], on board: inout BoardGraph) -> PaintStepResult {
        var result = PaintStepResult()

        for segment in segments {
            let edgeIndex = segment.edgeID.rawValue
            let edge = board.edges[edgeIndex]
            let isStage2 = (stageKind == .stage2Roller)

            var touchedNodes: [NodeID] = []
            if segment.startT * edge.length <= 4.0 {
                touchedNodes.append(segment.fromNode)
            }
            if segment.arrivedAtNode == segment.toNode || (1.0 - segment.endT) * edge.length <= 4.0 {
                touchedNodes.append(segment.toNode)
            }

            // 1. Collect interior edge dots
            if edge.paintState != .painted {
                switch stageKind {
                case .stage1Monkey:
                    let collected = board.edges[edgeIndex].collectDots(
                        fromNode: segment.fromNode,
                        startT: segment.startT,
                        endT: segment.endT
                    )
                    result.paintPointsEarned += collected * Self.pointsPerBead

                case .stage2Roller:
                    let unfilledAdj = Set(edge.adjacentCells.filter { !board.cells[$0.rawValue].isFilled })
                    let allowed: Bool
                    if unfilledAdj.isEmpty || committedCandidates.isEmpty {
                        allowed = true
                    } else {
                        allowed = !committedCandidates.isDisjoint(with: unfilledAdj)
                    }

                    if allowed {
                        let collected = board.edges[edgeIndex].collectDots(
                            fromNode: segment.fromNode,
                            startT: segment.startT,
                            endT: segment.endT
                        )
                        if collected > 0 {
                            result.paintPointsEarned += collected * Self.pointsPerBead
                            if !unfilledAdj.isEmpty {
                                if committedCandidates.isEmpty {
                                    committedCandidates = unfilledAdj
                                } else {
                                    committedCandidates = committedCandidates.intersection(unfilledAdj)
                                }
                            }
                        }
                    } else {
                        // Only signal commitmentBlocked if the player actually crossed an uncollected bead
                        var probe = edge
                        let wouldCollect = probe.collectDots(
                            fromNode: segment.fromNode,
                            startT: segment.startT,
                            endT: segment.endT
                        )
                        if wouldCollect > 0 {
                            result.commitmentBlocked = true
                        }
                    }
                }
            }

            // 2. Collect node dots at physically touched intersections
            for touchedNode in touchedNodes where board.nodes[touchedNode.rawValue].hasDot {
                var canCollectNodeDot = true
                if isStage2 && !committedCandidates.isEmpty {
                    let incidentLinks = board.node(touchedNode).neighbors.values
                    canCollectNodeDot = incidentLinks.contains { link in
                        let adj = board.edges[link.edge.rawValue].adjacentCells
                        let unfilled = Set(adj.filter { !board.cells[$0.rawValue].isFilled })
                        return unfilled.isEmpty || !committedCandidates.isDisjoint(with: unfilled)
                    }
                }
                if canCollectNodeDot {
                    board.nodes[touchedNode.rawValue].hasDot = false
                    result.paintPointsEarned += Self.pointsPerBead
                } else {
                    result.commitmentBlocked = true
                }
            }

            // 3. Check traversed edge and all edges incident to touched nodes for completion
            var candidateEdgeIDs: [EdgeID] = [segment.edgeID]
            for touchedNode in touchedNodes {
                for link in board.node(touchedNode).neighbors.values where !candidateEdgeIDs.contains(link.edge) {
                    candidateEdgeIDs.append(link.edge)
                }
            }
            for eid in candidateEdgeIDs {
                if board.edges[eid.rawValue].paintState == .unpainted && board.isEdgeCompletelyCleared(eid) {
                    board.edges[eid.rawValue].paintState = .painted
                    handleEdgeCompleted(edgeID: eid, on: &board, result: &result, isStage2: isStage2)
                }
            }
        }

        if !powerModeTriggeredOnBoard && board.allCornersFilled {
            powerModeTriggeredOnBoard = true
            result.triggeredPowerMode = true
        }

        if board.allCellsFilled {
            result.stageCompleted = true
        }

        return result
    }

    private mutating func handleEdgeCompleted(
        edgeID: EdgeID,
        on board: inout BoardGraph,
        result: inout PaintStepResult,
        isStage2: Bool
    ) {
        let edgeIndex = edgeID.rawValue
        result.newlyCompletedEdges.append(edgeID)
        var filledCommitted = false
        for cellID in board.edges[edgeIndex].adjacentCells {
            let cIdx = cellID.rawValue
            guard !board.cells[cIdx].isFilled else { continue }
            let allPainted = board.cells[cIdx].boundaryEdges.allSatisfy {
                board.edges[$0.rawValue].paintState == .painted
            }
            if allPainted {
                board.cells[cIdx].isFilled = true
                let pts: Int
                if isStage2 {
                    pts = board.cells[cIdx].stage2Points
                } else {
                    pts = board.cells[cIdx].isCorner ? 150 : 100
                }
                result.completedCells.append((cellID, pts))
                if committedCandidates.contains(cellID) {
                    filledCommitted = true
                }
            }
        }

        if isStage2 {
            committedCandidates = committedCandidates.filter { !board.cells[$0.rawValue].isFilled }
            if filledCommitted || committedCandidates.isEmpty {
                committedCandidates.removeAll()
            }
        }
    }
}
