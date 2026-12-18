import AppKit

/// Exact BBC Micro MODE 2 8-colour primary palette.
public enum BBCPalette {
    public static let black = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
    public static let red = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
    public static let green = NSColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)
    public static let yellow = NSColor(srgbRed: 1, green: 1, blue: 0, alpha: 1)
    public static let blue = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
    public static let magenta = NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1)
    public static let cyan = NSColor(srgbRed: 0, green: 1, blue: 1, alpha: 1)
    public static let white = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

    public static func rgbaBytes(for symbol: Character) -> (UInt8, UInt8, UInt8, UInt8) {
        switch symbol {
        case "K": return (0, 0, 0, 255)
        case "R": return (255, 0, 0, 255)
        case "G": return (0, 255, 0, 255)
        case "Y": return (255, 255, 0, 255)
        case "B": return (0, 0, 255, 255)
        case "M": return (255, 0, 255, 255)
        case "C": return (0, 255, 255, 255)
        case "W": return (255, 255, 255, 255)
        default:  return (0, 0, 0, 0)
        }
    }
}
