import AppKit
import BBCController
import BBCFrame
import CrazyPainterCore
import SpriteKit

public enum InfoPage: Equatable {
    case highScores
    case controls
    case rules
}

/// Lets the shared title panels and block lettering draw into a SpriteKit node.
private struct PageDrawer: BBCFrameDrawer {
    let node: SKNode
    var z: CGFloat = 1

    func bbcRect(x: Float, y: Float, w: Float, h: Float, color c: BBCRGBA) {
        let r = SKSpriteNode(color: NSColor(srgbRed: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: CGFloat(c.w)),
                             size: CGSize(width: CGFloat(w), height: CGFloat(h)))
        r.anchorPoint = .zero
        r.position = CGPoint(x: CGFloat(x), y: CGFloat(y))
        r.zPosition = z
        node.addChild(r)
    }

    func bbcCenteredText(_ text: String, x: Float, y: Float, size: Float, color: BBCRGBA) {}
}

/// SpriteKit scene implementing the 1024x832 BBC Frame (1024x768 game picture + 64pt function-key strip)
/// with live `F12` switching between **2027 Hi-Res** and **1983 BBC Micro MODE 2** presentation.
public final class CrazyPainterScene: SKScene {
    public static let sceneWidth: CGFloat = 1024
    public static let sceneHeight: CGFloat = 832
    public static let playfieldOrigin = CGPoint(x: 112, y: 144) // Centers 800x576 between bottom HUD (64...114) and top HUD (768...832)

    private static let hiResDefaultsKey = "CrazyPainter.hiResMode"

    public let engine: GameEngine
    public let soundEngine: SoundEngine
    public let inputManager: InputManager
    public var onToggleFullScreen: (() -> Void)?

    public private(set) var hiResMode: Bool

    private let classicAtlas = ClassicSpriteAtlas()
    private let hiResAtlas = HiResSpriteAtlas()
    private let stripNode = BBCFunctionStripNode()

    private let backdropSprite = SKSpriteNode()
    private let topHudNode = SKNode()
    private let bottomHudNode = SKNode()
    private let topBandNode = SKShapeNode(rect: CGRect(x: 0, y: 768, width: 1024, height: 64))
    private let topDividerNode = SKShapeNode(rect: CGRect(x: 0, y: 767, width: 1024, height: 1.5))
    private let bottomBandNode = SKShapeNode(rect: CGRect(x: 0, y: 64, width: 1024, height: 50))
    private let bottomDividerNode = SKShapeNode(rect: CGRect(x: 0, y: 113.5, width: 1024, height: 1.5))

    private let playfieldNode = SKNode()
    private let vfxLayer = SKNode()
    private let pageLayer = SKNode()
    private let lowBatteryBannerNode = SKNode()
    private let lowBatteryLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    // Cached Hi-Res gradient backdrop textures
    private lazy var titleBackdropTex = Self.makeBackdropTexture(
        top: (0.04, 0.16, 0.18), mid: (0.05, 0.11, 0.21), bottom: (0.07, 0.05, 0.16), glow: (0.14, 0.56, 0.52, 0.22)
    )
    private lazy var stage1BackdropTex = Self.makeBackdropTexture(
        top: (0.03, 0.14, 0.14), mid: (0.04, 0.10, 0.17), bottom: (0.03, 0.06, 0.12), glow: (0.08, 0.45, 0.40, 0.18)
    )
    private lazy var stage2BackdropTex = Self.makeBackdropTexture(
        top: (0.09, 0.06, 0.22), mid: (0.06, 0.07, 0.19), bottom: (0.04, 0.03, 0.12), glow: (0.58, 0.18, 0.52, 0.18)
    )
    private lazy var bonusBackdropTex = Self.makeBackdropTexture(
        top: (0.20, 0.10, 0.16), mid: (0.14, 0.12, 0.10), bottom: (0.06, 0.10, 0.08), glow: (0.95, 0.65, 0.22, 0.20)
    )

    private var activePage: InfoPage?
    private var lastUpdateTime: TimeInterval?
    private var accumulator: Double = 0
    private var blinkClock: Double = 0
    private var builtForHiRes: Bool?

    // Top HUD labels
    private let scoreLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let highLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let stageLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let escalationLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let powerBarBg = SKShapeNode(rectOf: CGSize(width: 140, height: 10), cornerRadius: 3)
    private let powerBarFill = SKShapeNode(rectOf: CGSize(width: 136, height: 6), cornerRadius: 2)

    // Bottom HUD elements
    private var lifeIcons: [SKSpriteNode] = []
    private let jumpChargesLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let hintStatusLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    // Playfield cached layers
    private var boardFrameNode: SKShapeNode?
    private var cellNodes: [SKShapeNode] = []
    private var cellBevelNodes: [SKShapeNode] = []
    private var cellValueLabels: [SKLabelNode] = []
    private var cellValueShadowLabels: [SKLabelNode] = []
    private var railTrackNodes: [SKShapeNode] = []
    private var railGlowNodes: [SKShapeNode] = []
    private var railEdgeNodes: [SKShapeNode] = []
    private var edgeDotNodes: [[SKShapeNode]] = []
    private var nodeDotNodes: [SKShapeNode] = []
    private var commitmentHighlightNode = SKNode()
    private var builtBoardEdgeCount: Int = -1
    private var builtBoardCellCount: Int = -1

    private let playerShadow = SKShapeNode(ellipseOf: CGSize(width: 30, height: 10))
    private let playerSprite = SKSpriteNode()
    /// Where a jump is taking the player from the rail, eased as he turns a corner in mid-air.
    private var jumpLeap: CGVector?
    private var enemyShadows: [SKShapeNode] = []
    private var enemySprites: [SKSpriteNode] = []
    private let popupLayer = SKNode()
    private let bonusLayer = SKNode()

    private var didSetupScene = false

    /// A game that plays itself behind the title page. It has its own scores, so the player's are never touched.
    private lazy var titleEngine: GameEngine = {
        let g = GameEngine(highScoreStore: HighScoreStore(fileURL: nil), seed: 0x1983)
        g.prepareSnapshotStage(stageKind: .stage1Monkey)
        return g
    }()
    private var titleTurn = 0.0
    private var titleDirection: Direction?
    private var builtForTitle = false
    /// Blurs the board a little behind the Hi-Res title page.
    private let playfieldLens: SKEffectNode = {
        let lens = SKEffectNode()
        lens.filter = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: TitleBackdrop.blur])
        lens.shouldEnableEffects = false
        return lens
    }()
    private var showsTitleGame: Bool {
        if case .title = engine.screen { return true }
        return false
    }
    /// The game whose board is on show.
    private var boardEngine: GameEngine { showsTitleGame ? titleEngine : engine }

    private lazy var bbcTitleNode: SKNode = {
        let node = SKNode()
        var d = PageDrawer(node: node, z: 1)
        let y = BBCTitle.yellow, m = BBCTitle.magenta, c = BBCTitle.cyan
        TitlePanel.bbcTitle("CRAZY PAINTER", into: &d, cx: 512, cy: 626, width: 824, maxPixel: 12)
        d.z = 2
        BBCTitle.draw("CRAZY PAINTER", into: &d, cx: 512, cy: 626, width: 824, maxPixel: 12, rows: [y, y, y, m, m, c, c, c])
        return node
    }()
    private lazy var hiResTitleNode: SKNode = {
        let style = TitleLogo.Style(fade: [(0, CGColor(srgbRed: 1, green: 1, blue: 0.92, alpha: 1)), (0.38, CGColor(srgbRed: 1, green: 0.84, blue: 0.26, alpha: 1)), (0.62, CGColor(srgbRed: 1, green: 0.36, blue: 0.72, alpha: 1)), (1, CGColor(srgbRed: 0.42, green: 0.2, blue: 0.92, alpha: 1))], glow: CGColor(srgbRed: 1, green: 0.36, blue: 0.84, alpha: 1))
        guard let image = TitleLogo.image("CRAZY PAINTER", width: 1400, height: 260, style: style) else { return SKNode() }
        let node = SKSpriteNode(texture: SKTexture(cgImage: image), size: CGSize(width: 760, height: 760 * 260 / 1400))
        node.position = CGPoint(x: 512, y: 626)
        node.zPosition = 2
        return node
    }()

    public init(engine: GameEngine, soundEngine: SoundEngine, inputManager: InputManager) {
        self.engine = engine
        self.soundEngine = soundEngine
        self.inputManager = inputManager
        if UserDefaults.standard.object(forKey: Self.hiResDefaultsKey) != nil {
            self.hiResMode = UserDefaults.standard.bool(forKey: Self.hiResDefaultsKey)
        } else {
            self.hiResMode = false   // Classic the first time the game is run
        }
        self.soundEngine.hiResAudio = self.hiResMode
        super.init(size: CGSize(width: Self.sceneWidth, height: Self.sceneHeight))
        self.scaleMode = .aspectFit
        self.backgroundColor = BBCPalette.black
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func didMove(to view: SKView) {
        if !didSetupScene {
            didSetupScene = true
            removeAllChildren()

            backdropSprite.size = CGSize(width: 1024, height: 704)
            backdropSprite.position = CGPoint(x: 512, y: 416)
            backdropSprite.zPosition = 0
            addChild(backdropSprite)

            setupStaticHUD()

            playfieldNode.position = Self.playfieldOrigin
            playfieldLens.zPosition = 5
            playfieldLens.addChild(playfieldNode)
            addChild(playfieldLens)

            vfxLayer.position = Self.playfieldOrigin
            vfxLayer.zPosition = 11
            addChild(vfxLayer)

            bonusLayer.position = Self.playfieldOrigin
            bonusLayer.zPosition = 12
            addChild(bonusLayer)

            pageLayer.zPosition = 30
            addChild(pageLayer)

            stripNode.zPosition = 50
            addChild(stripNode)

            setupLowBatteryBanner()
        }

        rebuildBoardGeometryIfNeeded(force: true)
        applyHUDStyle()
        renderState()
        refreshFunctionStrip()
    }

    public func setHiResMode(_ enabled: Bool, persist: Bool = true) {
        hiResMode = enabled
        soundEngine.hiResAudio = enabled
        if persist {
            UserDefaults.standard.set(enabled, forKey: Self.hiResDefaultsKey)
        }
        vfxLayer.removeAllChildren()
        applyHUDStyle()
        rebuildBoardGeometryIfNeeded(force: true)
        renderState()
        refreshFunctionStrip()
    }

    public func showInfoPageForSnapshot(_ page: InfoPage?) {
        activePage = page
    }

    public func renderForSnapshot() {
        if !didSetupScene {
            let dummy = SKView(frame: NSRect(x: 0, y: 0, width: Self.sceneWidth, height: Self.sceneHeight))
            didMove(to: dummy)
        }
        blinkClock = 0.0
        applyHUDStyle()
        rebuildBoardGeometryIfNeeded(force: true)
        renderState()
        refreshFunctionStrip()
    }

    private func setupLowBatteryBanner() {
        lowBatteryBannerNode.removeAllChildren()
        let bg = SKShapeNode(rectOf: CGSize(width: 390, height: 32), cornerRadius: 6)
        bg.fillColor = NSColor(calibratedRed: 0.24, green: 0.09, blue: 0.03, alpha: 0.94)
        bg.strokeColor = BBCPalette.yellow
        bg.lineWidth = 2
        lowBatteryBannerNode.addChild(bg)

        lowBatteryLabel.fontSize = 14
        lowBatteryLabel.fontColor = BBCPalette.yellow
        lowBatteryLabel.verticalAlignmentMode = .center
        lowBatteryLabel.horizontalAlignmentMode = .center
        lowBatteryLabel.zPosition = 1
        lowBatteryBannerNode.addChild(lowBatteryLabel)

        lowBatteryBannerNode.position = CGPoint(x: 512, y: 744)
        lowBatteryBannerNode.zPosition = 45
        lowBatteryBannerNode.isHidden = true
        addChild(lowBatteryBannerNode)
    }

    private func setupStaticHUD() {
        topBandNode.strokeColor = .clear
        topBandNode.zPosition = 20
        topHudNode.addChild(topBandNode)

        topDividerNode.strokeColor = .clear
        topDividerNode.zPosition = 21
        topHudNode.addChild(topDividerNode)

        scoreLabel.fontSize = 22
        scoreLabel.fontColor = BBCPalette.white
        scoreLabel.horizontalAlignmentMode = .left
        scoreLabel.position = CGPoint(x: 28, y: 794)
        scoreLabel.zPosition = 22
        topHudNode.addChild(scoreLabel)

        highLabel.fontSize = 22
        highLabel.fontColor = BBCPalette.yellow
        highLabel.horizontalAlignmentMode = .center
        highLabel.position = CGPoint(x: 512, y: 794)
        highLabel.zPosition = 22
        topHudNode.addChild(highLabel)

        escalationLabel.fontSize = 22
        escalationLabel.fontColor = BBCPalette.red
        escalationLabel.horizontalAlignmentMode = .right
        escalationLabel.position = CGPoint(x: 996, y: 794)
        escalationLabel.zPosition = 22
        topHudNode.addChild(escalationLabel)

        stageLabel.fontSize = 15
        stageLabel.fontColor = BBCPalette.cyan
        stageLabel.horizontalAlignmentMode = .right
        stageLabel.position = CGPoint(x: 996, y: 773)
        stageLabel.zPosition = 22
        topHudNode.addChild(stageLabel)

        powerBarBg.position = CGPoint(x: 512, y: 779)
        powerBarBg.fillColor = BBCPalette.black
        powerBarBg.strokeColor = BBCPalette.white
        powerBarBg.lineWidth = 1.5
        powerBarBg.zPosition = 22
        topHudNode.addChild(powerBarBg)

        powerBarFill.position = CGPoint(x: 512, y: 779)
        powerBarFill.fillColor = BBCPalette.red
        powerBarFill.strokeColor = .clear
        powerBarFill.zPosition = 23
        topHudNode.addChild(powerBarFill)

        topHudNode.zPosition = 20
        addChild(topHudNode)

        bottomBandNode.strokeColor = .clear
        bottomBandNode.zPosition = 20
        bottomHudNode.addChild(bottomBandNode)

        bottomDividerNode.strokeColor = .clear
        bottomDividerNode.zPosition = 21
        bottomHudNode.addChild(bottomDividerNode)

        for i in 0..<6 {
            let icon = SKSpriteNode(texture: hiResAtlas.lifeMonkey)
            icon.size = CGSize(width: 24, height: 24)
            icon.position = CGPoint(x: 42 + CGFloat(i) * 32, y: 89)
            icon.zPosition = 22
            bottomHudNode.addChild(icon)
            lifeIcons.append(icon)
        }

        hintStatusLabel.fontSize = 15
        hintStatusLabel.fontColor = BBCPalette.yellow
        hintStatusLabel.horizontalAlignmentMode = .center
        hintStatusLabel.position = CGPoint(x: 512, y: 82)
        hintStatusLabel.zPosition = 22
        bottomHudNode.addChild(hintStatusLabel)

        jumpChargesLabel.fontSize = 23
        jumpChargesLabel.fontColor = BBCPalette.cyan
        jumpChargesLabel.horizontalAlignmentMode = .right
        jumpChargesLabel.position = CGPoint(x: 992, y: 80)
        jumpChargesLabel.zPosition = 22
        bottomHudNode.addChild(jumpChargesLabel)

        bottomHudNode.zPosition = 20
        addChild(bottomHudNode)
    }

    private func applyHUDStyle() {
        if hiResMode {
            topBandNode.fillColor = NSColor(srgbRed: 0.04, green: 0.06, blue: 0.11, alpha: 1.0)
            bottomBandNode.fillColor = NSColor(srgbRed: 0.04, green: 0.06, blue: 0.11, alpha: 1.0)
            topDividerNode.fillColor = NSColor(srgbRed: 0.25, green: 0.62, blue: 0.72, alpha: 0.55)
            bottomDividerNode.fillColor = NSColor(srgbRed: 0.25, green: 0.62, blue: 0.72, alpha: 0.55)
            topDividerNode.isHidden = false
            bottomDividerNode.isHidden = false
            highLabel.fontColor = NSColor(srgbRed: 1.0, green: 0.86, blue: 0.34, alpha: 1.0)
            escalationLabel.fontColor = NSColor(srgbRed: 1.0, green: 0.34, blue: 0.42, alpha: 1.0)
            stageLabel.fontColor = NSColor(srgbRed: 0.42, green: 0.90, blue: 0.98, alpha: 1.0)
            backdropSprite.isHidden = false
        } else {
            topBandNode.fillColor = BBCPalette.black
            bottomBandNode.fillColor = BBCPalette.black
            topDividerNode.isHidden = true
            bottomDividerNode.isHidden = true
            highLabel.fontColor = BBCPalette.yellow
            escalationLabel.fontColor = BBCPalette.red
            stageLabel.fontColor = BBCPalette.cyan
            backdropSprite.isHidden = true
        }
    }

    // MARK: - Input & Function Key Handling

    public func handleKeyDown(_ event: NSEvent) {
        if let fKey = BBCFunctionStripNode.fKeyCodes[event.keyCode] {
            if !event.isARepeat {
                pressFunctionKey(fKey)
            }
            return
        }

        if case .highScoreEntry = engine.screen {
            handleHighScoreKeyDown(event)
            return
        }

        if event.keyCode == 53 && !event.isARepeat {
            if activePage != nil {
                activePage = nil
                refreshFunctionStrip()
            } else {
                inputManager.controllerSession.clearPauseBanner()
                engine.togglePause()
                refreshFunctionStrip()
            }
            return
        }

        if activePage != nil {
            if !event.isARepeat && (event.keyCode == 49 || event.keyCode == 36) {
                activePage = nil
                if case .title = engine.screen {
                    engine.startNewGame()
                }
                refreshFunctionStrip()
            }
            return
        }

        if case .title = engine.screen {
            if !event.isARepeat && (event.keyCode == 49 || event.keyCode == 36) {
                inputManager.controllerSession.clearPauseBanner()
                engine.startNewGame()
                refreshFunctionStrip()
                return
            }
        }

        _ = inputManager.handleKeyDown(event)
    }

    public func handleKeyUp(_ event: NSEvent) {
        inputManager.handleKeyUp(event)
    }

    public func handleFlagsChanged(_ event: NSEvent) {
        inputManager.handleFlagsChanged(event)
    }

    private func handleHighScoreKeyDown(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        switch event.keyCode {
        case 126: engine.moveHighScoreLetter(delta: 1)
        case 125: engine.moveHighScoreLetter(delta: -1)
        case 123: engine.moveHighScoreCursor(delta: -1)
        case 124: engine.moveHighScoreCursor(delta: 1)
        case 36, 76: engine.submitHighScore()
        case 51: engine.moveHighScoreCursor(delta: -1)
        default:
            if let chars = event.charactersIgnoringModifiers, let first = chars.first {
                engine.typeHighScoreCharacter(first)
            }
        }
    }

    /// The controller away from play. Picking it up to start chooses it, whatever F8 says.
    private func handlePad(_ press: PadPress) {
        switch engine.screen {
        case .title:
            guard press == .confirm || press == .start else { return }
            inputManager.controllerSession.selectMode(.joystick)
            inputManager.waitForPadRelease()
            pressFunctionKey(1)
        case .highScoreEntry:
            switch press {
            case .up: engine.moveHighScoreLetter(delta: 1)
            case .down: engine.moveHighScoreLetter(delta: -1)
            case .left, .back: engine.moveHighScoreCursor(delta: -1)
            case .right: engine.moveHighScoreCursor(delta: 1)
            case .confirm: engine.confirmHighScoreCharOrSubmit()
            case .start: engine.submitHighScore()
            }
        default:
            break
        }
    }

    public func handleMouseDown(at viewPoint: CGPoint) {
        let scenePoint = convertPoint(fromView: viewPoint)
        if let fKey = stripNode.hitTestKey(atScenePoint: scenePoint) {
            pressFunctionKey(fKey)
        }
    }

    public func handleMouseMoved(at viewPoint: CGPoint?) {
        guard let vp = viewPoint else {
            stripNode.setHover(atScenePoint: nil)
            return
        }
        let scenePoint = convertPoint(fromView: vp)
        stripNode.setHover(atScenePoint: scenePoint)
    }

    public func pressFunctionKey(_ f: Int) {
        switch f {
        case 1: // PLAY / RESUME
            activePage = nil
            inputManager.controllerSession.clearPauseBanner()
            if case .title = engine.screen {
                engine.startNewGame()
            } else if engine.isPaused {
                engine.setPaused(false)
            }
        case 2: // PAUSE
            if case .title = engine.screen { break }
            activePage = nil
            if engine.isPaused { inputManager.controllerSession.clearPauseBanner() }
            engine.togglePause()
        case 3: // SOUND
            soundEngine.sfxEnabled.toggle()
        case 4: // MUSIC
            soundEngine.musicEnabled.toggle()
        case 5: // HI-SCORES
            togglePage(.highScores)
        case 6: // CONTROLS
            togglePage(.controls)
        case 7: // RULES
            togglePage(.rules)
        case 8: // CONTROL (KEYS / JOYSTICK)
            let isTitle: Bool
            if case .title = engine.screen { isTitle = true } else { isTitle = false }
            if (isTitle || engine.isPaused) && inputManager.controllerSession.canToggleF8 {
                inputManager.controllerSession.cycleMode()
            }
        case 9: // RESTART
            activePage = nil
            vfxLayer.removeAllChildren()
            inputManager.controllerSession.clearPauseBanner()
            engine.restartGame()
        case 10: // FULL SCREEN
            onToggleFullScreen?()
        case 11: // END GAME / TITLE
            activePage = nil
            vfxLayer.removeAllChildren()
            inputManager.controllerSession.clearPauseBanner()
            engine.returnToTitle()
        case 12: // LIVE TOGGLE: 2027 HI-RES / 1983 BBC MICRO
            setHiResMode(!hiResMode, persist: true)
            return
        default:
            break
        }
        refreshFunctionStrip()
    }

    private func togglePage(_ page: InfoPage) {
        if activePage == page {
            activePage = nil
        } else {
            activePage = page
            if case .playing = engine.screen {
                engine.setPaused(true)
            }
        }
    }

    // MARK: - Frame Loop

    public override func update(_ currentTime: TimeInterval) {
        let rawDt: Double
        if let last = lastUpdateTime {
            rawDt = min(0.05, max(0.0, currentTime - last))
        } else {
            rawDt = GameConfig.fixedDeltaTime
        }
        lastUpdateTime = currentTime
        blinkClock += rawDt

        let isTitle: Bool
        if case .title = engine.screen { isTitle = true } else { isTitle = false }
        let isEntry: Bool
        if case .highScoreEntry = engine.screen { isEntry = true } else { isEntry = false }
        let isActivePlaying = !isTitle && !isEntry && !engine.isPaused && activePage == nil
        let ctrlTick = inputManager.controllerSession.tick(
            dt: rawDt,
            isPlaying: isActivePlaying,
            isPaused: engine.isPaused,
            allowBatteryPopup: !isEntry
        )
        if ctrlTick.shouldAutoPause {
            engine.setPaused(true)
        }
        for press in inputManager.padPresses(dt: rawDt) { handlePad(press) }
        if inputManager.controllerSession.showLowBatteryBanner {
            lowBatteryLabel.text = "CONTROLLER BATTERY LOW: \(inputManager.controllerSession.lowBatteryToastPercent)%"
            lowBatteryBannerNode.isHidden = false
        } else {
            lowBatteryBannerNode.isHidden = true
        }

        if activePage == nil {
            accumulator += rawDt
            while accumulator >= GameConfig.fixedDeltaTime {
                let playerInput = inputManager.pollInput { [weak self] in
                    self?.engine.togglePause()
                    self?.refreshFunctionStrip()
                }
                engine.step(dt: GameConfig.fixedDeltaTime, input: playerInput)
                if showsTitleGame { stepTitleGame(dt: GameConfig.fixedDeltaTime) }
                accumulator -= GameConfig.fixedDeltaTime
            }
        } else {
            _ = inputManager.pollInput {}
        }

        let events = engine.drainEvents()
        soundEngine.handleEvents(events)
        inputManager.rumble(for: events)
        if hiResMode {
            spawnHiResVFX(for: events)
        }
        updateMusicMood()

        renderState()
        refreshFunctionStrip()
    }

    private func spawnHiResVFX(for events: [GameEvent]) {
        for event in events {
            switch event {
            case .cellFilled(let isStage2, _, let pos):
                let col = isStage2
                    ? NSColor(srgbRed: 1.0, green: 0.36, blue: 0.44, alpha: 0.95)
                    : NSColor(srgbRed: 0.34, green: 0.72, blue: 1.0, alpha: 0.95)
                spawnRingBurst(at: CGPoint(x: pos.x, y: pos.y), color: col, radius: 56, sparkles: 10)
            case .enemyCaptured(_, let pos):
                spawnRingBurst(
                    at: CGPoint(x: pos.x, y: pos.y),
                    color: NSColor(srgbRed: 1.0, green: 0.88, blue: 0.28, alpha: 1.0),
                    radius: 46, sparkles: 12
                )
            case .powerModeStarted:
                spawnRingBurst(
                    at: CGPoint(x: 400, y: 288),
                    color: NSColor(srgbRed: 1.0, green: 0.82, blue: 0.24, alpha: 0.9),
                    radius: 210, sparkles: 16
                )
            case .bonusWon:
                spawnRingBurst(
                    at: CGPoint(x: 400, y: 60),
                    color: NSColor(srgbRed: 1.0, green: 0.90, blue: 0.32, alpha: 1.0),
                    radius: 90, sparkles: 14
                )
            default:
                break
            }
        }
    }

    private func spawnRingBurst(at point: CGPoint, color: NSColor, radius: CGFloat, sparkles: Int) {
        let ring = SKShapeNode(circleOfRadius: 12)
        ring.position = point
        ring.fillColor = .clear
        ring.strokeColor = color
        ring.lineWidth = 4
        ring.zPosition = 2
        vfxLayer.addChild(ring)
        let ringAnim = SKAction.group([
            SKAction.scale(to: radius / 12.0, duration: 0.38),
            SKAction.fadeOut(withDuration: 0.38)
        ])
        ring.run(SKAction.sequence([ringAnim, SKAction.removeFromParent()]))

        for i in 0..<sparkles {
            let angle = (CGFloat(i) / CGFloat(sparkles)) * (.pi * 2)
            let dot = SKShapeNode(circleOfRadius: 4.5)
            dot.fillColor = i % 2 == 0 ? color : .white
            dot.strokeColor = .clear
            dot.position = point
            dot.zPosition = 3
            vfxLayer.addChild(dot)
            let dest = CGPoint(x: point.x + cos(angle) * radius, y: point.y + sin(angle) * radius)
            let anim = SKAction.group([
                SKAction.move(to: dest, duration: 0.42),
                SKAction.fadeOut(withDuration: 0.42),
                SKAction.scale(to: 0.25, duration: 0.42)
            ])
            dot.run(SKAction.sequence([anim, SKAction.removeFromParent()]))
        }
    }

    private func updateMusicMood() {
        if engine.isPaused || activePage != nil {
            soundEngine.setMood(.silent)
            return
        }
        switch engine.screen {
        case .title:
            soundEngine.setMood(.title)
        case .playing:
            soundEngine.setMood(engine.powerModeTimer > 0 ? .powerMode : .normal)
        case .bonusStage:
            soundEngine.setMood(.bonus)
        case .stageIntro, .lifeLost, .stageClear, .gameOver, .highScoreEntry:
            soundEngine.setMood(.silent)
        }
    }

    // MARK: - Rendering

    private func renderState() {
        scoreLabel.text = String(format: "SCORE %06d", engine.score)
        highLabel.text = String(format: "HIGH %06d", engine.highScore)

        let markers = String(repeating: ">>", count: max(1, min(6, engine.loopNumber)))
        escalationLabel.text = markers
        stageLabel.text = "LOOP \(engine.loopNumber)  STAGE \(engine.currentStageKind.displayNumber)"

        if engine.powerModeTimer > 0, case .playing = engine.screen {
            powerBarBg.isHidden = false
            powerBarFill.isHidden = false
            let ratio = CGFloat(max(0, min(1, engine.powerModeTimer / GameConfig.powerModeDuration(loop: engine.loopNumber))))
            powerBarFill.xScale = max(0.01, ratio)
            powerBarFill.fillColor = (Int(blinkClock * 10) % 2 == 0)
                ? BBCPalette.white
                : (hiResMode ? NSColor(srgbRed: 1.0, green: 0.26, blue: 0.36, alpha: 1.0) : BBCPalette.red)
        } else {
            powerBarBg.isHidden = true
            powerBarFill.isHidden = true
        }

        let iconTex: SKTexture
        if hiResMode {
            iconTex = engine.currentStageKind == .stage1Monkey ? hiResAtlas.lifeMonkey : hiResAtlas.lifeRoller
        } else {
            iconTex = engine.currentStageKind == .stage1Monkey ? classicAtlas.lifeMonkey : classicAtlas.lifeRoller
        }
        let reserveLives = max(0, engine.lives - 1)
        for (i, icon) in lifeIcons.enumerated() {
            icon.texture = iconTex
            icon.size = hiResMode ? HiResSpriteAtlas.size(for: iconTex, targetHeight: 26) : CGSize(width: 24, height: 24)
            icon.isHidden = i >= reserveLives
        }

        let stars = String(repeating: "*", count: max(0, engine.player.jumpCharges))
        jumpChargesLabel.text = stars.isEmpty ? "JUMP: ---" : "JUMP: \(stars)"
        jumpChargesLabel.fontColor = engine.player.jumpCharges > 0
            ? (hiResMode ? NSColor(srgbRed: 0.38, green: 0.94, blue: 1.0, alpha: 1.0) : BBCPalette.cyan)
            : (hiResMode ? NSColor(srgbRed: 1.0, green: 0.36, blue: 0.42, alpha: 1.0) : BBCPalette.red)

        if case .playing = engine.screen,
           engine.currentStageKind == .stage2Roller,
           !engine.stageRules.committedCandidates.isEmpty {
            hintStatusLabel.text = "FINISH COMMITTED YELLOW RECTANGLE"
            hintStatusLabel.fontColor = BBCPalette.yellow
        } else if case .playing = engine.screen, engine.powerModeTimer > 0 {
            hintStatusLabel.text = "POWER MODE! CATCH THE ENEMIES!"
            hintStatusLabel.fontColor = BBCPalette.white
        } else {
            hintStatusLabel.text = ""
        }

        // Update cached backdrop mood in Hi-Res mode
        if hiResMode {
            backdropSprite.isHidden = false
            switch engine.screen {
            case .title:
                backdropSprite.texture = activePage == nil ? stage1BackdropTex : titleBackdropTex
            case .highScoreEntry:
                backdropSprite.texture = titleBackdropTex
            case .bonusStage:
                backdropSprite.texture = bonusBackdropTex
            default:
                backdropSprite.texture = engine.currentStageKind == .stage2Roller ? stage2BackdropTex : stage1BackdropTex
            }
        } else {
            backdropSprite.isHidden = true
        }

        if let page = activePage {
            playfieldNode.isHidden = true
            vfxLayer.isHidden = true
            bonusLayer.isHidden = true
            renderInfoPage(page)
            return
        }

        playfieldLens.shouldEnableEffects = false
        switch engine.screen {
        case .title:
            playfieldNode.isHidden = false
            vfxLayer.isHidden = true
            bonusLayer.isHidden = true
            renderBoardPlayfield()
            renderTitlePage()
            playfieldLens.shouldEnableEffects = hiResMode

        case .stageIntro(let stageKind, let loop, _):
            playfieldNode.isHidden = false
            vfxLayer.isHidden = false
            bonusLayer.isHidden = true
            renderBoardPlayfield()
            renderStageIntroOverlay(stageKind: stageKind, loop: loop)

        case .playing, .lifeLost, .stageClear:
            playfieldNode.isHidden = false
            vfxLayer.isHidden = false
            bonusLayer.isHidden = true
            pageLayer.removeAllChildren()
            renderBoardPlayfield()
            if engine.isPaused {
                renderPausedOverlay()
            } else if case .lifeLost = engine.screen {
                renderCenterBanner("OUCH!", color: BBCPalette.red)
            } else if case .stageClear = engine.screen {
                renderCenterBanner("STAGE CLEAR!", color: BBCPalette.yellow)
            }

        case .bonusStage(let bonus):
            playfieldNode.isHidden = true
            vfxLayer.isHidden = false
            bonusLayer.isHidden = false
            pageLayer.removeAllChildren()
            renderBonusStage(bonus)
            if engine.isPaused {
                renderPausedOverlay()
            }

        case .gameOver:
            playfieldNode.isHidden = false
            vfxLayer.isHidden = false
            bonusLayer.isHidden = true
            renderBoardPlayfield()
            renderCenterBanner("GAME OVER", color: BBCPalette.red)

        case .highScoreEntry(let initials, let cursorIndex, let finalScore):
            playfieldNode.isHidden = true
            vfxLayer.isHidden = true
            bonusLayer.isHidden = true
            renderHighScoreEntry(initials: initials, cursorIndex: cursorIndex, finalScore: finalScore)
        }
    }

    // MARK: - Board Playfield Rendering

    private func rebuildBoardGeometryIfNeeded(force: Bool = false) {
        let board = boardEngine.board
        if !force && builtBoardEdgeCount == board.edges.count && builtBoardCellCount == board.cells.count && builtForHiRes == hiResMode && builtForTitle == showsTitleGame {
            return
        }
        builtBoardEdgeCount = board.edges.count
        builtBoardCellCount = board.cells.count
        builtForHiRes = hiResMode
        builtForTitle = showsTitleGame

        playfieldNode.removeAllChildren()
        boardFrameNode = nil
        cellNodes.removeAll()
        cellBevelNodes.removeAll()
        cellValueLabels.removeAll()
        cellValueShadowLabels.removeAll()
        railTrackNodes.removeAll()
        railGlowNodes.removeAll()
        railEdgeNodes.removeAll()
        edgeDotNodes.removeAll()
        nodeDotNodes.removeAll()
        enemyShadows.removeAll()
        enemySprites.removeAll()
        commitmentHighlightNode.removeAllChildren()
        popupLayer.removeAllChildren()

        // Hi-Res framed dark board backing behind rails
        if hiResMode {
            let frameRect = CGRect(x: -18, y: -18, width: BoardGraph.worldWidth + 36, height: BoardGraph.worldHeight + 36)
            let frame = SKShapeNode(rect: frameRect, cornerRadius: 16)
            frame.fillColor = NSColor(srgbRed: 0.03, green: 0.05, blue: 0.09, alpha: 0.78)
            frame.strokeColor = NSColor(srgbRed: 0.30, green: 0.68, blue: 0.80, alpha: 0.42)
            frame.lineWidth = 2.5
            frame.zPosition = 0
            playfieldNode.addChild(frame)
            boardFrameNode = frame
        }

        // 1. Cells
        for cell in board.cells {
            let rect = CGRect(x: cell.bounds.x, y: cell.bounds.y, width: cell.bounds.width, height: cell.bounds.height)
            let node = hiResMode
                ? SKShapeNode(rect: rect.insetBy(dx: 3, dy: 3), cornerRadius: 8)
                : SKShapeNode(rect: rect)
            node.strokeColor = .clear
            node.fillColor = .clear
            node.zPosition = 1
            playfieldNode.addChild(node)
            cellNodes.append(node)

            // Hi-Res subtle top glass sheen strip
            let bevelHeight = max(8, cell.bounds.height * 0.17)
            let bevelRect = CGRect(
                x: cell.bounds.x + 8,
                y: cell.bounds.y + cell.bounds.height - bevelHeight - 8,
                width: max(8, cell.bounds.width - 16),
                height: bevelHeight
            )
            let bevel = SKShapeNode(rect: bevelRect, cornerRadius: 5)
            bevel.fillColor = NSColor(white: 1.0, alpha: 0.13)
            bevel.strokeColor = .clear
            bevel.isHidden = true
            bevel.zPosition = 1.5
            playfieldNode.addChild(bevel)
            cellBevelNodes.append(bevel)

            let shadowLbl = SKLabelNode(fontNamed: "Menlo-Bold")
            shadowLbl.fontSize = hiResMode ? 22 : 20
            shadowLbl.fontColor = NSColor(white: 0.0, alpha: 0.7)
            shadowLbl.horizontalAlignmentMode = .center
            shadowLbl.verticalAlignmentMode = .center
            shadowLbl.position = CGPoint(x: cell.bounds.center.x + 1.5, y: cell.bounds.center.y - 1.5)
            shadowLbl.zPosition = 1.9
            shadowLbl.isHidden = true
            playfieldNode.addChild(shadowLbl)
            cellValueShadowLabels.append(shadowLbl)

            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.fontSize = hiResMode ? 22 : 20
            lbl.horizontalAlignmentMode = .center
            lbl.verticalAlignmentMode = .center
            lbl.position = CGPoint(x: cell.bounds.center.x, y: cell.bounds.center.y)
            lbl.zPosition = 2
            playfieldNode.addChild(lbl)
            cellValueLabels.append(lbl)
        }

        commitmentHighlightNode.zPosition = 2.5
        playfieldNode.addChild(commitmentHighlightNode)

        // 2. Rails & collectible beads
        for edge in board.edges {
            let pA = board.node(edge.nodeA).position
            let pB = board.node(edge.nodeB).position
            let dx = pB.x - pA.x
            let dy = pB.y - pA.y

            let path = CGMutablePath()
            path.move(to: CGPoint(x: pA.x, y: pA.y))
            path.addLine(to: CGPoint(x: pB.x, y: pB.y))

            if hiResMode {
                let track = SKShapeNode(path: path)
                track.strokeColor = NSColor(srgbRed: 0.05, green: 0.07, blue: 0.12, alpha: 0.92)
                track.lineWidth = 10.5
                track.lineCap = .round
                track.zPosition = 2.7
                playfieldNode.addChild(track)
                railTrackNodes.append(track)

                let glow = SKShapeNode(path: path)
                glow.strokeColor = NSColor(srgbRed: 0.95, green: 0.18, blue: 0.78, alpha: 0.25)
                glow.lineWidth = 9.0
                glow.lineCap = .round
                glow.zPosition = 2.9
                playfieldNode.addChild(glow)
                railGlowNodes.append(glow)
            }

            let railLine = SKShapeNode(path: path)
            railLine.strokeColor = hiResMode
                ? NSColor(srgbRed: 0.96, green: 0.28, blue: 0.84, alpha: 0.96)
                : BBCPalette.magenta
            railLine.lineWidth = hiResMode ? 4.5 : 5.0
            railLine.lineCap = hiResMode ? .round : .square
            railLine.zPosition = 3
            playfieldNode.addChild(railLine)
            railEdgeNodes.append(railLine)

            var dotsForEdge: [SKShapeNode] = []
            for dot in edge.dots {
                let bead = hiResMode
                    ? SKShapeNode(circleOfRadius: 5.0)
                    : SKShapeNode(rectOf: CGSize(width: 9, height: 9), cornerRadius: 2)
                bead.fillColor = hiResMode
                    ? NSColor(srgbRed: 0.62, green: 0.98, blue: 1.0, alpha: 1.0)
                    : BBCPalette.cyan
                bead.strokeColor = hiResMode
                    ? NSColor(srgbRed: 0.0, green: 0.72, blue: 0.95, alpha: 0.85)
                    : .clear
                bead.lineWidth = hiResMode ? 1.5 : 0
                bead.position = CGPoint(x: pA.x + dx * dot.t, y: pA.y + dy * dot.t)
                bead.zPosition = 4.5
                playfieldNode.addChild(bead)
                dotsForEdge.append(bead)
            }
            edgeDotNodes.append(dotsForEdge)
        }

        for node in board.nodes {
            let bead = hiResMode
                ? SKShapeNode(circleOfRadius: 5.2)
                : SKShapeNode(rectOf: CGSize(width: 9, height: 9), cornerRadius: 2)
            bead.fillColor = hiResMode
                ? NSColor(srgbRed: 0.72, green: 1.0, blue: 1.0, alpha: 1.0)
                : BBCPalette.cyan
            bead.strokeColor = hiResMode
                ? NSColor(srgbRed: 0.0, green: 0.75, blue: 0.96, alpha: 0.9)
                : .clear
            bead.lineWidth = hiResMode ? 1.5 : 0
            bead.position = CGPoint(x: node.position.x, y: node.position.y)
            bead.zPosition = 4.5
            playfieldNode.addChild(bead)
            nodeDotNodes.append(bead)
        }

        // 3. Player shadow & sprite
        playerShadow.fillColor = NSColor(white: 0.0, alpha: 0.45)
        playerShadow.strokeColor = .clear
        playerShadow.zPosition = 7.4
        playerShadow.isHidden = !hiResMode
        playfieldNode.addChild(playerShadow)

        playerSprite.zPosition = 8
        playfieldNode.addChild(playerSprite)

        popupLayer.zPosition = 12
        playfieldNode.addChild(popupLayer)
    }

    private func renderBoardPlayfield() {
        rebuildBoardGeometryIfNeeded()
        let board = boardEngine.board
        let isStage2 = (boardEngine.currentStageKind == .stage2Roller)

        // Cells
        for (i, cell) in board.cells.enumerated() {
            let node = cellNodes[i]
            let bevel = cellBevelNodes[i]
            let lbl = cellValueLabels[i]
            let shadowLbl = cellValueShadowLabels[i]

            if cell.isFilled {
                if hiResMode {
                    node.fillColor = isStage2
                        ? NSColor(srgbRed: 0.80, green: 0.16, blue: 0.24, alpha: 0.92)
                        : NSColor(srgbRed: 0.12, green: 0.38, blue: 0.86, alpha: 0.90)
                    node.strokeColor = isStage2
                        ? NSColor(srgbRed: 1.0, green: 0.56, blue: 0.58, alpha: 0.45)
                        : NSColor(srgbRed: 0.52, green: 0.82, blue: 1.0, alpha: 0.45)
                    node.lineWidth = 1.5
                    bevel.isHidden = false
                } else {
                    node.fillColor = isStage2 ? BBCPalette.red : BBCPalette.blue
                    node.strokeColor = .clear
                    bevel.isHidden = true
                }
                lbl.isHidden = true
                shadowLbl.isHidden = true
            } else {
                node.fillColor = hiResMode
                    ? NSColor(srgbRed: 0.06, green: 0.09, blue: 0.15, alpha: 0.55)
                    : .clear
                node.strokeColor = .clear
                bevel.isHidden = true

                if isStage2 {
                    lbl.isHidden = false
                    lbl.text = "\(cell.stage2Points)"
                    let isCommitted = boardEngine.stageRules.committedCandidates.contains(cell.id)
                    lbl.fontColor = isCommitted
                        ? BBCPalette.yellow
                        : (hiResMode ? NSColor(srgbRed: 0.86, green: 0.92, blue: 1.0, alpha: 0.88) : BBCPalette.white)
                    shadowLbl.isHidden = !hiResMode
                    shadowLbl.text = "\(cell.stage2Points)"
                } else {
                    lbl.isHidden = true
                    shadowLbl.isHidden = true
                }
            }
        }

        // Stage 2 committed candidates
        commitmentHighlightNode.removeAllChildren()
        if isStage2 && !boardEngine.stageRules.committedCandidates.isEmpty {
            for cid in boardEngine.stageRules.committedCandidates {
                let cell = board.cell(cid)
                let boxRect = CGRect(
                    x: cell.bounds.x + 5,
                    y: cell.bounds.y + 5,
                    width: cell.bounds.width - 10,
                    height: cell.bounds.height - 10
                )
                let box = hiResMode
                    ? SKShapeNode(rect: boxRect, cornerRadius: 8)
                    : SKShapeNode(rect: boxRect)
                box.fillColor = hiResMode ? NSColor(srgbRed: 1.0, green: 0.85, blue: 0.18, alpha: 0.10) : .clear
                box.strokeColor = BBCPalette.yellow
                box.lineWidth = hiResMode ? 3.0 : 2.5
                commitmentHighlightNode.addChild(box)
            }
        }

        // Rails & collectible beads
        let committed = boardEngine.stageRules.committedCandidates
        for (i, edge) in board.edges.enumerated() {
            let isCommittedEdge = isStage2 && !committed.isEmpty && !committed.isDisjoint(with: Set(edge.adjacentCells))
            if hiResMode {
                railEdgeNodes[i].strokeColor = isCommittedEdge
                    ? NSColor(srgbRed: 1.0, green: 0.88, blue: 0.25, alpha: 1.0)
                    : NSColor(srgbRed: 0.96, green: 0.28, blue: 0.84, alpha: 0.96)
                if i < railGlowNodes.count {
                    railGlowNodes[i].strokeColor = isCommittedEdge
                        ? NSColor(srgbRed: 1.0, green: 0.78, blue: 0.10, alpha: 0.36)
                        : NSColor(srgbRed: 0.96, green: 0.18, blue: 0.78, alpha: 0.24)
                }
            } else {
                railEdgeNodes[i].strokeColor = isCommittedEdge ? BBCPalette.yellow : BBCPalette.magenta
            }
            for (j, dot) in edge.dots.enumerated() {
                let bead = edgeDotNodes[i][j]
                bead.isHidden = dot.isCollected
                if !dot.isCollected {
                    if hiResMode {
                        bead.fillColor = isCommittedEdge
                            ? NSColor(srgbRed: 1.0, green: 0.94, blue: 0.56, alpha: 1.0)
                            : NSColor(srgbRed: 0.68, green: 0.98, blue: 1.0, alpha: 1.0)
                        bead.strokeColor = isCommittedEdge
                            ? NSColor(srgbRed: 0.95, green: 0.62, blue: 0.05, alpha: 0.9)
                            : NSColor(srgbRed: 0.0, green: 0.70, blue: 0.95, alpha: 0.85)
                    } else {
                        bead.fillColor = isCommittedEdge ? BBCPalette.yellow : BBCPalette.cyan
                    }
                }
            }
        }
        for (k, node) in board.nodes.enumerated() {
            let bead = nodeDotNodes[k]
            bead.isHidden = !node.hasDot
            if node.hasDot {
                let touchesCommitted = isStage2 && !committed.isEmpty && node.neighbors.values.contains { link in
                    !committed.isDisjoint(with: Set(board.edges[link.edge.rawValue].adjacentCells))
                }
                if hiResMode {
                    bead.fillColor = touchesCommitted
                        ? NSColor(srgbRed: 1.0, green: 0.94, blue: 0.56, alpha: 1.0)
                        : NSColor(srgbRed: 0.72, green: 1.0, blue: 1.0, alpha: 1.0)
                    bead.strokeColor = touchesCommitted
                        ? NSColor(srgbRed: 0.95, green: 0.62, blue: 0.05, alpha: 0.9)
                        : NSColor(srgbRed: 0.0, green: 0.72, blue: 0.96, alpha: 0.9)
                } else {
                    bead.fillColor = touchesCommitted ? BBCPalette.yellow : BBCPalette.cyan
                }
            }
        }

        // Player sprite
        let pPos = board.worldPosition(of: boardEngine.player.rail)
        // A jump goes up over an enemy on a level rail, and out to the side of one on an upright rail,
        // towards the middle of the board. The shadow stays on the rail.
        let player = boardEngine.player
        let upright = player.direction == .up || player.direction == .down
        let leap = upright ? CGVector(dx: pPos.x < BoardGraph.worldWidth / 2 ? 40 : -40, dy: 8) : CGVector(dx: 0, dy: 46)
        if player.jumpHeight == 0 || jumpLeap == nil {
            jumpLeap = leap
        } else if let was = jumpLeap {
            jumpLeap = CGVector(dx: was.dx + (leap.dx - was.dx) * 0.2, dy: was.dy + (leap.dy - was.dy) * 0.2)
        }
        let height = CGFloat(player.jumpHeight), way = jumpLeap ?? leap
        playerSprite.position = CGPoint(x: pPos.x + way.dx * height, y: pPos.y + (hiResMode ? 4 : 0) + way.dy * height)
        playerShadow.setScale(1 - 0.3 * height)
        playerShadow.position = CGPoint(x: pPos.x, y: pPos.y - 16)
        playerShadow.isHidden = !hiResMode

        let pFrame = Int(boardEngine.player.animPhase) % 2
        if isStage2 {
            let tex: SKTexture
            if hiResMode {
                tex = boardEngine.player.isJumping ? hiResAtlas.rollerJump[pFrame] : hiResAtlas.rollerWalk[pFrame]
                playerSprite.texture = tex
                playerSprite.size = HiResSpriteAtlas.size(for: tex, targetHeight: 44)
            } else {
                tex = boardEngine.player.isJumping ? classicAtlas.rollerJump[pFrame] : classicAtlas.rollerWalk[pFrame]
                playerSprite.texture = tex
                playerSprite.size = CGSize(width: 32, height: 32)
            }
            playerSprite.xScale = (boardEngine.player.direction == .left) ? -1.0 : 1.0
        } else {
            playerSprite.xScale = 1.0
            let isPlayingActive: Bool
            if case .playing = boardEngine.screen { isPlayingActive = true } else { isPlayingActive = false }
            let tex: SKTexture
            if !isPlayingActive || !boardEngine.player.isMoving {
                let idleFrame = Int(blinkClock * 3) % 2
                if hiResMode {
                    tex = boardEngine.player.isJumping ? hiResAtlas.monkeyJumpFront[idleFrame] : hiResAtlas.monkeyFront[idleFrame]
                } else {
                    tex = boardEngine.player.isJumping ? classicAtlas.monkeyJumpFront[idleFrame] : classicAtlas.monkeyFront[idleFrame]
                }
            } else {
                switch boardEngine.player.direction {
                case .left:
                    tex = hiResMode
                        ? (boardEngine.player.isJumping ? hiResAtlas.monkeyJumpLeft[pFrame] : hiResAtlas.monkeyLeft[pFrame])
                        : (boardEngine.player.isJumping ? classicAtlas.monkeyJumpLeft[pFrame] : classicAtlas.monkeyLeft[pFrame])
                case .right:
                    tex = hiResMode
                        ? (boardEngine.player.isJumping ? hiResAtlas.monkeyJumpRight[pFrame] : hiResAtlas.monkeyRight[pFrame])
                        : (boardEngine.player.isJumping ? classicAtlas.monkeyJumpRight[pFrame] : classicAtlas.monkeyRight[pFrame])
                case .up, .down:
                    tex = hiResMode
                        ? (boardEngine.player.isJumping ? hiResAtlas.monkeyJumpClimb[pFrame] : hiResAtlas.monkeyClimb[pFrame])
                        : (boardEngine.player.isJumping ? classicAtlas.monkeyJumpClimb[pFrame] : classicAtlas.monkeyClimb[pFrame])
                }
            }
            playerSprite.texture = tex
            playerSprite.size = hiResMode ? HiResSpriteAtlas.size(for: tex, targetHeight: 48) : CGSize(width: 36, height: 36)
        }
        if boardEngine.player.spawnInvulnTimer > 0 && !boardEngine.player.isJumping {
            playerSprite.alpha = (Int(blinkClock * 14) % 2 == 0) ? 0.35 : 1.0
        } else {
            playerSprite.alpha = 1.0
        }

        // Enemy shadows & sprites
        while enemySprites.count < boardEngine.enemies.count {
            let sh = SKShapeNode(ellipseOf: CGSize(width: 28, height: 9))
            sh.fillColor = NSColor(white: 0.0, alpha: 0.42)
            sh.strokeColor = .clear
            sh.zPosition = 6.4
            sh.isHidden = !hiResMode
            playfieldNode.addChild(sh)
            enemyShadows.append(sh)

            let s = SKSpriteNode()
            s.zPosition = 7
            playfieldNode.addChild(s)
            enemySprites.append(s)
        }
        for (i, sprite) in enemySprites.enumerated() {
            let shadow = enemyShadows[i]
            if i >= boardEngine.enemies.count {
                sprite.isHidden = true
                shadow.isHidden = true
                continue
            }
            let enemy = boardEngine.enemies[i]
            if case .respawning = enemy.mode {
                sprite.isHidden = true
                shadow.isHidden = true
                continue
            }
            sprite.isHidden = false
            let ePos = board.worldPosition(of: enemy.rail)
            sprite.position = CGPoint(x: ePos.x, y: ePos.y + (hiResMode ? 6 : 0))
            shadow.position = CGPoint(x: ePos.x, y: ePos.y - 18)
            shadow.isHidden = !hiResMode

            let eFrame = Int(enemy.animPhase) % 2
            let vulnFlash = Int(blinkClock * 12) % 2
            if isStage2 {
                let tex: SKTexture
                if hiResMode {
                    tex = enemy.mode == .vulnerable ? hiResAtlas.teddyVulnerable[vulnFlash] : hiResAtlas.teddyWalk[eFrame]
                    sprite.texture = tex
                    sprite.size = HiResSpriteAtlas.size(for: tex, targetHeight: 44)
                } else {
                    tex = enemy.mode == .vulnerable ? classicAtlas.teddyVulnerable[vulnFlash] : classicAtlas.teddyWalk[eFrame]
                    sprite.texture = tex
                    sprite.size = CGSize(width: 32, height: 32)
                }
                sprite.xScale = (enemy.direction == .left) ? -1.0 : 1.0
            } else {
                sprite.xScale = 1.0
                let isVuln = (enemy.mode == .vulnerable)
                let frameIdx = isVuln ? vulnFlash : eFrame
                let tex: SKTexture
                switch enemy.direction {
                case .down:
                    tex = hiResMode
                        ? (isVuln ? hiResAtlas.tribesmanVulnDown[frameIdx] : hiResAtlas.tribesmanDown[frameIdx])
                        : (isVuln ? classicAtlas.tribesmanVulnDown[frameIdx] : classicAtlas.tribesmanDown[frameIdx])
                case .up:
                    tex = hiResMode
                        ? (isVuln ? hiResAtlas.tribesmanVulnUp[frameIdx] : hiResAtlas.tribesmanUp[frameIdx])
                        : (isVuln ? classicAtlas.tribesmanVulnUp[frameIdx] : classicAtlas.tribesmanUp[frameIdx])
                case .left:
                    tex = hiResMode
                        ? (isVuln ? hiResAtlas.tribesmanVulnLeft[frameIdx] : hiResAtlas.tribesmanLeft[frameIdx])
                        : (isVuln ? classicAtlas.tribesmanVulnLeft[frameIdx] : classicAtlas.tribesmanLeft[frameIdx])
                case .right:
                    tex = hiResMode
                        ? (isVuln ? hiResAtlas.tribesmanVulnRight[frameIdx] : hiResAtlas.tribesmanRight[frameIdx])
                        : (isVuln ? classicAtlas.tribesmanVulnRight[frameIdx] : classicAtlas.tribesmanRight[frameIdx])
                }
                sprite.texture = tex
                sprite.size = hiResMode ? HiResSpriteAtlas.size(for: tex, targetHeight: 54) : CGSize(width: 42, height: 42)
            }
        }

        // Floating popups
        popupLayer.removeAllChildren()
        for pop in boardEngine.popups {
            if hiResMode {
                let sh = SKLabelNode(fontNamed: "Menlo-Bold")
                sh.text = pop.text
                sh.fontSize = pop.isUrgent ? 22 : 17
                sh.fontColor = NSColor(white: 0, alpha: 0.72)
                sh.horizontalAlignmentMode = .center
                sh.position = CGPoint(x: pop.worldPos.x + 1.5, y: pop.worldPos.y + 18.5)
                popupLayer.addChild(sh)
            }
            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.text = pop.text
            lbl.fontSize = pop.isUrgent ? 22 : (hiResMode ? 17 : 16)
            lbl.fontColor = pop.isUrgent ? BBCPalette.yellow : BBCPalette.white
            lbl.horizontalAlignmentMode = .center
            lbl.position = CGPoint(x: pop.worldPos.x, y: pop.worldPos.y + 20)
            popupLayer.addChild(lbl)
        }
    }

    // MARK: - Bonus Stage (Amidakuji Ladder)

    private func renderBonusStage(_ bonus: BonusStageState) {
        bonusLayer.removeAllChildren()

        let title = SKLabelNode(fontNamed: "Menlo-Bold")
        title.text = "BONUS STAGE - CATCH THE BANANAS (1000 PTS)"
        title.fontSize = 22
        title.fontColor = BBCPalette.yellow
        title.position = CGPoint(x: 400, y: 552)
        bonusLayer.addChild(title)

        let laneX: (Double) -> CGFloat = { lane in
            120.0 + CGFloat(lane) * 140.0
        }
        let ladderY: (Double) -> CGFloat = { normY in
            490.0 - CGFloat(normY) * 420.0
        }

        // 5 vertical rails (warm bamboo poles in Hi-Res, red lines in BBC Classic)
        for lane in 0..<AmidakujiLadder.laneCount {
            let x = laneX(Double(lane))
            let linePath = CGMutablePath()
            linePath.move(to: CGPoint(x: x, y: ladderY(0)))
            linePath.addLine(to: CGPoint(x: x, y: ladderY(1)))
            if hiResMode {
                let outer = SKShapeNode(path: linePath)
                outer.strokeColor = NSColor(srgbRed: 0.34, green: 0.22, blue: 0.08, alpha: 0.95)
                outer.lineWidth = 10
                outer.lineCap = .round
                bonusLayer.addChild(outer)

                let mid = SKShapeNode(path: linePath)
                mid.strokeColor = NSColor(srgbRed: 0.72, green: 0.54, blue: 0.24, alpha: 1.0)
                mid.lineWidth = 6
                mid.lineCap = .round
                bonusLayer.addChild(mid)
            } else {
                let node = SKShapeNode(path: linePath)
                node.strokeColor = BBCPalette.red
                node.lineWidth = 5
                bonusLayer.addChild(node)
            }
        }

        // Horizontal rungs
        for rung in bonus.ladder.rungs {
            let y = ladderY(rung.y)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: laneX(Double(rung.leftLane)), y: y))
            p.addLine(to: CGPoint(x: laneX(Double(rung.leftLane + 1)), y: y))
            if hiResMode {
                let outer = SKShapeNode(path: p)
                outer.strokeColor = NSColor(srgbRed: 0.42, green: 0.26, blue: 0.10, alpha: 0.95)
                outer.lineWidth = 8.5
                outer.lineCap = .round
                bonusLayer.addChild(outer)

                let rope = SKShapeNode(path: p)
                rope.strokeColor = NSColor(srgbRed: 0.86, green: 0.68, blue: 0.36, alpha: 1.0)
                rope.lineWidth = 4.5
                rope.lineCap = .round
                bonusLayer.addChild(rope)
            } else {
                let node = SKShapeNode(path: p)
                node.strokeColor = BBCPalette.red
                node.lineWidth = 5
                bonusLayer.addChild(node)
            }
        }

        // Bananas + glowing golden pedestal ring in Hi-Res
        let bx = laneX(Double(bonus.ladder.bananaLane))
        if hiResMode {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 74, height: 22))
            ring.fillColor = NSColor(srgbRed: 1.0, green: 0.82, blue: 0.20, alpha: 0.20)
            ring.strokeColor = NSColor(srgbRed: 1.0, green: 0.88, blue: 0.34, alpha: 0.85)
            ring.lineWidth = 2.5
            ring.position = CGPoint(x: bx, y: 18)
            bonusLayer.addChild(ring)
        }
        let bananaTex = hiResMode ? hiResAtlas.bananas : classicAtlas.bananas
        let bananaNode = SKSpriteNode(texture: bananaTex)
        bananaNode.size = hiResMode ? HiResSpriteAtlas.size(for: bananaTex, targetHeight: 54) : CGSize(width: 40, height: 40)
        bananaNode.position = CGPoint(x: bx, y: hiResMode ? 42 : 36)
        bonusLayer.addChild(bananaNode)

        // Monkey + golden trail
        let bonusFrame = Int(blinkClock * 8) % 2
        let monkeyNode = SKSpriteNode()
        monkeyNode.zPosition = 5
        var chosenTex = hiResMode ? hiResAtlas.monkeyFront[bonusFrame] : classicAtlas.monkeyFront[bonusFrame]

        switch bonus.phase {
        case .pacing:
            chosenTex = bonus.paceDirection >= 0
                ? (hiResMode ? hiResAtlas.monkeyRight[bonusFrame] : classicAtlas.monkeyRight[bonusFrame])
                : (hiResMode ? hiResAtlas.monkeyLeft[bonusFrame] : classicAtlas.monkeyLeft[bonusFrame])
            monkeyNode.position = CGPoint(x: laneX(bonus.paceLane), y: ladderY(0) + 24)
            let prompt = SKLabelNode(fontNamed: "Menlo-Bold")
            prompt.text = "PRESS SPACE OR RETURN TO DROP"
            prompt.fontSize = 18
            prompt.fontColor = (Int(blinkClock * 3) % 2 == 0) ? BBCPalette.cyan : BBCPalette.white
            prompt.position = CGPoint(x: 400, y: -12)
            bonusLayer.addChild(prompt)

        case .dropping(let progress, let waypoints, _):
            let (cur, trail) = BonusStageState.samplePath(waypoints: waypoints, progress: progress)
            drawTrail(trail, laneX: laneX, ladderY: ladderY)
            if trail.count >= 2 {
                let prev = trail[trail.count - 2]
                let dl = cur.lane - prev.lane
                if abs(dl) > 0.001 {
                    chosenTex = dl > 0
                        ? (hiResMode ? hiResAtlas.monkeyRight[bonusFrame] : classicAtlas.monkeyRight[bonusFrame])
                        : (hiResMode ? hiResAtlas.monkeyLeft[bonusFrame] : classicAtlas.monkeyLeft[bonusFrame])
                } else {
                    chosenTex = hiResMode ? hiResAtlas.monkeyClimb[bonusFrame] : classicAtlas.monkeyClimb[bonusFrame]
                }
            } else {
                chosenTex = hiResMode ? hiResAtlas.monkeyClimb[bonusFrame] : classicAtlas.monkeyClimb[bonusFrame]
            }
            monkeyNode.position = CGPoint(x: laneX(cur.lane), y: ladderY(cur.y))

        case .result(let won, _, let waypoints, _):
            drawTrail(waypoints, laneX: laneX, ladderY: ladderY)
            let last = waypoints.last ?? LadderPoint(lane: 0, y: 1)
            chosenTex = hiResMode
                ? hiResAtlas.monkeyFront[Int(blinkClock * 4) % 2]
                : classicAtlas.monkeyFront[Int(blinkClock * 4) % 2]
            monkeyNode.position = CGPoint(x: laneX(last.lane), y: ladderY(last.y))

            let banner = SKLabelNode(fontNamed: "Menlo-Bold")
            banner.text = won ? "1000 BONUS POINTS!" : "MISSED THE BANANAS!"
            banner.fontSize = 26
            banner.fontColor = won ? BBCPalette.green : BBCPalette.red
            banner.position = CGPoint(x: 400, y: -14)
            bonusLayer.addChild(banner)
        }

        monkeyNode.texture = chosenTex
        monkeyNode.size = hiResMode ? HiResSpriteAtlas.size(for: chosenTex, targetHeight: 50) : CGSize(width: 36, height: 36)
        bonusLayer.addChild(monkeyNode)
    }

    private func drawTrail(_ trail: [LadderPoint], laneX: (Double) -> CGFloat, ladderY: (Double) -> CGFloat) {
        guard trail.count >= 2 else { return }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: laneX(trail[0].lane), y: ladderY(trail[0].y)))
        for pt in trail.dropFirst() {
            path.addLine(to: CGPoint(x: laneX(pt.lane), y: ladderY(pt.y)))
        }
        if hiResMode {
            let glow = SKShapeNode(path: path)
            glow.strokeColor = NSColor(srgbRed: 1.0, green: 0.78, blue: 0.14, alpha: 0.35)
            glow.lineWidth = 14
            glow.lineCap = .round
            glow.lineJoin = .round
            glow.zPosition = 2.8
            bonusLayer.addChild(glow)
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = BBCPalette.yellow
        node.lineWidth = 6
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = 3
        bonusLayer.addChild(node)
    }

    // MARK: - Title, Intro, Info Pages & Overlays

    private func addPageBackdrop() {
        pageLayer.removeAllChildren()
        if !hiResMode {
            let bg = SKShapeNode(rect: CGRect(x: 0, y: 64, width: 1024, height: 704))
            bg.fillColor = BBCPalette.black
            bg.strokeColor = .clear
            bg.zPosition = 0
            pageLayer.addChild(bg)
        }
    }

    /// Moves the demo game behind the title page: the monkey wanders, and it starts again when it is caught.
    private func stepTitleGame(dt: Double) {
        titleTurn -= dt
        if titleTurn <= 0 {
            titleTurn = 0.7
            titleDirection = [Direction.left, .right, .up, .down].randomElement()
        }
        titleEngine.step(dt: dt, input: PlayerInput(heldDirection: titleDirection))
        _ = titleEngine.drainEvents()
        if case .playing = titleEngine.screen { return }
        titleEngine.prepareSnapshotStage(stageKind: .stage1Monkey)
    }

    /// What the title page last showed: its lettering is only drawn again when something on it changes.
    private var titleShown = ""

    private func renderTitlePage() {
        let title = hiResMode ? hiResTitleNode : bbcTitleNode
        let look = "\(hiResMode) \(Int(blinkClock * 2) % 2) " + engine.highScoreStore.entries.prefix(3).map { "\($0.initials) \($0.score)" }.joined()
        if look == titleShown, title.parent === pageLayer { return }
        titleShown = look
        pageLayer.removeAllChildren()
        var page = PageDrawer(node: pageLayer)
        if hiResMode {
            page.bbcRect(x: 0, y: 64, w: 1024, h: 704, color: BBCRGBA(0, 0, 0, TitleBackdrop.fade))
        }
        pageLayer.addChild(title)

        let panel = TitlePanel.Style.standard(bbc: !hiResMode)
        let label = hiResMode ? NSColor(srgbRed: 0.44, green: 0.92, blue: 1.0, alpha: 1.0) : BBCPalette.cyan
        let yellow = hiResMode ? NSColor(srgbRed: 1.0, green: 0.86, blue: 0.30, alpha: 1.0) : BBCPalette.yellow
        func text(_ s: String, x: CGFloat = 512, y: CGFloat, size: CGFloat, color: NSColor, align: SKLabelHorizontalAlignmentMode = .center, backed: Bool = true) {
            let l = SKLabelNode(fontNamed: "Menlo-Bold")
            l.text = s
            l.fontSize = size
            l.fontColor = color
            l.horizontalAlignmentMode = align
            l.position = CGPoint(x: x, y: y)
            l.zPosition = 2
            if backed { TitlePanel.line(into: &page, cx: Float(x), y: Float(y), width: Float(l.frame.width), size: Float(size), style: panel) }
            pageLayer.addChild(l)
        }

        text("PAINT THE GRID.  DODGE THE TRIBESMEN.", y: 530, size: 17, color: label)
        let bright = Int(blinkClock * 2) % 2 == 0
        text("PRESS SPACE OR F1 TO PLAY", y: 317, size: 22, color: bright ? yellow : yellow.blended(withFraction: 0.45, of: .black) ?? yellow)

        let top = engine.highScoreStore.entries.prefix(3), first: CGFloat = 240
        if !top.isEmpty {
            TitlePanel.rows(into: &page, cx: 512, first: Float(first), last: Float(first) - Float(top.count - 1) * 25, width: 340, style: panel)
        }
        for (i, entry) in top.enumerated() {
            let y = first - CGFloat(i) * 25
            text("\(i + 1).", x: 366, y: y, size: 18, color: label, align: .left, backed: false)
            text("\(entry.initials)", x: 406, y: y, size: 18, color: BBCPalette.white, align: .left, backed: false)
            text("\(entry.score)", x: 658, y: y, size: 18, color: BBCPalette.white, align: .right, backed: false)
        }
        text("F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 RULES", y: 130, size: 13, color: BBCPalette.white)
    }

    private func renderInfoPage(_ page: InfoPage) {
        addPageBackdrop()

        if hiResMode {
            let panel = SKShapeNode(rectOf: CGSize(width: 820, height: 590), cornerRadius: 16)
            panel.fillColor = NSColor(srgbRed: 0.04, green: 0.07, blue: 0.13, alpha: 0.88)
            panel.strokeColor = NSColor(srgbRed: 0.36, green: 0.78, blue: 0.92, alpha: 0.65)
            panel.lineWidth = 2.5
            panel.position = CGPoint(x: 512, y: 416)
            panel.zPosition = 1
            pageLayer.addChild(panel)
        }

        let titleText: String
        var lines: [(String, NSColor)] = []

        switch page {
        case .highScores:
            titleText = "HALL OF FAME (TOP 8)"
            for (i, e) in engine.highScoreStore.entries.enumerated() {
                let txt = String(format: " %d.   %@     %06d     LOOP %d  STG %d", i + 1, e.initials, e.score, e.loop, e.stage)
                lines.append((txt, i == 0 ? BBCPalette.yellow : (i < 3 ? BBCPalette.cyan : BBCPalette.white)))
            }
            lines.append(("", BBCPalette.white))
            lines.append(("PRESS F5 OR ESC TO CLOSE", BBCPalette.green))

        case .controls:
            titleText = "CONTROLS REFERENCE"
            lines = [
                ("BBC MICRO DEFAULTS:", BBCPalette.yellow),
                ("  Z / X        MOVE LEFT / RIGHT", BBCPalette.white),
                ("  * / ?        MOVE UP / DOWN  (OR ' AND /)", BBCPalette.white),
                ("  SHIFT / RET  JUMP (3 CHARGES PER LIFE)", BBCPalette.white),
                ("", BBCPalette.white),
                ("MODERN KEYBOARD & GAMEPAD:", BBCPalette.yellow),
                ("  ARROWS / WASD   MOVE ALONG RAILS", BBCPalette.white),
                ("  SPACE           JUMP / DROP IN BONUS", BBCPalette.white),
                ("  GAMEPAD         D-PAD / STICK + A/B/X/Y", BBCPalette.white),
                ("  F12             SWITCH HI-RES / BBC MODE", BBCPalette.white),
                ("", BBCPalette.white),
                ("F8 CONTROL NOW: \(inputManager.controllerSession.statusText(showNoController: true))", BBCPalette.cyan),
                ("(F6/ESC TO CLOSE)", BBCPalette.white)
            ]

        case .rules:
            titleText = "GAMEPLAY & SCORING RULES"
            lines = [
                ("STAGE 1 - MONKEY VS TRIBESMEN:", BBCPalette.green),
                ("  COLLECT EVERY BEAD ON THE RAILS TO FILL SQUARES BLUE.", BBCPalette.white),
                ("", BBCPalette.white),
                ("STAGE 2 - PAINT ROLLER VS TEDDY BEARS:", BBCPalette.yellow),
                ("  FINISH YOUR STARTED YELLOW RECTANGLE TO FILL IT RED", BBCPalette.white),
                ("  AND SCORE THE PRINTED 100 - 700 POINT BONUS.", BBCPalette.white),
                ("", BBCPalette.white),
                ("POWER MODE & BONUS:", BBCPalette.magenta),
                ("  FILL ALL 4 CORNER SQUARES TO CHASE THE ENEMIES!", BBCPalette.white),
                ("  DROP DOWN THE BONUS LADDER FOR 1,000 POINTS.", BBCPalette.white),
                ("  EXTRA LIFE AT 10,000 POINTS.  (F7/ESC TO CLOSE)", BBCPalette.cyan)
            ]
        }

        let header = SKLabelNode(fontNamed: "Menlo-Bold")
        header.text = titleText
        header.fontSize = 30
        header.fontColor = hiResMode ? NSColor(srgbRed: 1.0, green: 0.86, blue: 0.30, alpha: 1.0) : BBCPalette.yellow
        header.position = CGPoint(x: 512, y: 650)
        header.zPosition = 2
        pageLayer.addChild(header)

        for (idx, (line, col)) in lines.enumerated() {
            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.text = line
            lbl.fontSize = 18
            lbl.fontColor = col
            lbl.position = CGPoint(x: 512, y: 582 - CGFloat(idx) * 34)
            lbl.zPosition = 2
            pageLayer.addChild(lbl)
        }
        if page == .rules { addCast() }
    }

    /// Everyone in the game, along the foot of the rules page.
    private func addCast() {
        let frame = Int(blinkClock * 4) % 2
        let cast: [(String, SKTexture, NSColor)] = [
            ("MONKEY", hiResMode ? hiResAtlas.monkeyFront[frame] : classicAtlas.monkeyFront[frame], BBCPalette.green),
            ("TRIBESMAN", hiResMode ? hiResAtlas.tribesmanDown[frame] : classicAtlas.tribesmanDown[frame], BBCPalette.red),
            ("ROLLER", hiResMode ? hiResAtlas.rollerWalk[frame] : classicAtlas.rollerWalk[frame], BBCPalette.yellow),
            ("TEDDY", hiResMode ? hiResAtlas.teddyWalk[frame] : classicAtlas.teddyWalk[frame], BBCPalette.cyan),
        ]
        for (i, (name, texture, color)) in cast.enumerated() {
            let x = 236 + CGFloat(i) * 184
            let sprite = SKSpriteNode(texture: texture)
            sprite.size = hiResMode ? HiResSpriteAtlas.size(for: texture, targetHeight: 48) : CGSize(width: 40, height: 40)
            sprite.position = CGPoint(x: x, y: 188)
            sprite.zPosition = 2
            pageLayer.addChild(sprite)
            let label = SKLabelNode(fontNamed: "Menlo-Bold")
            label.text = name
            label.fontSize = 14
            label.fontColor = color
            label.position = CGPoint(x: x, y: 142)
            label.zPosition = 2
            pageLayer.addChild(label)
        }
    }

    private func renderStageIntroOverlay(stageKind: StageKind, loop: Int) {
        pageLayer.removeAllChildren()
        let box = SKShapeNode(rectOf: CGSize(width: 480, height: 140), cornerRadius: hiResMode ? 14 : 6)
        box.fillColor = hiResMode ? NSColor(srgbRed: 0.04, green: 0.07, blue: 0.14, alpha: 0.92) : BBCPalette.black
        box.strokeColor = BBCPalette.yellow
        box.lineWidth = 3
        box.position = CGPoint(x: 512, y: 408)
        box.zPosition = 2
        pageLayer.addChild(box)

        let title = SKLabelNode(fontNamed: "Menlo-Bold")
        title.text = "LOOP \(loop)  -  STAGE \(stageKind.displayNumber)"
        title.fontSize = 28
        title.fontColor = BBCPalette.yellow
        title.position = CGPoint(x: 512, y: 422)
        title.zPosition = 3
        pageLayer.addChild(title)

        let sub = SKLabelNode(fontNamed: "Menlo-Bold")
        sub.text = stageKind == .stage1Monkey ? "MONKEY VS TRIBESMEN" : "PAINT ROLLER VS TEDDY BEARS"
        sub.fontSize = 18
        sub.fontColor = BBCPalette.cyan
        sub.position = CGPoint(x: 512, y: 382)
        sub.zPosition = 3
        pageLayer.addChild(sub)
    }

    private func renderPausedOverlay() {
        pageLayer.removeAllChildren()
        let cs = inputManager.controllerSession
        let box = SKShapeNode(rectOf: CGSize(width: 520, height: 196), cornerRadius: hiResMode ? 14 : 6)
        box.fillColor = hiResMode ? NSColor(srgbRed: 0.04, green: 0.07, blue: 0.14, alpha: 0.94) : BBCPalette.black
        box.strokeColor = BBCPalette.cyan
        box.lineWidth = 3
        box.position = CGPoint(x: 512, y: 408)
        box.zPosition = 2
        pageLayer.addChild(box)

        let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
        lbl.text = "PAUSED"
        lbl.fontSize = 34
        lbl.fontColor = BBCPalette.yellow
        lbl.position = CGPoint(x: 512, y: 454)
        lbl.zPosition = 3
        pageLayer.addChild(lbl)

        let sub = SKLabelNode(fontNamed: "Menlo-Bold")
        switch cs.pauseBanner {
        case .disconnected:
            sub.text = "CONTROLLER DISCONNECTED - RECONNECT OR PRESS F1"
            sub.fontColor = BBCPalette.red
        case .reconnected:
            sub.text = "CONTROLLER RECONNECTED - PRESS F1 OR F2"
            sub.fontColor = BBCPalette.green
        case .none:
            sub.text = "PRESS F1 OR F2 TO RESUME"
            sub.fontColor = BBCPalette.white
        }
        sub.fontSize = 15
        sub.position = CGPoint(x: 512, y: 414)
        sub.zPosition = 3
        pageLayer.addChild(sub)

        let endLbl = SKLabelNode(fontNamed: "Menlo-Bold")
        endLbl.text = "F11 TO END GAME (RETURN TO TITLE)"
        endLbl.fontSize = 14
        endLbl.fontColor = BBCPalette.yellow
        endLbl.position = CGPoint(x: 512, y: 378)
        endLbl.zPosition = 3
        pageLayer.addChild(endLbl)

        let statusLbl = SKLabelNode(fontNamed: "Menlo-Bold")
        statusLbl.text = "F8: \(cs.statusText(showNoController: false))"
        statusLbl.fontSize = 14
        statusLbl.fontColor = BBCPalette.cyan
        statusLbl.position = CGPoint(x: 512, y: 344)
        statusLbl.zPosition = 3
        pageLayer.addChild(statusLbl)
    }

    private func renderCenterBanner(_ text: String, color: NSColor) {
        pageLayer.removeAllChildren()
        let box = SKShapeNode(rectOf: CGSize(width: 380, height: 96), cornerRadius: hiResMode ? 14 : 6)
        box.fillColor = hiResMode ? NSColor(srgbRed: 0.04, green: 0.07, blue: 0.14, alpha: 0.94) : BBCPalette.black
        box.strokeColor = color
        box.lineWidth = 3
        box.position = CGPoint(x: 512, y: 408)
        box.zPosition = 2
        pageLayer.addChild(box)

        let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
        lbl.text = text
        lbl.fontSize = 34
        lbl.fontColor = color
        lbl.verticalAlignmentMode = .center
        lbl.position = CGPoint(x: 512, y: 408)
        lbl.zPosition = 3
        pageLayer.addChild(lbl)
    }

    private func renderHighScoreEntry(initials: [Character], cursorIndex: Int, finalScore: Int) {
        addPageBackdrop()

        if hiResMode {
            let panel = SKShapeNode(rectOf: CGSize(width: 620, height: 420), cornerRadius: 16)
            panel.fillColor = NSColor(srgbRed: 0.04, green: 0.07, blue: 0.13, alpha: 0.88)
            panel.strokeColor = BBCPalette.yellow.withAlphaComponent(0.7)
            panel.lineWidth = 2.5
            panel.position = CGPoint(x: 512, y: 430)
            panel.zPosition = 1
            pageLayer.addChild(panel)
        }

        let h1 = SKLabelNode(fontNamed: "Menlo-Bold")
        h1.text = "NEW HIGH SCORE!"
        h1.fontSize = 36
        h1.fontColor = BBCPalette.yellow
        h1.position = CGPoint(x: 512, y: 560)
        h1.zPosition = 2
        pageLayer.addChild(h1)

        let sc = SKLabelNode(fontNamed: "Menlo-Bold")
        sc.text = String(format: "%06d POINTS", finalScore)
        sc.fontSize = 26
        sc.fontColor = BBCPalette.cyan
        sc.position = CGPoint(x: 512, y: 506)
        sc.zPosition = 2
        pageLayer.addChild(sc)

        for i in 0..<3 {
            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.text = String(initials[i])
            lbl.fontSize = 54
            lbl.fontColor = (i == cursorIndex) ? BBCPalette.green : BBCPalette.white
            lbl.position = CGPoint(x: 432 + CGFloat(i) * 80, y: 392)
            lbl.zPosition = 2
            pageLayer.addChild(lbl)

            if i == cursorIndex {
                let underline = SKShapeNode(rect: CGRect(x: 408 + CGFloat(i) * 80, y: 378, width: 48, height: 4))
                underline.fillColor = BBCPalette.yellow
                underline.strokeColor = .clear
                underline.zPosition = 2
                pageLayer.addChild(underline)
            }
        }

        let hint = SKLabelNode(fontNamed: "Menlo-Bold")
        hint.text = "TYPE INITIALS (OR ARROWS)  ·  RETURN TO SAVE"
        hint.fontSize = 16
        hint.fontColor = BBCPalette.white
        hint.position = CGPoint(x: 512, y: 292)
        hint.zPosition = 2
        pageLayer.addChild(hint)
    }

    // MARK: - Backdrop Texture Generator

    private static func makeBackdropTexture(
        top: (CGFloat, CGFloat, CGFloat),
        mid: (CGFloat, CGFloat, CGFloat),
        bottom: (CGFloat, CGFloat, CGFloat),
        glow: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> SKTexture {
        let w = 512
        let h = 352
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(srgbRed: top.0, green: top.1, blue: top.2, alpha: 1.0),
                CGColor(srgbRed: mid.0, green: mid.1, blue: mid.2, alpha: 1.0),
                CGColor(srgbRed: bottom.0, green: bottom.1, blue: bottom.2, alpha: 1.0)
            ] as CFArray,
            locations: [0.0, 0.55, 1.0]
        )!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 0), options: [])

        let rad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(srgbRed: glow.0, green: glow.1, blue: glow.2, alpha: glow.3),
                CGColor(srgbRed: glow.0, green: glow.1, blue: glow.2, alpha: 0.0)
            ] as CFArray,
            locations: [0.0, 1.0]
        )!
        ctx.drawRadialGradient(
            rad,
            startCenter: CGPoint(x: CGFloat(w) * 0.5, y: CGFloat(h) * 0.58),
            startRadius: 0,
            endCenter: CGPoint(x: CGFloat(w) * 0.5, y: CGFloat(h) * 0.58),
            endRadius: CGFloat(w) * 0.58,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )

        let tex = SKTexture(cgImage: ctx.makeImage()!)
        tex.filteringMode = .linear
        return tex
    }

    // MARK: - Function Strip Sync

    public func refreshFunctionStrip() {
        let isTitle: Bool
        if case .title = engine.screen { isTitle = true } else { isTitle = false }

        let keys: [StripKey] = [
            StripKey(
                label: "F1",
                title: isTitle ? "PLAY" : (engine.isPaused ? "RESUME" : "PLAYING"),
                state: isTitle ? .normal : (engine.isPaused ? .normal : .on)
            ),
            StripKey(
                label: "F2",
                title: "PAUSE",
                status: engine.isPaused ? "ON" : "",
                state: isTitle ? .dim : (engine.isPaused ? .on : .normal)
            ),
            StripKey(
                label: "F3",
                title: "SOUND",
                status: soundEngine.sfxEnabled ? "ON" : "OFF",
                state: soundEngine.sfxEnabled ? .on : .normal
            ),
            StripKey(
                label: "F4",
                title: "MUSIC",
                status: soundEngine.musicEnabled ? "ON" : "OFF",
                state: soundEngine.musicEnabled ? .on : .normal
            ),
            StripKey(
                label: "F5",
                title: "SCORES",
                state: activePage == .highScores ? .on : .normal
            ),
            StripKey(
                label: "F6",
                title: "CONTROLS",
                state: activePage == .controls ? .on : .normal
            ),
            StripKey(
                label: "F7",
                title: "RULES",
                state: activePage == .rules ? .on : .normal
            ),
            StripKey(
                label: "F8",
                title: "CONTROL",
                status: inputManager.controllerSession.mode.title,
                state: ((isTitle || engine.isPaused) && inputManager.controllerSession.canToggleF8)
                    ? (inputManager.controllerSession.f8IsHighlighted ? .on : .normal)
                    : .dim
            ),
            StripKey(
                label: "F9",
                title: "RESTART",
                state: isTitle ? .dim : .normal
            ),
            StripKey(
                label: "F10",
                title: "FULL SCR",
                state: .normal
            ),
            StripKey(
                label: "F11",
                title: isTitle ? "TITLE" : "END GAME",
                status: isTitle ? "" : "TITLE",
                state: isTitle ? .dim : .normal
            ),
            StripKey(
                label: "F12",
                title: "HI-RES",
                status: hiResMode ? "ON" : "BBC",
                state: hiResMode ? .on : .normal
            )
        ]

        stripNode.update(keys: keys)
    }
}
