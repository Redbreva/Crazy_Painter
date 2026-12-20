import AppKit
import BBCController
import CrazyPainterCore
import SpriteKit

public enum InfoPage: Equatable {
    case highScores
    case controls
    case rules
}

/// SpriteKit scene implementing the 1024x832 BBC Frame (1024x768 game picture + 64pt function-key strip).
public final class CrazyPainterScene: SKScene {
    public static let sceneWidth: CGFloat = 1024
    public static let sceneHeight: CGFloat = 832
    public static let playfieldOrigin = CGPoint(x: 112, y: 144) // Centers 800x576 between bottom HUD (64...114) and top HUD (768...832)

    public let engine: GameEngine
    public let soundEngine: SoundEngine
    public let inputManager: InputManager
    public var onToggleFullScreen: (() -> Void)?

    private let atlas = ClassicSpriteAtlas()
    private let stripNode = BBCFunctionStripNode()

    private let topHudNode = SKNode()
    private let bottomHudNode = SKNode()
    private let playfieldNode = SKNode()
    private let pageLayer = SKNode()
    private let lowBatteryBannerNode = SKNode()
    private let lowBatteryLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private var activePage: InfoPage?
    private var lastUpdateTime: TimeInterval?
    private var accumulator: Double = 0
    private var blinkClock: Double = 0

    // Top HUD labels
    private let scoreLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let highLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let stageLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let escalationLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let powerBarBg = SKShapeNode(rectOf: CGSize(width: 140, height: 10))
    private let powerBarFill = SKShapeNode(rectOf: CGSize(width: 136, height: 6))

    // Bottom HUD elements
    private var lifeIcons: [SKSpriteNode] = []
    private let jumpChargesLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let hintStatusLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    // Playfield cached layers
    private var cellNodes: [SKShapeNode] = []
    private var cellValueLabels: [SKLabelNode] = []
    private var railEdgeNodes: [SKShapeNode] = []
    private var edgeDotNodes: [[SKShapeNode]] = []
    private var nodeDotNodes: [SKShapeNode] = []
    private var commitmentHighlightNode = SKNode()
    private var builtBoardEdgeCount: Int = -1
    private var builtBoardCellCount: Int = -1

    private let playerSprite = SKSpriteNode()
    private var enemySprites: [SKSpriteNode] = []
    private let popupLayer = SKNode()
    private let bonusLayer = SKNode()

    public init(engine: GameEngine, soundEngine: SoundEngine, inputManager: InputManager) {
        self.engine = engine
        self.soundEngine = soundEngine
        self.inputManager = inputManager
        super.init(size: CGSize(width: Self.sceneWidth, height: Self.sceneHeight))
        self.scaleMode = .aspectFit
        self.backgroundColor = BBCPalette.black
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func didMove(to view: SKView) {
        removeAllChildren()
        setupStaticHUD()
        playfieldNode.position = Self.playfieldOrigin
        playfieldNode.zPosition = 5
        addChild(playfieldNode)

        bonusLayer.position = Self.playfieldOrigin
        bonusLayer.zPosition = 12
        addChild(bonusLayer)

        pageLayer.zPosition = 30
        addChild(pageLayer)

        stripNode.zPosition = 50
        addChild(stripNode)

        setupLowBatteryBanner()

        rebuildBoardGeometryIfNeeded(force: true)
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
        // Top black HUD band (y: 768...832)
        let topBand = SKShapeNode(rect: CGRect(x: 0, y: 768, width: 1024, height: 64))
        topBand.fillColor = BBCPalette.black
        topBand.strokeColor = .clear
        topBand.zPosition = 20
        topHudNode.addChild(topBand)

        scoreLabel.fontSize = 22
        scoreLabel.fontColor = BBCPalette.white
        scoreLabel.horizontalAlignmentMode = .left
        scoreLabel.position = CGPoint(x: 28, y: 794)
        scoreLabel.zPosition = 21
        topHudNode.addChild(scoreLabel)

        highLabel.fontSize = 22
        highLabel.fontColor = BBCPalette.yellow
        highLabel.horizontalAlignmentMode = .center
        highLabel.position = CGPoint(x: 512, y: 794)
        highLabel.zPosition = 21
        topHudNode.addChild(highLabel)

        escalationLabel.fontSize = 22
        escalationLabel.fontColor = BBCPalette.red
        escalationLabel.horizontalAlignmentMode = .right
        escalationLabel.position = CGPoint(x: 996, y: 794)
        escalationLabel.zPosition = 21
        topHudNode.addChild(escalationLabel)

        stageLabel.fontSize = 15
        stageLabel.fontColor = BBCPalette.cyan
        stageLabel.horizontalAlignmentMode = .right
        stageLabel.position = CGPoint(x: 996, y: 772)
        stageLabel.zPosition = 21
        topHudNode.addChild(stageLabel)

        powerBarBg.position = CGPoint(x: 512, y: 778)
        powerBarBg.fillColor = BBCPalette.black
        powerBarBg.strokeColor = BBCPalette.white
        powerBarBg.lineWidth = 1.5
        powerBarBg.zPosition = 21
        topHudNode.addChild(powerBarBg)

        powerBarFill.position = CGPoint(x: 512, y: 778)
        powerBarFill.fillColor = BBCPalette.red
        powerBarFill.strokeColor = .clear
        powerBarFill.zPosition = 22
        topHudNode.addChild(powerBarFill)

        topHudNode.zPosition = 20
        addChild(topHudNode)

        // Bottom HUD band inside picture (y: 64...116)
        let bottomBand = SKShapeNode(rect: CGRect(x: 0, y: 64, width: 1024, height: 50))
        bottomBand.fillColor = BBCPalette.black
        bottomBand.strokeColor = .clear
        bottomBand.zPosition = 20
        bottomHudNode.addChild(bottomBand)

        for i in 0..<6 {
            let icon = SKSpriteNode(texture: atlas.lifeMonkey)
            icon.size = CGSize(width: 24, height: 24)
            icon.position = CGPoint(x: 42 + CGFloat(i) * 30, y: 88)
            icon.zPosition = 21
            bottomHudNode.addChild(icon)
            lifeIcons.append(icon)
        }

        hintStatusLabel.fontSize = 15
        hintStatusLabel.fontColor = BBCPalette.yellow
        hintStatusLabel.horizontalAlignmentMode = .center
        hintStatusLabel.position = CGPoint(x: 512, y: 82)
        hintStatusLabel.zPosition = 21
        bottomHudNode.addChild(hintStatusLabel)

        jumpChargesLabel.fontSize = 24
        jumpChargesLabel.fontColor = BBCPalette.cyan
        jumpChargesLabel.horizontalAlignmentMode = .right
        jumpChargesLabel.position = CGPoint(x: 992, y: 80)
        jumpChargesLabel.zPosition = 21
        bottomHudNode.addChild(jumpChargesLabel)

        bottomHudNode.zPosition = 20
        addChild(bottomHudNode)
    }

    // MARK: - Input & Function Key Handling

    public func handleKeyDown(_ event: NSEvent) {
        // Check F1-F12 first
        if let fKey = BBCFunctionStripNode.fKeyCodes[event.keyCode] {
            if !event.isARepeat {
                pressFunctionKey(fKey)
            }
            return
        }

        // High Score Initials Entry consumes keys directly
        if case .highScoreEntry = engine.screen {
            handleHighScoreKeyDown(event)
            return
        }

        // Escape returns from info pages or toggles pause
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

        // On Title or info page, Space / Return starts play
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
        case 126: // Up Arrow
            engine.moveHighScoreLetter(delta: 1)
        case 125: // Down Arrow
            engine.moveHighScoreLetter(delta: -1)
        case 123: // Left Arrow
            engine.moveHighScoreCursor(delta: -1)
        case 124: // Right Arrow
            engine.moveHighScoreCursor(delta: 1)
        case 36, 76: // Return / Enter
            engine.submitHighScore()
        case 51: // Backspace
            engine.moveHighScoreCursor(delta: -1)
        default:
            if let chars = event.charactersIgnoringModifiers, let first = chars.first {
                engine.typeHighScoreCharacter(first)
            }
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
            inputManager.controllerSession.clearPauseBanner()
            engine.restartGame()
        case 10: // FULL SCREEN
            onToggleFullScreen?()
        case 11: // END GAME / TITLE
            activePage = nil
            inputManager.controllerSession.clearPauseBanner()
            engine.returnToTitle()
        case 12: // DISPLAY MODE (locked to BBC Micro Classic in v0.5)
            break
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
                accumulator -= GameConfig.fixedDeltaTime
            }
        } else {
            // Drain gamepad pause button if needed
            _ = inputManager.pollInput {}
        }

        let events = engine.drainEvents()
        soundEngine.handleEvents(events)
        updateMusicMood()

        renderState()
        refreshFunctionStrip()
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
        // Update Top & Bottom HUD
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
            powerBarFill.fillColor = (Int(blinkClock * 10) % 2 == 0) ? BBCPalette.white : BBCPalette.red
        } else {
            powerBarBg.isHidden = true
            powerBarFill.isHidden = true
        }

        let iconTex = engine.currentStageKind == .stage1Monkey ? atlas.lifeMonkey : atlas.lifeRoller
        let reserveLives = max(0, engine.lives - 1)
        for (i, icon) in lifeIcons.enumerated() {
            icon.texture = iconTex
            icon.isHidden = i >= reserveLives
        }

        let stars = String(repeating: "*", count: max(0, engine.player.jumpCharges))
        jumpChargesLabel.text = stars.isEmpty ? "JUMP: ---" : "JUMP: \(stars)"
        jumpChargesLabel.fontColor = engine.player.jumpCharges > 0 ? BBCPalette.cyan : BBCPalette.red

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

        // Handle active page or screen
        if let page = activePage {
            playfieldNode.isHidden = true
            bonusLayer.isHidden = true
            renderInfoPage(page)
            return
        }

        switch engine.screen {
        case .title:
            playfieldNode.isHidden = true
            bonusLayer.isHidden = true
            renderTitlePage()

        case .stageIntro(let stageKind, let loop, _):
            playfieldNode.isHidden = false
            bonusLayer.isHidden = true
            renderBoardPlayfield()
            renderStageIntroOverlay(stageKind: stageKind, loop: loop)

        case .playing, .lifeLost, .stageClear:
            playfieldNode.isHidden = false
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
            bonusLayer.isHidden = false
            pageLayer.removeAllChildren()
            renderBonusStage(bonus)
            if engine.isPaused {
                renderPausedOverlay()
            }

        case .gameOver:
            playfieldNode.isHidden = false
            bonusLayer.isHidden = true
            renderBoardPlayfield()
            renderCenterBanner("GAME OVER", color: BBCPalette.red)

        case .highScoreEntry(let initials, let cursorIndex, let finalScore):
            playfieldNode.isHidden = true
            bonusLayer.isHidden = true
            renderHighScoreEntry(initials: initials, cursorIndex: cursorIndex, finalScore: finalScore)
        }
    }

    // MARK: - Board Playfield Rendering

    private func rebuildBoardGeometryIfNeeded(force: Bool = false) {
        let board = engine.board
        if !force && builtBoardEdgeCount == board.edges.count && builtBoardCellCount == board.cells.count {
            return
        }
        builtBoardEdgeCount = board.edges.count
        builtBoardCellCount = board.cells.count

        playfieldNode.removeAllChildren()
        cellNodes.removeAll()
        cellValueLabels.removeAll()
        railEdgeNodes.removeAll()
        edgeDotNodes.removeAll()
        nodeDotNodes.removeAll()
        enemySprites.removeAll()
        commitmentHighlightNode.removeAllChildren()
        popupLayer.removeAllChildren()

        // 1. Cells
        for cell in board.cells {
            let rect = CGRect(x: cell.bounds.x, y: cell.bounds.y, width: cell.bounds.width, height: cell.bounds.height)
            let node = SKShapeNode(rect: rect)
            node.strokeColor = .clear
            node.fillColor = .clear
            node.zPosition = 1
            playfieldNode.addChild(node)
            cellNodes.append(node)

            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.fontSize = 20
            lbl.horizontalAlignmentMode = .center
            lbl.verticalAlignmentMode = .center
            lbl.position = CGPoint(x: cell.bounds.center.x, y: cell.bounds.center.y)
            lbl.zPosition = 2
            playfieldNode.addChild(lbl)
            cellValueLabels.append(lbl)
        }

        commitmentHighlightNode.zPosition = 2.5
        playfieldNode.addChild(commitmentHighlightNode)

        // 2. Permanent solid magenta rails + collectible cyan beads along edges and nodes
        for edge in board.edges {
            let pA = board.node(edge.nodeA).position
            let pB = board.node(edge.nodeB).position
            let dx = pB.x - pA.x
            let dy = pB.y - pA.y

            let path = CGMutablePath()
            path.move(to: CGPoint(x: pA.x, y: pA.y))
            path.addLine(to: CGPoint(x: pB.x, y: pB.y))
            let railLine = SKShapeNode(path: path)
            railLine.strokeColor = BBCPalette.magenta
            railLine.lineWidth = 5.0
            railLine.lineCap = .square
            railLine.zPosition = 3
            playfieldNode.addChild(railLine)
            railEdgeNodes.append(railLine)

            var dotsForEdge: [SKShapeNode] = []
            for dot in edge.dots {
                let bead = SKShapeNode(rectOf: CGSize(width: 9, height: 9), cornerRadius: 2)
                bead.fillColor = BBCPalette.cyan
                bead.strokeColor = .clear
                bead.position = CGPoint(x: pA.x + dx * dot.t, y: pA.y + dy * dot.t)
                bead.zPosition = 4.5
                playfieldNode.addChild(bead)
                dotsForEdge.append(bead)
            }
            edgeDotNodes.append(dotsForEdge)
        }

        for node in board.nodes {
            let bead = SKShapeNode(rectOf: CGSize(width: 9, height: 9), cornerRadius: 2)
            bead.fillColor = BBCPalette.cyan
            bead.strokeColor = .clear
            bead.position = CGPoint(x: node.position.x, y: node.position.y)
            bead.zPosition = 4.5
            playfieldNode.addChild(bead)
            nodeDotNodes.append(bead)
        }

        // 3. Player & Enemies
        playerSprite.size = CGSize(width: 36, height: 36)
        playerSprite.zPosition = 8
        playfieldNode.addChild(playerSprite)

        popupLayer.zPosition = 12
        playfieldNode.addChild(popupLayer)
    }

    private func renderBoardPlayfield() {
        rebuildBoardGeometryIfNeeded()
        let board = engine.board
        let isStage2 = (engine.currentStageKind == .stage2Roller)

        // Update cells
        for (i, cell) in board.cells.enumerated() {
            let node = cellNodes[i]
            let lbl = cellValueLabels[i]
            if cell.isFilled {
                node.fillColor = isStage2 ? BBCPalette.red : BBCPalette.blue
                lbl.isHidden = true
            } else {
                node.fillColor = .clear
                if isStage2 {
                    lbl.isHidden = false
                    lbl.text = "\(cell.stage2Points)"
                    lbl.fontColor = engine.stageRules.committedCandidates.contains(cell.id)
                        ? BBCPalette.yellow
                        : BBCPalette.white
                } else {
                    lbl.isHidden = true
                }
            }
        }

        // Highlight Stage 2 committed candidates
        commitmentHighlightNode.removeAllChildren()
        if isStage2 && !engine.stageRules.committedCandidates.isEmpty {
            for cid in engine.stageRules.committedCandidates {
                let cell = board.cell(cid)
                let box = SKShapeNode(rect: CGRect(
                    x: cell.bounds.x + 5,
                    y: cell.bounds.y + 5,
                    width: cell.bounds.width - 10,
                    height: cell.bounds.height - 10
                ))
                box.fillColor = .clear
                box.strokeColor = BBCPalette.yellow
                box.lineWidth = 2.5
                commitmentHighlightNode.addChild(box)
            }
        }

        // Update rails & collectible beads
        let committed = engine.stageRules.committedCandidates
        for (i, edge) in board.edges.enumerated() {
            let isCommittedEdge = isStage2 && !committed.isEmpty && !committed.isDisjoint(with: Set(edge.adjacentCells))
            railEdgeNodes[i].strokeColor = isCommittedEdge ? BBCPalette.yellow : BBCPalette.magenta
            for (j, dot) in edge.dots.enumerated() {
                let bead = edgeDotNodes[i][j]
                bead.isHidden = dot.isCollected
                if !dot.isCollected {
                    bead.fillColor = isCommittedEdge ? BBCPalette.yellow : BBCPalette.cyan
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
                bead.fillColor = touchesCommitted ? BBCPalette.yellow : BBCPalette.cyan
            }
        }

        // Player sprite
        let pPos = board.worldPosition(of: engine.player.rail)
        playerSprite.position = CGPoint(x: pPos.x, y: pPos.y)
        let pFrame = Int(engine.player.animPhase) % 2
        if isStage2 {
            playerSprite.size = CGSize(width: 32, height: 32)
            playerSprite.texture = engine.player.isJumping ? atlas.rollerJump[pFrame] : atlas.rollerWalk[pFrame]
            playerSprite.xScale = (engine.player.direction == .left) ? -1.0 : 1.0
        } else {
            playerSprite.size = CGSize(width: 36, height: 36)
            playerSprite.xScale = 1.0
            let isPlayingActive: Bool
            if case .playing = engine.screen { isPlayingActive = true } else { isPlayingActive = false }

            if !isPlayingActive || !engine.player.isMoving {
                let idleFrame = Int(blinkClock * 3) % 2
                playerSprite.texture = engine.player.isJumping
                    ? atlas.monkeyJumpFront[idleFrame]
                    : atlas.monkeyFront[idleFrame]
            } else {
                switch engine.player.direction {
                case .left:
                    playerSprite.texture = engine.player.isJumping ? atlas.monkeyJumpLeft[pFrame] : atlas.monkeyLeft[pFrame]
                case .right:
                    playerSprite.texture = engine.player.isJumping ? atlas.monkeyJumpRight[pFrame] : atlas.monkeyRight[pFrame]
                case .up, .down:
                    playerSprite.texture = engine.player.isJumping ? atlas.monkeyJumpClimb[pFrame] : atlas.monkeyClimb[pFrame]
                }
            }
        }
        if engine.player.spawnInvulnTimer > 0 && !engine.player.isJumping {
            playerSprite.alpha = (Int(blinkClock * 14) % 2 == 0) ? 0.35 : 1.0
        } else {
            playerSprite.alpha = 1.0
        }

        // Enemy sprites
        while enemySprites.count < engine.enemies.count {
            let s = SKSpriteNode()
            s.size = CGSize(width: 32, height: 32)
            s.zPosition = 7
            playfieldNode.addChild(s)
            enemySprites.append(s)
        }
        for (i, sprite) in enemySprites.enumerated() {
            if i >= engine.enemies.count {
                sprite.isHidden = true
                continue
            }
            let enemy = engine.enemies[i]
            if case .respawning = enemy.mode {
                sprite.isHidden = true
                continue
            }
            sprite.isHidden = false
            let ePos = board.worldPosition(of: enemy.rail)
            sprite.position = CGPoint(x: ePos.x, y: ePos.y)
            let eFrame = Int(enemy.animPhase) % 2
            let vulnFlash = Int(blinkClock * 12) % 2
            if isStage2 {
                sprite.size = CGSize(width: 32, height: 32)
                if enemy.mode == .vulnerable {
                    sprite.texture = atlas.teddyVulnerable[vulnFlash]
                } else {
                    sprite.texture = atlas.teddyWalk[eFrame]
                }
                sprite.xScale = (enemy.direction == .left) ? -1.0 : 1.0
            } else {
                sprite.size = CGSize(width: 42, height: 42)
                sprite.xScale = 1.0
                let isVuln = (enemy.mode == .vulnerable)
                let frameIdx = isVuln ? vulnFlash : eFrame
                switch enemy.direction {
                case .down:
                    sprite.texture = isVuln ? atlas.tribesmanVulnDown[frameIdx] : atlas.tribesmanDown[frameIdx]
                case .up:
                    sprite.texture = isVuln ? atlas.tribesmanVulnUp[frameIdx] : atlas.tribesmanUp[frameIdx]
                case .left:
                    sprite.texture = isVuln ? atlas.tribesmanVulnLeft[frameIdx] : atlas.tribesmanLeft[frameIdx]
                case .right:
                    sprite.texture = isVuln ? atlas.tribesmanVulnRight[frameIdx] : atlas.tribesmanRight[frameIdx]
                }
            }
        }

        // Floating popups
        popupLayer.removeAllChildren()
        for pop in engine.popups {
            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.text = pop.text
            lbl.fontSize = pop.isUrgent ? 22 : 16
            lbl.fontColor = pop.isUrgent ? BBCPalette.yellow : BBCPalette.white
            lbl.horizontalAlignmentMode = .center
            lbl.position = CGPoint(x: pop.worldPos.x, y: pop.worldPos.y + 18)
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
            // normY = 0 at top (y = 490), 1 at bottom (y = 70)
            490.0 - CGFloat(normY) * 420.0
        }

        // 5 vertical red ladder lines
        for lane in 0..<AmidakujiLadder.laneCount {
            let x = laneX(Double(lane))
            let linePath = CGMutablePath()
            linePath.move(to: CGPoint(x: x, y: ladderY(0)))
            linePath.addLine(to: CGPoint(x: x, y: ladderY(1)))
            let node = SKShapeNode(path: linePath)
            node.strokeColor = BBCPalette.red
            node.lineWidth = 5
            bonusLayer.addChild(node)
        }

        // Horizontal red rungs
        for rung in bonus.ladder.rungs {
            let y = ladderY(rung.y)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: laneX(Double(rung.leftLane)), y: y))
            p.addLine(to: CGPoint(x: laneX(Double(rung.leftLane + 1)), y: y))
            let node = SKShapeNode(path: p)
            node.strokeColor = BBCPalette.red
            node.lineWidth = 5
            bonusLayer.addChild(node)
        }

        // Bananas at bottom
        let bananaNode = SKSpriteNode(texture: atlas.bananas)
        bananaNode.size = CGSize(width: 40, height: 40)
        bananaNode.position = CGPoint(x: laneX(Double(bonus.ladder.bananaLane)), y: 36)
        bonusLayer.addChild(bananaNode)

        // Monkey + yellow trail
        let bonusFrame = Int(blinkClock * 8) % 2
        let monkeyNode = SKSpriteNode(texture: atlas.monkeyFront[bonusFrame])
        monkeyNode.size = CGSize(width: 36, height: 36)
        monkeyNode.zPosition = 5

        switch bonus.phase {
        case .pacing:
            monkeyNode.texture = bonus.paceDirection >= 0 ? atlas.monkeyRight[bonusFrame] : atlas.monkeyLeft[bonusFrame]
            monkeyNode.position = CGPoint(x: laneX(bonus.paceLane), y: ladderY(0) + 22)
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
                    monkeyNode.texture = dl > 0 ? atlas.monkeyRight[bonusFrame] : atlas.monkeyLeft[bonusFrame]
                } else {
                    monkeyNode.texture = atlas.monkeyClimb[bonusFrame]
                }
            } else {
                monkeyNode.texture = atlas.monkeyClimb[bonusFrame]
            }
            monkeyNode.position = CGPoint(x: laneX(cur.lane), y: ladderY(cur.y))

        case .result(let won, _, let waypoints, _):
            drawTrail(waypoints, laneX: laneX, ladderY: ladderY)
            let last = waypoints.last ?? LadderPoint(lane: 0, y: 1)
            monkeyNode.texture = atlas.monkeyFront[Int(blinkClock * 4) % 2]
            monkeyNode.position = CGPoint(x: laneX(last.lane), y: ladderY(last.y))

            let banner = SKLabelNode(fontNamed: "Menlo-Bold")
            banner.text = won ? "1000 BONUS POINTS!" : "MISSED THE BANANAS!"
            banner.fontSize = 26
            banner.fontColor = won ? BBCPalette.green : BBCPalette.red
            banner.position = CGPoint(x: 400, y: -14)
            bonusLayer.addChild(banner)
        }

        bonusLayer.addChild(monkeyNode)
    }

    private func drawTrail(_ trail: [LadderPoint], laneX: (Double) -> CGFloat, ladderY: (Double) -> CGFloat) {
        guard trail.count >= 2 else { return }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: laneX(trail[0].lane), y: ladderY(trail[0].y)))
        for pt in trail.dropFirst() {
            path.addLine(to: CGPoint(x: laneX(pt.lane), y: ladderY(pt.y)))
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = BBCPalette.yellow
        node.lineWidth = 6
        node.zPosition = 3
        bonusLayer.addChild(node)
    }

    // MARK: - Title, Intro, Info Pages & Overlays

    private func addSolidPageBackdrop() {
        pageLayer.removeAllChildren()
        let bg = SKShapeNode(rect: CGRect(x: 0, y: 64, width: 1024, height: 704))
        bg.fillColor = BBCPalette.black
        bg.strokeColor = .clear
        bg.zPosition = 0
        pageLayer.addChild(bg)
    }

    private func renderTitlePage() {
        addSolidPageBackdrop()

        let title = SKLabelNode(fontNamed: "Menlo-Bold")
        title.text = "CRAZY PAINTER"
        title.fontSize = 62
        title.fontColor = BBCPalette.yellow
        title.position = CGPoint(x: 512, y: 660)
        title.zPosition = 2
        pageLayer.addChild(title)

        let sub = SKLabelNode(fontNamed: "Menlo-Bold")
        sub.text = "BBC MICRO MODE 2 EDITION  (v0.5 BASELINE)"
        sub.fontSize = 18
        sub.fontColor = BBCPalette.cyan
        sub.position = CGPoint(x: 512, y: 622)
        sub.zPosition = 2
        pageLayer.addChild(sub)

        // Character cast showcase
        let cast: [(String, SKTexture, NSColor, CGFloat)] = [
            ("MONKEY", atlas.monkeyFront[Int(blinkClock * 4) % 2], BBCPalette.green, 250),
            ("TRIBESMAN", atlas.tribesmanDown[Int(blinkClock * 4) % 2], BBCPalette.red, 424),
            ("ROLLER", atlas.rollerWalk[Int(blinkClock * 4) % 2], BBCPalette.yellow, 598),
            ("TEDDY", atlas.teddyWalk[Int(blinkClock * 4) % 2], BBCPalette.cyan, 772)
        ]
        for (name, tex, col, x) in cast {
            let spr = SKSpriteNode(texture: tex)
            spr.size = CGSize(width: 48, height: 48)
            spr.position = CGPoint(x: x, y: 540)
            spr.zPosition = 2
            pageLayer.addChild(spr)

            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.text = name
            lbl.fontSize = 14
            lbl.fontColor = col
            lbl.position = CGPoint(x: x, y: 496)
            lbl.zPosition = 2
            pageLayer.addChild(lbl)
        }

        // Top 3 High Scores preview
        let hsHeader = SKLabelNode(fontNamed: "Menlo-Bold")
        hsHeader.text = "TOP PAINTERS"
        hsHeader.fontSize = 20
        hsHeader.fontColor = BBCPalette.magenta
        hsHeader.position = CGPoint(x: 512, y: 428)
        hsHeader.zPosition = 2
        pageLayer.addChild(hsHeader)

        for (i, entry) in engine.highScoreStore.entries.prefix(3).enumerated() {
            let row = SKLabelNode(fontNamed: "Menlo-Bold")
            row.text = String(format: "%d.  %@   %06d   LOOP %d", i + 1, entry.initials, entry.score, entry.loop)
            row.fontSize = 18
            row.fontColor = i == 0 ? BBCPalette.yellow : BBCPalette.white
            row.position = CGPoint(x: 512, y: 392 - CGFloat(i) * 30)
            row.zPosition = 2
            pageLayer.addChild(row)
        }

        if Int(blinkClock * 2.2) % 2 == 0 {
            let prompt = SKLabelNode(fontNamed: "Menlo-Bold")
            prompt.text = "PRESS SPACE, RETURN OR F1 TO PLAY"
            prompt.fontSize = 24
            prompt.fontColor = BBCPalette.green
            prompt.position = CGPoint(x: 512, y: 230)
            prompt.zPosition = 2
            pageLayer.addChild(prompt)
        }

        let keysHint = SKLabelNode(fontNamed: "Menlo-Bold")
        keysHint.text = "F5 HI-SCORES  ·  F6 CONTROLS  ·  F7 RULES  ·  F8 INPUT MODE"
        keysHint.fontSize = 15
        keysHint.fontColor = BBCPalette.cyan
        keysHint.position = CGPoint(x: 512, y: 150)
        keysHint.zPosition = 2
        pageLayer.addChild(keysHint)
    }

    private func renderInfoPage(_ page: InfoPage) {
        addSolidPageBackdrop()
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
                ("", BBCPalette.white),
                ("F8 CONTROL NOW: \(inputManager.controllerSession.statusText(showNoController: true))", BBCPalette.cyan),
                ("(F6/ESC TO CLOSE)", BBCPalette.white)
            ]

        case .rules:
            titleText = "GAMEPLAY & SCORING RULES"
            lines = [
                ("STAGE 1 - MONKEY VS TRIBESMEN:", BBCPalette.green),
                ("  COLLECT ALL CYAN OBJECTS ON THE RAILS TO FILL CELLS BLUE.", BBCPalette.white),
                ("", BBCPalette.white),
                ("STAGE 2 - PAINT ROLLER VS TEDDY BEARS:", BBCPalette.yellow),
                ("  COMMIT TO ONE YELLOW RECTANGLE UNTIL FILLED RED", BBCPalette.white),
                ("  TO SCORE THE PRINTED 100 - 700 POINT BONUS.", BBCPalette.white),
                ("", BBCPalette.white),
                ("POWER MODE & BONUS:", BBCPalette.magenta),
                ("  PAINT ALL 4 CORNER CELLS TO TURN ENEMIES VULNERABLE!", BBCPalette.white),
                ("  AMIDAKUJI LADDER BETWEEN STAGES AWARDS 1000 PTS.", BBCPalette.white),
                ("  EXTRA LIFE AT 10,000 POINTS.  (F7/ESC TO CLOSE)", BBCPalette.cyan)
            ]
        }

        let header = SKLabelNode(fontNamed: "Menlo-Bold")
        header.text = titleText
        header.fontSize = 30
        header.fontColor = BBCPalette.yellow
        header.position = CGPoint(x: 512, y: 668)
        header.zPosition = 2
        pageLayer.addChild(header)

        for (idx, (line, col)) in lines.enumerated() {
            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.text = line
            lbl.fontSize = 19
            lbl.fontColor = col
            lbl.position = CGPoint(x: 512, y: 580 - CGFloat(idx) * 36)
            lbl.zPosition = 2
            pageLayer.addChild(lbl)
        }
    }

    private func renderStageIntroOverlay(stageKind: StageKind, loop: Int) {
        pageLayer.removeAllChildren()
        let box = SKShapeNode(rectOf: CGSize(width: 480, height: 140), cornerRadius: 6)
        box.fillColor = BBCPalette.black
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
        let box = SKShapeNode(rectOf: CGSize(width: 520, height: 196), cornerRadius: 6)
        box.fillColor = BBCPalette.black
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
        let box = SKShapeNode(rectOf: CGSize(width: 380, height: 96), cornerRadius: 6)
        box.fillColor = BBCPalette.black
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
        addSolidPageBackdrop()

        let h1 = SKLabelNode(fontNamed: "Menlo-Bold")
        h1.text = "NEW HIGH SCORE!"
        h1.fontSize = 36
        h1.fontColor = BBCPalette.yellow
        h1.position = CGPoint(x: 512, y: 580)
        h1.zPosition = 2
        pageLayer.addChild(h1)

        let sc = SKLabelNode(fontNamed: "Menlo-Bold")
        sc.text = String(format: "%06d POINTS", finalScore)
        sc.fontSize = 26
        sc.fontColor = BBCPalette.cyan
        sc.position = CGPoint(x: 512, y: 520)
        sc.zPosition = 2
        pageLayer.addChild(sc)

        for i in 0..<3 {
            let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
            lbl.text = String(initials[i])
            lbl.fontSize = 54
            lbl.fontColor = (i == cursorIndex) ? BBCPalette.green : BBCPalette.white
            lbl.position = CGPoint(x: 432 + CGFloat(i) * 80, y: 400)
            lbl.zPosition = 2
            pageLayer.addChild(lbl)

            if i == cursorIndex {
                let underline = SKShapeNode(rect: CGRect(x: 408 + CGFloat(i) * 80, y: 386, width: 48, height: 4))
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
        hint.position = CGPoint(x: 512, y: 290)
        hint.zPosition = 2
        pageLayer.addChild(hint)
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
                title: "DISPLAY",
                status: "BBC v0.5",
                state: .dim
            )
        ]

        stripNode.update(keys: keys)
    }
}
