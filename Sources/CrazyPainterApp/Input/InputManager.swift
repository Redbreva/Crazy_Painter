import AppKit
import CrazyPainterCore
import GameController

public enum ControlMode: String, CaseIterable {
    case keysAndGamepad
    case keysOnly

    public var label: String {
        switch self {
        case .keysAndGamepad: return "KEYS+PAD"
        case .keysOnly: return "KEYS"
        }
    }

    public mutating func toggle() {
        self = (self == .keysAndGamepad) ? .keysOnly : .keysAndGamepad
    }
}

/// Handles BBC Micro keyboard controls (Z/X/*/?, Shift/Return), Arrow/WASD/Space, F1-F12, and GameController input.
public final class InputManager {
    private static let modeDefaultsKey = "CrazyPainter.ControlMode"

    public var controlMode: ControlMode {
        didSet {
            UserDefaults.standard.set(controlMode.rawValue, forKey: Self.modeDefaultsKey)
        }
    }

    private var directionOrder: [Direction] = []
    private var pressedDirectionQueue: [Direction] = []
    private var jumpQueued: Bool = false

    private var shiftCurrentlyDown: Bool = false
    private var keyPressedWhileShiftHeld: Bool = false

    // GameController edge detection
    private var prevGamepadJump: Bool = false
    private var prevGamepadPause: Bool = false
    private var prevGamepadDir: Direction?

    public init() {
        if let raw = UserDefaults.standard.string(forKey: Self.modeDefaultsKey),
           let saved = ControlMode(rawValue: raw) {
            self.controlMode = saved
        } else {
            self.controlMode = .keysAndGamepad
        }

        NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { _ in }
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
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

        if controlMode == .keysAndGamepad, let pad = activeGamepad() {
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

    private func activeGamepad() -> GCExtendedGamepad? {
        GCController.controllers().first(where: { $0.extendedGamepad != nil })?.extendedGamepad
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
