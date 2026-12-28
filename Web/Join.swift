import AppleShims
import BBCController
import BBCFrame
import CrazyPainterCore

/// The pictures Export.swift saved for one of an atlas's names.
func sprites(_ name: String) -> [SKTexture] {
    var all: [SKTexture] = []
    while let i = NSImage(contentsOf: URL(fileURLWithPath: "\(name)_\(all.count).png"))?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
        let t = SKTexture(cgImage: i)
        t.filteringMode = name.hasPrefix("Classic") ? .nearest : .linear
        all.append(t)
    }
    return all
}

func makeGame() -> PaintedGame { AppDelegate() }

/// What the Mac's AppDelegate and GameSKView do.
final class AppDelegate: PaintedGame {
    let engine = GameEngine(), soundEngine = SoundEngine(), inputManager = InputManager()
    let scene: CrazyPainterScene
    private var size = CGSize(width: 1024, height: 832)

    init() {
        scene = CrazyPainterScene(engine: engine, soundEngine: soundEngine, inputManager: inputManager)
        scene.onToggleFullScreen = { js_fullscreen() }
        scene.didMove(to: SKView(frame: CGRect(origin: .zero, size: size)))
        soundEngine.start()
    }

    func drawFrame(_ ctx: CGContext, _ size: CGSize) {
        self.size = size
        ctx.setFillColor(.black)
        ctx.fill(CGRect(origin: .zero, size: size))
        scene.webFrame(ctx, size)
    }

    /// Shift and 8 is the BBC's *, which climbs. The page takes it for F8.
    private func asOnTheMac(_ k: WebKey) -> WebKey {
        guard k.characters == "*", k.keyCode == 100 else { return k }
        var k = k
        k.keyCode = 28
        return k
    }
    func keyDown(_ k: WebKey) { scene.handleKeyDown(asOnTheMac(k)) }
    func keyUp(_ k: WebKey) { scene.handleKeyUp(asOnTheMac(k)) }
    func modifiers(shift: Bool, control: Bool) { scene.handleFlagsChanged(WebKey(keyCode: 56, characters: nil, modifierFlags: flags)) }

    func mouse(_ kind: Int32, _ button: Int, _ p: CGPoint) {
        let up = CGPoint(x: p.x, y: size.height - p.y)
        if kind == 1, button == 0 { scene.handleMouseDown(at: up) }
        scene.handleMouseMoved(at: kind == 3 ? nil : up)
    }

    /// Pauses too, which the Mac game doesn't: a browser stops drawing a page that is out of sight.
    func leave() {
        inputManager.resetTransientState()
        switch engine.screen {
        case .playing, .bonusStage, .stageIntro: engine.setPaused(true)
        default: break
        }
    }
    func fullscreen(_ on: Bool) {}

    /// The digits are only typed, in a name for the high scores.
    var numberKeysInPlay: Int { if case .highScoreEntry = engine.screen { 10 } else { 0 } }

    /// 3 is the enemies about, 8 how high the player is, 9 how many beads are left, 10 whether it is the bonus stage, 11 the time left to
    /// chase the enemies, 12 the jumps left.
    func testState(_ which: Int32) -> Double {
        let at = engine.board.worldPosition(of: engine.player.rail)
        switch which {
        case 0: return Double(engine.score)
        case 1: return Double(engine.lives)
        case 2: return Double(engine.loopNumber * 2 - (engine.currentStageKind == .stage1Monkey ? 1 : 0))
        case 3: return Double(engine.enemies.count)
        case 4:
            switch engine.screen {
            case .title: return 0
            case .highScoreEntry: return 2
            case .gameOver: return 3
            default: return 1
            }
        case 5: return scene.hiResMode ? 0 : 2
        case 6: return engine.isPaused ? 1 : 0
        case 7: return Double(at.x)
        case 8: return Double(at.y)
        case 9: return Double(engine.board.edges.reduce(0) { $0 + $1.dots.count })
        case 10: if case .bonusStage = engine.screen { return 1 } else { return 0 }
        case 11: return engine.powerModeTimer
        default: return Double(engine.player.jumpCharges)
        }
    }

    /// 0 goes to a stage, under way, 1 to the bonus stage, as the Mac's --snapshot does, and 2 to a new game, when he can move.
    func testSet(_ which: Int32, _ value: Int) {
        switch which {
        case 0: engine.prepareSnapshotStage(stageKind: value % 2 == 0 ? .stage1Monkey : .stage2Roller, loop: value / 2 + 1)
        case 1: engine.prepareSnapshotBonusStage()
        default:
            engine.startNewGame()
            while engine.screen != .playing { engine.step(dt: GameConfig.fixedDeltaTime, input: PlayerInput()) }
        }
    }
}

// MARK: The Mac's proofs, run in the browser

/// One game for all the pictures, as on the Mac: the ladder of the bonus stage hangs on what came before.
nonisolated(unsafe) private var posing: (engine: GameEngine, scene: CrazyPainterScene)?

/// Draws the n-th of the pictures that the Mac's --snapshot saves, in its order, counting from 1.
@_expose(wasm, "test_picture") @_cdecl("test_picture")
public func testPicture(_ n: Int32) {
    if posing == nil {
        let engine = GameEngine(highScoreStore: HighScoreStore(fileURL: nil), seed: 0xC4A279A1), input = InputManager()
        input.controllerSession.selectMode(.keys)
        posing = (engine, CrazyPainterScene(engine: engine, soundEngine: SoundEngine(), inputManager: input))
    }
    let (engine, scene) = posing!, size = CGSize(width: 1024, height: 832)
    scene.setHiResMode(n != 2 && n != 7, persist: false)
    scene.showInfoPageForSnapshot(n == 3 ? .rules : n == 8 ? .controls : nil)
    switch n {
    case 1, 8: engine.returnToTitle()
    case 4, 7: engine.prepareSnapshotStage(stageKind: .stage1Monkey, loop: 1)
    case 5: engine.prepareSnapshotStage(stageKind: .stage2Roller, loop: 1)
    case 6: engine.prepareSnapshotBonusStage()
    case 9:
        engine.prepareSnapshotStage(stageKind: .stage1Monkey, loop: 1)
        engine.setPaused(true)
    default: break
    }
    scene.renderForSnapshot()
    canvas.begin(scaleX: 1, scaleY: 1)
    scene.webDraw(canvas, size)
    canvas.show()
}

/// Leaves the line that the Mac's --trace prints in the inbox.
@_expose(wasm, "test_trace") @_cdecl("test_trace")
public func testTrace() -> Int32 {
    let line = Array(GameEngine.runDeterminismTrace(ticks: 600).utf8)
    line.withUnsafeBytes { inbox.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
    return Int32(line.count)
}
