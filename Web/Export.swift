import AppKit
import SpriteKit

// Saves the title and every sprite, as the game makes them when it starts: Export <folder> <game's folder>. The names are the atlases' own.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
FileManager.default.changeCurrentDirectoryPath(CommandLine.arguments[2])        // where the atlases look for their files

func save(_ image: CGImage, _ name: String) throws {
    let to = out.appendingPathComponent(name + ".png")
    try FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: to)
}

for (set, atlas) in [("Classic", ClassicSpriteAtlas() as Any), ("HiRes", HiResSpriteAtlas() as Any)] {
    for case let (name?, value) in Mirror(reflecting: atlas).children {
        for (i, texture) in ((value as? [SKTexture]) ?? [value as! SKTexture]).enumerated() { try save(texture.cgImage(), "\(set)/\(name)_\(i)") }
    }
}
try save(titleLogo()!, "logo")
