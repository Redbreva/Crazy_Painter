import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Renders a crisp 1024x1024 clean-room BBC Micro style app icon PNG for Crazy Painter.
public enum AppIconGenerator {
    public static func writePNG(to path: String) throws {
        let size = 1024
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw NSError(domain: "AppIconGenerator", code: 1)
        }

        // Rounded dark bezel background
        ctx.setFillColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

        // Painted blue corner cells (BBC MODE 2 blue)
        ctx.setFillColor(red: 0.0, green: 0.0, blue: 1.0, alpha: 1.0)
        ctx.fill(CGRect(x: 128, y: 544, width: 320, height: 352))
        ctx.fill(CGRect(x: 576, y: 128, width: 320, height: 320))

        // Cyan unpainted rails
        ctx.setStrokeColor(red: 0.0, green: 1.0, blue: 1.0, alpha: 1.0)
        ctx.setLineWidth(24)
        ctx.stroke(CGRect(x: 128, y: 128, width: 768, height: 768))

        // Painted magenta rails around top-left cell
        ctx.setStrokeColor(red: 1.0, green: 0.0, blue: 1.0, alpha: 1.0)
        ctx.setLineWidth(28)
        ctx.stroke(CGRect(x: 128, y: 544, width: 320, height: 352))

        // Draw crisp monkey sprite scaled in center
        let monkeyImg = ClassicSpriteAtlas.loadCGImage(
            named: "monkey_front_1.png",
            style: "classic",
            fallback: ClassicSpriteAtlas.monkeyGrid1
        )
        ctx.interpolationQuality = .none
        let spriteSize: CGFloat = 448
        let spriteOrigin = CGPoint(x: (CGFloat(size) - spriteSize) * 0.5, y: (CGFloat(size) - spriteSize) * 0.5)
        ctx.draw(monkeyImg, in: CGRect(origin: spriteOrigin, size: CGSize(width: spriteSize, height: spriteSize)))

        guard let outImage = ctx.makeImage() else {
            throw NSError(domain: "AppIconGenerator", code: 2)
        }
        let url = URL(fileURLWithPath: path)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "AppIconGenerator", code: 3)
        }
        CGImageDestinationAddImage(dest, outImage, nil)
        if !CGImageDestinationFinalize(dest) {
            throw NSError(domain: "AppIconGenerator", code: 4)
        }
    }
}
