import AppKit
import BBCController
import CrazyPainterCore
import GameController

public typealias ControlMode = BBCControlMode

/// A press on the controller away from play: on the title, and for a name in the high scores.
public enum PadPress { case confirm, start, back, up, down, left, right }

/// Handles BBC Micro keyboard controls (Z/X/*/?, Shift/Return), Arrow/WASD/Space, F1-F12, and GameController input.
public final class InputManager {
    public let controllerMonitor = BBCControllerMonitor()
    public let controllerSession: BBCControllerSession

    public var controlMode: ControlMode { controllerSession.mode }
    public var hasController: Bool { controllerMonitor.hasController }
    public var controllerBattery: BBCControllerBattery? { controllerMonitor.battery }

    private var directionOrder: [Direction] = []
    private var pressedDirectionQueue: [Direction] = []
    private var jumpQueued: Bool = false

    private var shiftCurrentlyDown: Bool = false
    private var keyPressedWhileShiftHeld: Bool = false

    // GameController edge detection
    private var prevGamepadJump: Bool = false
    private var prevGamepadPause: Bool = false
    private var prevGamepadDir: Direction?
    private var padHeld: [PadPress: Double] = [:]

    public init() {
        self.controllerSession = BBCControllerSession(
            monitor: controllerMonitor,
            allowedModes: [.keys, .joystick],
            defaultsKey: "CrazyPainter.controlMode"
        )
    }

    public func resetTransientState() {
        directionOrder.removeAll()
        pressedDirectionQueue.removeAll()
        jumpQueued = false
    }

    public func handleKeyDown(_ event: NSEvent) -> Bool {
        if shiftCurrentlyDown {
            keyPressedWhileShiftHeld = true
        }

        if let dir = direction(for: event) {
            if !event.isARepeat {
                pressedDirectionQueue.append(dir)
            }
            if let existing = directionOrder.firstIndex(of: dir) {
                directionOrder.remove(at: existing)
            }
            directionOrder.append(dir)
            return true
        }

        // Space (49), Return (36), Enter (76) trigger Jump / Drop / Confirm
        if event.keyCode == 49 || event.keyCode == 36 || event.keyCode == 76 {
            if !event.isARepeat {
                jumpQueued = true
            }
            return true
        }

        return false
    }

    public func handleKeyUp(_ event: NSEvent) {
        if let dir = direction(for: event) {
            directionOrder.removeAll { $0 == dir }
        } else if let chars = event.charactersIgnoringModifiers?.lowercased() {
            // Release all directions matching keyCode in case Shift state changed mid-press (e.g. * or ?)
            if event.keyCode == 28 || event.keyCode == 39 || event.keyCode == 41 || event.keyCode == 30 || event.keyCode == 67 {
                directionOrder.removeAll { $0 == .up }
            } else if event.keyCode == 44 || chars == "/" || chars == "?" {
                directionOrder.removeAll { $0 == .down }
            }
        }
    }

    /// Triggers Jump on Shift release ONLY if no other key (such as Shift+8 '*' or Shift+'/' '?') was pressed while Shift was held.
    public func handleFlagsChanged(_ event: NSEvent) {
        let shiftDown = event.modifierFlags.contains(.shift)
        if shiftDown && !shiftCurrentlyDown {
            shiftCurrentlyDown = true
            keyPressedWhileShiftHeld = false
        } else if !shiftDown && shiftCurrentlyDown {
            shiftCurrentlyDown = false
            if !keyPressedWhileShiftHeld {
                jumpQueued = true
            }
            keyPressedWhileShiftHeld = false
        }
    }

    /// Polls keyboard + optional GameController state for the current simulation tick.
    public func pollInput(allowGamepadPause: () -> Void) -> PlayerInput {
        var held = directionOrder.last
        var pressed = pressedDirectionQueue.isEmpty ? nil : pressedDirectionQueue.removeFirst()
        var jump = jumpQueued
        jumpQueued = false

        if controllerSession.isJoystickActive, let pad = activeGamepad() {
            let gpDir = readGamepadDirection(pad)
            if gpDir != prevGamepadDir {
                if let dir = gpDir {
                    pressed = pressed ?? dir
                }
                prevGamepadDir = gpDir
            }
            if held == nil {
                held = gpDir
            }

            let jumpButtonsDown = pad.buttonA.isPressed || pad.buttonB.isPressed || pad.buttonX.isPressed || pad.buttonY.isPressed
            if jumpButtonsDown && !prevGamepadJump {
                jump = true
            }
            prevGamepadJump = jumpButtonsDown

            let pauseDown = pad.buttonMenu.isPressed
            if pauseDown && !prevGamepadPause {
                allowGamepadPause()
            }
            prevGamepadPause = pauseDown
        }

        return PlayerInput(heldDirection: held, pressedDirection: pressed, jumpPressed: jump)
    }

    /// The controller's new presses, whatever F8 says. Up and down repeat while held.
    public func padPresses(dt: Double) -> [PadPress] {
        guard let pad = activeGamepad() else { padHeld.removeAll(); return [] }
        let way = readGamepadDirection(pad)
        let now: [(PadPress, Bool)] = [
            (.confirm, pad.buttonA.isPressed), (.start, pad.buttonMenu.isPressed), (.back, pad.buttonB.isPressed),
            (.up, way == .up), (.down, way == .down), (.left, way == .left), (.right, way == .right)
        ]
        var new: [PadPress] = []
        for (press, on) in now {
            guard on else { padHeld[press] = nil; continue }
            guard var held = padHeld[press] else { new.append(press); padHeld[press] = 0; continue }
            held += dt
            if held >= 0.45, press == .up || press == .down { new.append(press); held -= 0.10 }
            padHeld[press] = held
        }
        return new
    }

    /// Rumbles for the strongest of what has just happened, while the controller is the one in use.
    public func rumble(for events: [GameEvent]) {
        guard !events.isEmpty, controllerSession.isJoystickActive else { return }
        func play(_ strength: Float, _ sharpness: Float, _ seconds: Double) {
            controllerMonitor.playRumble(impactIntensity: strength, impactSharpness: 0.8, continuousIntensity: strength * 0.8,
                                         continuousSharpness: sharpness, duration: seconds, decayTail: true)
        }
        if events.contains(.lifeLost) {
            play(1, 0.3, 0.6)
        } else if events.contains(.stageCleared) {
            play(0.7, 0.4, 0.5)
        } else if events.contains(where: { if case .enemyCaptured = $0 { true } else { false } }) {
            play(0.65, 0.6, 0.15)
        } else if events.contains(.powerModeStarted) {
            play(0.5, 0.3, 0.4)
        } else if events.contains(where: { if case .cellFilled = $0 { true } else { false } }) {
            play(0.35, 0.5, 0.1)
        }
    }

    /// The button that began the game has to be let go before it jumps or pauses.
    public func waitForPadRelease() {
        prevGamepadJump = true
        prevGamepadPause = true
    }

    private func activeGamepad() -> GCExtendedGamepad? {
        controllerMonitor.refreshController()
        return controllerMonitor.extendedGamepad
    }

    private func readGamepadDirection(_ pad: GCExtendedGamepad) -> Direction? {
        if pad.dpad.up.isPressed { return .up }
        if pad.dpad.down.isPressed { return .down }
        if pad.dpad.left.isPressed { return .left }
        if pad.dpad.right.isPressed { return .right }

        let x = pad.leftThumbstick.xAxis.value
        let y = pad.leftThumbstick.yAxis.value
        let deadzone: Float = 0.35
        if abs(x) > deadzone || abs(y) > deadzone {
            if abs(x) > abs(y) {
                return x > 0 ? .right : .left
            } else {
                return y > 0 ? .up : .down
            }
        }
        return nil
    }

    private func direction(for event: NSEvent) -> Direction? {
        // Arrow keys & WASD & BBC Micro keys
        switch event.keyCode {
        case 123, 0, 6:  return .left  // Left Arrow, A, Z
        case 124, 2, 7:  return .right // Right Arrow, D, X
        case 126, 13, 67, 39, 41, 30: return .up   // Up Arrow, W, Numpad *, ', ;/:, ]
        case 125, 1, 44: return .down  // Down Arrow, S, / or ?
        default:
            break
        }

        if let chars = event.characters {
            if chars == "*" || chars == ":" { return .up }
            if chars == "?" || chars == "/" { return .down }
        }
        return nil
    }
}
