import AppKit
import CrazyPainterCore
import SpriteKit

// MARK: - CLI Headless Modes (--trace / --icon / --export-sprites)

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
        gameMenu.addItem(NSMenuItem(title: "Play / Resume", action: #selector(menuNewGame), keyEquivalent: "n"))
        gameMenu.addItem(NSMenuItem(title: "Pause", action: #selector(menuPause), keyEquivalent: "p"))
        gameMenu.addItem(NSMenuItem(title: "Restart", action: #selector(menuRestart), keyEquivalent: "r"))
        gameMenu.addItem(NSMenuItem.separator())
        gameMenu.addItem(NSMenuItem(title: "High Scores", action: #selector(menuHighScores), keyEquivalent: ""))
        gameMenu.addItem(NSMenuItem(title: "Controls", action: #selector(menuControls), keyEquivalent: ""))
        gameMenu.addItem(NSMenuItem(title: "Rules", action: #selector(menuRules), keyEquivalent: ""))
        gameMenu.addItem(NSMenuItem(title: "Toggle Keys / Gamepad", action: #selector(menuToggleInputMode), keyEquivalent: ""))
        gameMenu.addItem(NSMenuItem(title: "Return to Title", action: #selector(menuTitle), keyEquivalent: ""))
        gameItem.submenu = gameMenu

        // Audio menu
        let audioItem = NSMenuItem()
        mainMenu.addItem(audioItem)
        let audioMenu = NSMenu(title: "Audio")
        audioMenu.addItem(NSMenuItem(title: "Toggle SFX", action: #selector(menuToggleSound), keyEquivalent: ""))
        audioMenu.addItem(NSMenuItem(title: "Toggle Music", action: #selector(menuToggleMusic), keyEquivalent: ""))
        audioItem.submenu = audioMenu

        // View menu
        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        let classicItem = NSMenuItem(title: "BBC Micro Mode (v0.5)", action: nil, keyEquivalent: "")
        classicItem.state = .on
        viewMenu.addItem(classicItem)
        viewMenu.addItem(NSMenuItem(title: "Toggle Full Screen", action: #selector(menuFullScreen), keyEquivalent: "f"))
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
