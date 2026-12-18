import AppKit
import SpriteKit

public struct StripKey {
    public enum State: Equatable {
        case normal
        case on
        case dim
    }

    public var label: String
    public var title: String
    public var status: String
    public var state: State

    public init(label: String, title: String, status: String = "", state: State = .normal) {
        self.label = label
        self.title = title
        self.status = status
        self.state = state
    }

    public static func unused(_ f: Int) -> StripKey {
        StripKey(label: "F\(f)", title: "", status: "", state: .dim)
    }
}

/// 12-key clickable red/blue BBC Micro function-key strip occupying the bottom 1024 x 64 bar.
public final class BBCFunctionStripNode: SKNode {
    public static let stripHeight: CGFloat = 64
    public static let logicalWidth: CGFloat = 1024

    public static let fKeyCodes: [UInt16: Int] = [
        122: 1, 120: 2, 99: 3, 118: 4, 96: 5, 97: 6,
        98: 7, 100: 8, 101: 9, 109: 10, 103: 11, 111: 12
    ]

    private struct ButtonNodes {
        let shadow: SKShapeNode
        let body: SKShapeNode
        let topBevel: SKShapeNode
        let bottomBevel: SKShapeNode
        let fLabel: SKLabelNode
        let titleLabel: SKLabelNode
        let statusLabel: SKLabelNode
    }

    private var buttons: [ButtonNodes] = []
    private var lastKeys: [StripKey] = []
    private var hoveredIndex: Int?

    public override init() {
        super.init()
        buildNodes()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r / 255.0, green: g / 255.0, blue: b / 255.0, alpha: 1.0)
    }

    public static func buttonRect(index: Int) -> CGRect {
        let margin: CGFloat = 8
        let gap: CGFloat = 4
        let bw = (logicalWidth - 2 * margin - 11 * gap) / 12
        return CGRect(x: margin + CGFloat(index) * (bw + gap), y: 6, width: bw, height: stripHeight - 12)
    }

    public func hitTestKey(atScenePoint point: CGPoint) -> Int? {
        guard point.y >= 0 && point.y <= Self.stripHeight && point.x >= 0 && point.x <= Self.logicalWidth else {
            return nil
        }
        for i in 0..<12 {
            if Self.buttonRect(index: i).contains(point) {
                return i + 1 // 1-based F-key index
            }
        }
        return nil
    }

    public func setHover(atScenePoint point: CGPoint?) {
        let nextHover: Int?
        if let p = point, let f = hitTestKey(atScenePoint: p) {
            nextHover = f - 1
        } else {
            nextHover = nil
        }
        if nextHover != hoveredIndex {
            hoveredIndex = nextHover
            if !lastKeys.isEmpty {
                applyAppearance(keys: lastKeys)
            }
        }
    }

    public func update(keys: [StripKey]) {
        lastKeys = keys
        applyAppearance(keys: keys)
    }

    private func buildNodes() {
        let bg = SKShapeNode(rect: CGRect(x: 0, y: 0, width: Self.logicalWidth, height: Self.stripHeight))
        bg.fillColor = Self.rgb(28, 26, 24)
        bg.strokeColor = .clear
        bg.zPosition = 0
        addChild(bg)

        let topRule = SKShapeNode(rect: CGRect(x: 0, y: Self.stripHeight - 2, width: Self.logicalWidth, height: 2))
        topRule.fillColor = Self.rgb(110, 98, 82)
        topRule.strokeColor = .clear
        topRule.zPosition = 1
        addChild(topRule)

        for i in 0..<12 {
            let r = Self.buttonRect(index: i)
            let shadow = SKShapeNode(rect: r.insetBy(dx: -1, dy: -1), cornerRadius: 5)
            shadow.fillColor = Self.rgb(12, 10, 10)
            shadow.strokeColor = .clear
            shadow.zPosition = 1
            addChild(shadow)

            let body = SKShapeNode(rect: r, cornerRadius: 4)
            body.strokeColor = .clear
            body.zPosition = 2
            addChild(body)

            let topBevel = SKShapeNode(rect: CGRect(x: r.minX + 2, y: r.maxY - 3, width: r.width - 4, height: 2))
            topBevel.strokeColor = .clear
            topBevel.zPosition = 3
            addChild(topBevel)

            let bottomBevel = SKShapeNode(rect: CGRect(x: r.minX + 2, y: r.minY + 1, width: r.width - 4, height: 2))
            bottomBevel.strokeColor = .clear
            bottomBevel.zPosition = 3
            addChild(bottomBevel)

            let cx = r.midX
            let fLabel = SKLabelNode(fontNamed: "Menlo-Bold")
            fLabel.fontSize = 11
            fLabel.horizontalAlignmentMode = .center
            fLabel.verticalAlignmentMode = .center
            fLabel.position = CGPoint(x: cx, y: r.maxY - 11)
            fLabel.zPosition = 4
            addChild(fLabel)

            let titleLabel = SKLabelNode(fontNamed: "Menlo-Bold")
            titleLabel.fontSize = 10
            titleLabel.horizontalAlignmentMode = .center
            titleLabel.verticalAlignmentMode = .center
            titleLabel.position = CGPoint(x: cx, y: r.maxY - 25)
            titleLabel.zPosition = 4
            addChild(titleLabel)

            let statusLabel = SKLabelNode(fontNamed: "Menlo-Bold")
            statusLabel.fontSize = 9.5
            statusLabel.horizontalAlignmentMode = .center
            statusLabel.verticalAlignmentMode = .center
            statusLabel.position = CGPoint(x: cx, y: r.maxY - 39)
            statusLabel.zPosition = 4
            addChild(statusLabel)

            buttons.append(ButtonNodes(
                shadow: shadow,
                body: body,
                topBevel: topBevel,
                bottomBevel: bottomBevel,
                fLabel: fLabel,
                titleLabel: titleLabel,
                statusLabel: statusLabel
            ))
        }
    }

    private func applyAppearance(keys: [StripKey]) {
        for i in 0..<min(12, keys.count) {
            let k = keys[i]
            let btn = buttons[i]
            let hovered = hoveredIndex == i && k.state != .dim
            let dim = k.state == .dim

            let base: NSColor
            let top: NSColor
            let bottom: NSColor
            switch k.state {
            case .on:
                base = hovered ? Self.rgb(64, 158, 228) : Self.rgb(44, 132, 200)
                top = Self.rgb(110, 195, 255)
                bottom = Self.rgb(20, 68, 115)
            case .dim:
                base = Self.rgb(70, 40, 36)
                top = Self.rgb(92, 56, 50)
                bottom = Self.rgb(40, 14, 10)
            case .normal:
                base = hovered ? Self.rgb(218, 52, 34) : Self.rgb(186, 36, 22)
                top = hovered ? Self.rgb(248, 108, 86) : Self.rgb(225, 76, 56)
                bottom = Self.rgb(112, 16, 10)
            }

            btn.body.fillColor = base
            btn.topBevel.fillColor = top
            btn.bottomBevel.fillColor = bottom

            btn.fLabel.text = k.label
            btn.fLabel.fontColor = dim ? Self.rgb(140, 120, 112) : Self.rgb(255, 240, 185)

            btn.titleLabel.text = k.title
            btn.titleLabel.fontColor = dim ? Self.rgb(140, 120, 112) : .white

            btn.statusLabel.text = k.status
            btn.statusLabel.fontColor = dim ? Self.rgb(140, 120, 112) : Self.rgb(255, 228, 110)
        }
    }
}
