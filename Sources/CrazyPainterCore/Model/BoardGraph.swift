import Foundation

public struct NodeID: Hashable, Sendable, Comparable {
    public let rawValue: Int
    public init(_ rawValue: Int) { self.rawValue = rawValue }
    public static func < (lhs: NodeID, rhs: NodeID) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct EdgeID: Hashable, Sendable, Comparable {
    public let rawValue: Int
    public init(_ rawValue: Int) { self.rawValue = rawValue }
    public static func < (lhs: EdgeID, rhs: EdgeID) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct CellID: Hashable, Sendable, Comparable {
    public let rawValue: Int
    public init(_ rawValue: Int) { self.rawValue = rawValue }
    public static func < (lhs: CellID, rhs: CellID) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum Direction: CaseIterable, Hashable, Sendable {
    case up, down, left, right

    public var opposite: Direction {
        switch self {
        case .up: return .down
        case .down: return .up
        case .left: return .right
        case .right: return .left
        }
    }

    public var unitVector: GridPoint {
        switch self {
        case .up: return GridPoint(x: 0, y: 1)
        case .down: return GridPoint(x: 0, y: -1)
        case .left: return GridPoint(x: -1, y: 0)
        case .right: return GridPoint(x: 1, y: 0)
        }
    }
}

public struct GridPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func manhattanDistance(to other: GridPoint) -> Double {
        abs(x - other.x) + abs(y - other.y)
    }

    public func distance(to other: GridPoint) -> Double {
        hypot(x - other.x, y - other.y)
    }
}

public struct GridRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var center: GridPoint {
        GridPoint(x: x + width * 0.5, y: y + height * 0.5)
    }
}

public enum EdgeOrientation: Sendable {
    case horizontal
    case vertical
}

public enum EdgePaintState: Equatable, Sendable {
    case unpainted
    case painted
}

public struct NeighborLink: Equatable, Sendable {
    public let node: NodeID
    public let edge: EdgeID
}

public struct EdgeDot: Equatable, Sendable {
    public let t: Double // Normalized position in (0.0, 1.0) from nodeA to nodeB
    public var isCollected: Bool

    public init(t: Double, isCollected: Bool = false) {
        self.t = t
        self.isCollected = isCollected
    }
}

public struct GridNode: Sendable {
    public let id: NodeID
    public let gridX: Int
    public let gridY: Int
    public let position: GridPoint
    public var neighbors: [Direction: NeighborLink]
    public var hasDot: Bool = true
}

public struct GridEdge: Sendable {
    public let id: EdgeID
    public let nodeA: NodeID
    public let nodeB: NodeID
    public let orientation: EdgeOrientation
    public let length: Double
    public var adjacentCells: [CellID]
    public var dots: [EdgeDot]
    public var paintState: EdgePaintState

    public var paintedFraction: Double {
        guard !dots.isEmpty else { return paintState == .painted ? 1.0 : 0.0 }
        let collected = dots.filter(\.isCollected).count
        return Double(collected) / Double(dots.count)
    }

    public var allInteriorDotsCollected: Bool {
        dots.allSatisfy(\.isCollected)
    }

    /// Collects any interior edge beads intersected by `[startT, endT]` (0...1 from `fromNode`).
    /// Returns the number of newly collected beads.
    @discardableResult
    public mutating func collectDots(
        fromNode: NodeID,
        startT rawStart: Double,
        endT rawEnd: Double
    ) -> Int {
        let s = min(1.0, max(0.0, rawStart))
        let e = min(1.0, max(0.0, rawEnd))
        let lo: Double
        let hi: Double
        if fromNode == nodeA {
            lo = min(s, e)
            hi = max(s, e)
        } else {
            lo = min(1.0 - s, 1.0 - e)
            hi = max(1.0 - s, 1.0 - e)
        }

        let tol = min(0.03, 4.0 / max(1.0, length))
        var newlyCollected = 0
        for idx in dots.indices where !dots[idx].isCollected {
            let dt = dots[idx].t
            if dt >= lo - tol && dt <= hi + tol {
                dots[idx].isCollected = true
                newlyCollected += 1
            }
        }
        return newlyCollected
    }

    public mutating func resetPaint() {
        for idx in dots.indices {
            dots[idx].isCollected = false
        }
        paintState = .unpainted
    }
}

public struct GridCell: Sendable {
    public let id: CellID
    public let column: Int
    public let row: Int
    public let bounds: GridRect
    public var boundaryEdges: Set<EdgeID>
    public let isCorner: Bool
    public let stage2Points: Int
    public var isFilled: Bool
}

/// Planar node-edge-cell graph representing the Crazy Painter 5-column staggered playfield.
/// World coordinates run x: 0...800, y: 0...576 (y up).
public struct BoardGraph: Sendable {
    public static let worldWidth: Double = 800.0
    public static let worldHeight: Double = 576.0
    public static let columnWidth: Double = 160.0
    public static let unitHeight: Double = 48.0

    public var nodes: [GridNode]
    public var edges: [GridEdge]
    public var cells: [GridCell]
    public let cornerCellIDs: [CellID]
    public let width: Double
    public let height: Double

    public static func staggeredClassic(variant: Int = 0) -> BoardGraph {
        let splits: [[Int]]
        let values: [[Int]]

        if variant % 2 == 0 {
            splits = [
                [0, 3, 6, 9, 12],
                [0, 4, 8, 12],
                [0, 2, 5, 7, 10, 12],
                [0, 4, 8, 12],
                [0, 3, 6, 9, 12]
            ]
            values = [
                [200, 300, 300, 100],
                [400, 500, 400],
                [500, 600, 700, 600, 500],
                [400, 500, 400],
                [100, 300, 300, 200]
            ]
        } else {
            splits = [
                [0, 3, 6, 9, 12],
                [0, 2, 6, 10, 12],
                [0, 4, 8, 12],
                [0, 2, 6, 10, 12],
                [0, 3, 6, 9, 12]
            ]
            values = [
                [200, 300, 300, 100],
                [400, 500, 500, 400],
                [600, 700, 600],
                [400, 500, 500, 400],
                [100, 300, 300, 200]
            ]
        }

        return build(columnSplits: splits, stage2Values: values)
    }

    public static func build(columnSplits: [[Int]], stage2Values: [[Int]]) -> BoardGraph {
        precondition(columnSplits.count == 5 && stage2Values.count == 5)

        struct GridCoord: Hashable {
            let x: Int
            let y: Int
        }

        var nodes: [GridNode] = []
        var coordToNode: [GridCoord: NodeID] = [:]

        // Create nodes along each of the 6 vertical rails (gridX = 0, 2, 4, 6, 8, 10).
        for rail in 0...5 {
            var ys = Set<Int>([0, 12])
            if rail > 0 {
                ys.formUnion(columnSplits[rail - 1])
            }
            if rail < 5 {
                ys.formUnion(columnSplits[rail])
            }
            let gridX = rail * 2
            for gridY in ys.sorted() {
                let id = NodeID(nodes.count)
                let pos = GridPoint(x: Double(gridX) * (columnWidth * 0.5), y: Double(gridY) * unitHeight)
                let node = GridNode(id: id, gridX: gridX, gridY: gridY, position: pos, neighbors: [:])
                nodes.append(node)
                coordToNode[GridCoord(x: gridX, y: gridY)] = id
            }
        }

        var edges: [GridEdge] = []
        var verticalEdgesByRail: [Int: [EdgeID]] = [:]
        var horizontalEdgeLookup: [GridCoord: EdgeID] = [:] // keyed by left endpoint (col*2, y)

        func addEdge(nodeA: NodeID, nodeB: NodeID, orientation: EdgeOrientation, dirFromA: Direction) -> EdgeID {
            let id = EdgeID(edges.count)
            let pA = nodes[nodeA.rawValue].position
            let pB = nodes[nodeB.rawValue].position
            let length = pA.distance(to: pB)
            let interiorCount = max(1, Int((length / 32.0).rounded()) - 1)
            let dots = (1...interiorCount).map { k in
                EdgeDot(t: Double(k) / Double(interiorCount + 1), isCollected: false)
            }
            let edge = GridEdge(
                id: id,
                nodeA: nodeA,
                nodeB: nodeB,
                orientation: orientation,
                length: length,
                adjacentCells: [],
                dots: dots,
                paintState: .unpainted
            )
            edges.append(edge)
            nodes[nodeA.rawValue].neighbors[dirFromA] = NeighborLink(node: nodeB, edge: id)
            nodes[nodeB.rawValue].neighbors[dirFromA.opposite] = NeighborLink(node: nodeA, edge: id)
            return id
        }

        // Vertical edges along each rail (bottom-to-top)
        for rail in 0...5 {
            let gridX = rail * 2
            let railNodes = nodes
                .filter { $0.gridX == gridX }
                .sorted { $0.gridY < $1.gridY }
            var railEdgeIDs: [EdgeID] = []
            for idx in 0..<(railNodes.count - 1) {
                let eid = addEdge(
                    nodeA: railNodes[idx].id,
                    nodeB: railNodes[idx + 1].id,
                    orientation: .vertical,
                    dirFromA: .up
                )
                railEdgeIDs.append(eid)
            }
            verticalEdgesByRail[rail] = railEdgeIDs
        }

        // Horizontal edges per column split
        for col in 0..<5 {
            let leftX = col * 2
            let rightX = (col + 1) * 2
            for y in columnSplits[col] {
                guard let leftNode = coordToNode[GridCoord(x: leftX, y: y)],
                      let rightNode = coordToNode[GridCoord(x: rightX, y: y)] else {
                    fatalError("Missing node for horizontal edge at col \(col), y \(y)")
                }
                let eid = addEdge(nodeA: leftNode, nodeB: rightNode, orientation: .horizontal, dirFromA: .right)
                horizontalEdgeLookup[GridCoord(x: leftX, y: y)] = eid
            }
        }

        // Build cells and link adjacentCells <-> boundaryEdges
        var cells: [GridCell] = []
        var cornerCellIDs: [CellID] = []

        for col in 0..<5 {
            let splits = columnSplits[col]
            let colValues = stage2Values[col]
            let rowCount = splits.count - 1
            for row in 0..<rowCount {
                let y0 = splits[row]
                let y1 = splits[row + 1]
                let cellID = CellID(cells.count)
                let isCorner = (col == 0 || col == 4) && (row == 0 || row == rowCount - 1)
                if isCorner {
                    cornerCellIDs.append(cellID)
                }

                var boundary: Set<EdgeID> = []
                if let bottomEdge = horizontalEdgeLookup[GridCoord(x: col * 2, y: y0)] {
                    boundary.insert(bottomEdge)
                }
                if let topEdge = horizontalEdgeLookup[GridCoord(x: col * 2, y: y1)] {
                    boundary.insert(topEdge)
                }
                for rail in [col, col + 1] {
                    for eid in verticalEdgesByRail[rail] ?? [] {
                        let e = edges[eid.rawValue]
                        let ay = nodes[e.nodeA.rawValue].gridY
                        let by = nodes[e.nodeB.rawValue].gridY
                        if ay >= y0 && by <= y1 {
                            boundary.insert(eid)
                        }
                    }
                }

                for eid in boundary {
                    edges[eid.rawValue].adjacentCells.append(cellID)
                }

                let bounds = GridRect(
                    x: Double(col) * columnWidth,
                    y: Double(y0) * unitHeight,
                    width: columnWidth,
                    height: Double(y1 - y0) * unitHeight
                )
                let cell = GridCell(
                    id: cellID,
                    column: col,
                    row: row,
                    bounds: bounds,
                    boundaryEdges: boundary,
                    isCorner: isCorner,
                    stage2Points: colValues[row],
                    isFilled: false
                )
                cells.append(cell)
            }
        }

        return BoardGraph(
            nodes: nodes,
            edges: edges,
            cells: cells,
            cornerCellIDs: cornerCellIDs,
            width: worldWidth,
            height: worldHeight
        )
    }

    public func node(_ id: NodeID) -> GridNode {
        nodes[id.rawValue]
    }

    public func edge(_ id: EdgeID) -> GridEdge {
        edges[id.rawValue]
    }

    public func cell(_ id: CellID) -> GridCell {
        cells[id.rawValue]
    }

    public func node(gridX: Int, gridY: Int) -> GridNode? {
        nodes.first { $0.gridX == gridX && $0.gridY == gridY }
    }

    public func worldPosition(of rail: RailPosition) -> GridPoint {
        let pA = nodes[rail.fromNode.rawValue].position
        let pB = nodes[rail.toNode.rawValue].position
        return GridPoint(
            x: pA.x + (pB.x - pA.x) * rail.t,
            y: pA.y + (pB.y - pA.y) * rail.t
        )
    }

    public func direction(from: NodeID, to: NodeID) -> Direction {
        let pA = nodes[from.rawValue].position
        let pB = nodes[to.rawValue].position
        let dx = pB.x - pA.x
        let dy = pB.y - pA.y
        if abs(dx) >= abs(dy) {
            return dx >= 0 ? .right : .left
        } else {
            return dy >= 0 ? .up : .down
        }
    }

    public func initialPosition(fromGridX: Int, gridY: Int, direction: Direction) -> RailPosition {
        guard let startNode = node(gridX: fromGridX, gridY: gridY),
              let link = startNode.neighbors[direction] ?? startNode.neighbors.values.first else {
            let fallbackNode = nodes[0]
            let fallbackLink = fallbackNode.neighbors.values.first!
            return RailPosition(edgeID: fallbackLink.edge, fromNode: fallbackNode.id, toNode: fallbackLink.node, t: 0.0)
        }
        return RailPosition(edgeID: link.edge, fromNode: startNode.id, toNode: link.node, t: 0.0)
    }

    public var allCellsFilled: Bool {
        cells.allSatisfy(\.isFilled)
    }

    public var allCornersFilled: Bool {
        cornerCellIDs.allSatisfy { cells[$0.rawValue].isFilled }
    }

    public func isEdgeCompletelyCleared(_ id: EdgeID) -> Bool {
        let e = edges[id.rawValue]
        return e.allInteriorDotsCollected
            && !nodes[e.nodeA.rawValue].hasDot
            && !nodes[e.nodeB.rawValue].hasDot
    }

    public var remainingDotCount: Int {
        let nodeDots = nodes.filter(\.hasDot).count
        let edgeDots = edges.reduce(0) { sum, edge in
            sum + edge.dots.filter { !$0.isCollected }.count
        }
        return nodeDots + edgeDots
    }

    public mutating func resetPaint() {
        for i in nodes.indices {
            nodes[i].hasDot = true
        }
        for i in edges.indices {
            edges[i].resetPaint()
        }
        for i in cells.indices {
            cells[i].isFilled = false
        }
    }
}
