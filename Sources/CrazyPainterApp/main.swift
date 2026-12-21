import AppKit
import CrazyPainterCore
import ImageIO
import SpriteKit
import UniformTypeIdentifiers

// MARK: - CLI Headless Modes (--trace / --icon / --snapshot / --export-sprites)

private func writeSceneSnapshot(view: SKView, scene: CrazyPainterScene, to url: URL) throws {
    guard let tex = view.texture(from: scene) else {
        throw NSError(domain: "Snapshot", code: 1, userInfo: [NSLocalizedDescriptionKey: "view.texture(from:) returned nil"])
    }
    let cgImage = tex.cgImage()
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "Snapshot", code: 2)
    }
    CGImageDestinationAddImage(dest, cgImage, nil)
    if !CGImageDestinationFinalize(dest) {
        throw NSError(domain: "Snapshot", code: 3)
    }
    print("Wrote snapshot \(url.lastPathComponent) (\(cgImage.width)x\(cgImage.height))")
}

private func runSnapshots(outputDir: String) throws {
    let dirURL = URL(fileURLWithPath: outputDir, isDirectory: true)
    try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let engine = GameEngine(highScoreStore: HighScoreStore(fileURL: nil), seed: 0xC4A279A1)
        let soundEngine = SoundEngine()
        let inputManager = InputManager()
        inputManager.controllerSession.selectMode(.keys)

        let frame = NSRect(x: 0, y: 0, width: 1024, height: 832)
        let skView = SKView(frame: frame)
        let scene = CrazyPainterScene(engine: engine, soundEngine: soundEngine, inputManager: inputManager)
        skView.presentScene(scene)

        func snap(_ filename: String) {
            scene.renderForSnapshot()
            do {
                try writeSceneSnapshot(view: skView, scene: scene, to: dirURL.appendingPathComponent(filename))
            } catch {
                fputs("Failed snapshot \(filename): \(error)\n", stderr)
                exit(1)
            }
        }

        // 1. Hi-Res Title
        scene.showInfoPageForSnapshot(nil)
        scene.setHiResMode(true, persist: false)
        engine.returnToTitle()
        snap("01_title_hires.png")

        // 2. Hi-Res Stage 1
        engine.prepareSnapshotStage(stageKind: .stage1Monkey, loop: 1)
        snap("02_stage1_hires.png")

        // 3. Hi-Res Stage 2
        engine.prepareSnapshotStage(stageKind: .stage2Roller, loop: 1)
        snap("03_stage2_hires.png")

        // 4. Hi-Res Amidakuji Bonus Stage
        engine.prepareSnapshotBonusStage()
        snap("04_bonus_hires.png")

        // 5. BBC Micro Classic Mode (Stage 1)
        scene.setHiResMode(false, persist: false)
        engine.prepareSnapshotStage(stageKind: .stage1Monkey, loop: 1)
        snap("05_bbc_classic.png")

        // 6. Controls page (F6)
        scene.setHiResMode(true, persist: false)
        engine.returnToTitle()
        scene.showInfoPageForSnapshot(.controls)
        snap("06_controls.png")

        // 7. Paused overlay (F2 / F11 END GAME)
        scene.showInfoPageForSnapshot(nil)
        engine.prepareSnapshotStage(stageKind: .stage1Monkey, loop: 1)
        engine.setPaused(true)
        snap("07_paused.png")
    }
}

private func handleCLIArguments() -> Bool {
    let args = CommandLine.arguments
    if args.contains("--trace") {
        print(GameEngine.runDeterminismTrace(ticks: 600))
        return true
    }
    if let iconIdx = args.firstIndex(of: "--icon"), iconIdx + 1 < args.count {
        let outPath = args[iconIdx + 1]
        do {
            try AppIconGenerator.writePNG(to: outPath)
            return true
        } catch {
            fputs("Failed to write icon: \(error)\n", stderr)
            exit(1)
        }
    }
    if let snapIdx = args.firstIndex(of: "--snapshot"), snapIdx + 1 < args.count {
        let outDir = args[snapIdx + 1]
        do {
            try runSnapshots(outputDir: outDir)
            return true
        } catch {
            fputs("Failed to write snapshots: \(error)\n", stderr)
            exit(1)
        }
    }
    if let expIdx = args.firstIndex(of: "--export-sprites"), expIdx + 1 < args.count {
        let outDir = args[expIdx + 1]
        let overwrite = args.contains("--force")
        do {
            try ClassicSpriteAtlas.exportClassicSprites(to: outDir, overwrite: overwrite)
            print("Exported classic sprites to \(outDir)")
            return true
        } catch {
            fputs("Failed to export sprites: \(error)\n", stderr)
            exit(1)
        }
    }
    return false
}

// MARK: - Custom SKView Forwarding Keyboard & Mouse Events

final class GameSKView: SKView {
    weak var gameScene: CrazyPainterScene?
    private var trackingAreaRef: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func keyDown(with event: NSEvent) {
        gameScene?.handleKeyDown(event)
    }

    override func keyUp(with event: NSEvent) {
        gameScene?.handleKeyUp(event)
    }

    override func flagsChanged(with event: NSEvent) {
        gameScene?.handleFlagsChanged(event)
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        gameScene?.handleMouseDown(at: pt)
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        gameScene?.handleMouseMoved(at: pt)
    }

    override func mouseExited(with event: NSEvent) {
        gameScene?.handleMouseMoved(at: nil)
    }
}

// MARK: - AppDelegate & Window Management

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var skView: GameSKView!
    private var scene: CrazyPainterScene!
    private let engine = GameEngine()
    private let soundEngine = SoundEngine()
    private let inputManager = InputManager()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let initialSize = NSSize(width: 1024, height: 832)
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Crazy Painter"
        window.backgroundColor = .black
        window.acceptsMouseMovedEvents = true
        window.contentAspectRatio = initialSize
        window.contentMinSize = NSSize(width: 640, height: 520)
        window.center()
        window.delegate = self

        skView = GameSKView(frame: NSRect(origin: .zero, size: initialSize))
        skView.ignoresSiblingOrder = true
        skView.preferredFramesPerSecond = 60

        scene = CrazyPainterScene(engine: engine, soundEngine: soundEngine, inputManager: inputManager)
        scene.onToggleFullScreen = { [weak self] in
            self?.window.toggleFullScreen(nil)
        }
        skView.gameScene = scene
        skView.presentScene(scene)

        window.contentView = skView
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(skView)

        buildMenuBar()
        soundEngine.start()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        soundEngine.stop()
    }

    func windowDidResignKey(_ notification: Notification) {
        inputManager.resetTransientState()
    }

    // MARK: - Menu Actions

    @objc private func menuNewGame() { scene.pressFunctionKey(1) }
    @objc private func menuPause() { scene.pressFunctionKey(2) }
    @objc private func menuRestart() { scene.pressFunctionKey(9) }
    @objc private func menuHighScores() { scene.pressFunctionKey(5) }
    @objc private func menuControls() { scene.pressFunctionKey(6) }
    @objc private func menuRules() { scene.pressFunctionKey(7) }
    @objc private func menuToggleSound() { scene.pressFunctionKey(3) }
    @objc private func menuToggleMusic() { scene.pressFunctionKey(4) }
    @objc private func menuToggleInputMode() { scene.pressFunctionKey(8) }
    @objc private func menuTitle() { scene.pressFunctionKey(11) }
    @objc private func menuToggleHiRes() { scene.pressFunctionKey(12) }
    @objc private func menuFullScreen() { window.toggleFullScreen(nil) }

    private func buildMenuBar() {
        let mainMenu = NSMenu()

        // App menu
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "About Crazy Painter", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""))
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(NSMenuItem(title: "Quit Crazy Painter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu

        // Game menu
        let gameItem = NSMenuItem()
        mainMenu.addItem(gameItem)
        let gameMenu = NSMenu(title: "Game")
        gameMenu.addItem(NSMenuItem(title: "Play / Resume (F1)", action: #selector(menuNewGame), keyEquivalent: "n"))
        gameMenu.addItem(NSMenuItem(title: "Pause / Resume (F2)", action: #selector(menuPause), keyEquivalent: "p"))
        gameMenu.addItem(NSMenuItem(title: "Restart (F9)", action: #selector(menuRestart), keyEquivalent: "r"))
        gameMenu.addItem(NSMenuItem.separator())
        gameMenu.addItem(NSMenuItem(title: "High Scores (F5)", action: #selector(menuHighScores), keyEquivalent: ""))
        gameMenu.addItem(NSMenuItem(title: "Controls (F6)", action: #selector(menuControls), keyEquivalent: ""))
        gameMenu.addItem(NSMenuItem(title: "Rules (F7)", action: #selector(menuRules), keyEquivalent: ""))
        gameMenu.addItem(NSMenuItem(title: "Toggle Keys / Joystick (F8)", action: #selector(menuToggleInputMode), keyEquivalent: ""))
        gameMenu.addItem(NSMenuItem(title: "End Current Game (F11)", action: #selector(menuTitle), keyEquivalent: ""))
        gameItem.submenu = gameMenu

        // Audio menu
        let audioItem = NSMenuItem()
        mainMenu.addItem(audioItem)
        let audioMenu = NSMenu(title: "Audio")
        audioMenu.addItem(NSMenuItem(title: "Toggle Sound FX (F3)", action: #selector(menuToggleSound), keyEquivalent: ""))
        audioMenu.addItem(NSMenuItem(title: "Toggle Music (F4)", action: #selector(menuToggleMusic), keyEquivalent: ""))
        audioItem.submenu = audioMenu

        // View menu
        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(NSMenuItem(title: "Toggle 2027 Hi-Res / BBC Mode (F12)", action: #selector(menuToggleHiRes), keyEquivalent: ""))
        viewMenu.addItem(NSMenuItem(title: "Toggle Full Screen (F10)", action: #selector(menuFullScreen), keyEquivalent: "f"))
        viewItem.submenu = viewMenu

        NSApp.mainMenu = mainMenu
    }
}

// MARK: - Entry Point

if !handleCLIArguments() {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
