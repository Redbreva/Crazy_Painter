import AppKit
import CoreGraphics
import ImageIO
import SpriteKit

/// High-resolution sprite atlas for Crazy Painter's 2027 Hi-Res mode (`F12`).
///
/// Stage 1 Monkey (8 poses) and Tribesman (8 poses) load from the clean RGBA cutouts
/// extracted from `Monkey_Hi.png` and `Native_Set_Hi.png` into `sprites/hires/*.png`.
/// Stage 2 (`roller_0/1`, `teddy_0/1`) and Bonus (`bananas`) check `sprites/hires/*.png`
/// first so future 3D renders drop right in with zero code changes, falling back to
/// high-craft shaded CoreGraphics procedural placeholders.
public final class HiResSpriteAtlas {
    public let monkeyFront: [SKTexture]
    public let monkeyLeft: [SKTexture]
    public let monkeyRight: [SKTexture]
    public let monkeyClimb: [SKTexture]
    public let monkeyJumpFront: [SKTexture]
    public let monkeyJumpLeft: [SKTexture]
    public let monkeyJumpRight: [SKTexture]
    public let monkeyJumpClimb: [SKTexture]

    public let tribesmanDown: [SKTexture]
    public let tribesmanUp: [SKTexture]
    public let tribesmanLeft: [SKTexture]
    public let tribesmanRight: [SKTexture]
    public let tribesmanVulnDown: [SKTexture]
    public let tribesmanVulnUp: [SKTexture]
    public let tribesmanVulnLeft: [SKTexture]
    public let tribesmanVulnRight: [SKTexture]

    public let rollerWalk: [SKTexture]
    public let rollerJump: [SKTexture]
    public let teddyWalk: [SKTexture]
    public let teddyVulnerable: [SKTexture]
    public let bananas: SKTexture
    public let lifeMonkey: SKTexture
    public let lifeRoller: SKTexture

    public init() {
        let frontImgs = [
            Self.loadHiResCGImage(named: "monkey_front_0.png", fallback: ClassicSpriteAtlas.monkeyGrid0),
            Self.loadHiResCGImage(named: "monkey_front_1.png", fallback: ClassicSpriteAtlas.monkeyGrid1)
        ]
        let leftImgs = [
            Self.loadHiResCGImage(named: "monkey_left_0.png", fallback: ClassicSpriteAtlas.monkeyGrid0),
            Self.loadHiResCGImage(named: "monkey_left_1.png", fallback: ClassicSpriteAtlas.monkeyGrid1)
        ]
        let rightImgs = [
            Self.loadHiResCGImage(named: "monkey_right_0.png", fallback: ClassicSpriteAtlas.monkeyGrid0),
            Self.loadHiResCGImage(named: "monkey_right_1.png", fallback: ClassicSpriteAtlas.monkeyGrid1)
        ]
        let climbImgs = [
            Self.loadHiResCGImage(named: "monkey_climb_0.png", fallback: ClassicSpriteAtlas.monkeyGrid0),
            Self.loadHiResCGImage(named: "monkey_climb_1.png", fallback: ClassicSpriteAtlas.monkeyGrid1)
        ]

        monkeyFront = frontImgs.map(Self.linearTexture)
        monkeyLeft = leftImgs.map(Self.linearTexture)
        monkeyRight = rightImgs.map(Self.linearTexture)
        monkeyClimb = climbImgs.map(Self.linearTexture)

        monkeyJumpFront = frontImgs.map { Self.linearTexture(Self.makeJumpVariant($0)) }
        monkeyJumpLeft = leftImgs.map { Self.linearTexture(Self.makeJumpVariant($0)) }
        monkeyJumpRight = rightImgs.map { Self.linearTexture(Self.makeJumpVariant($0)) }
        monkeyJumpClimb = climbImgs.map { Self.linearTexture(Self.makeJumpVariant($0)) }

        let tribesmanDownImgs = [
            Self.loadHiResCGImage(named: "tribesman_down_0.png", fallback: ClassicSpriteAtlas.tribesmanGrid0),
            Self.loadHiResCGImage(named: "tribesman_down_1.png", fallback: ClassicSpriteAtlas.tribesmanGrid1)
        ]
        let tribesmanUpImgs = [
            Self.loadHiResCGImage(named: "tribesman_up_0.png", fallback: ClassicSpriteAtlas.tribesmanGrid0),
            Self.loadHiResCGImage(named: "tribesman_up_1.png", fallback: ClassicSpriteAtlas.tribesmanGrid1)
        ]
        let tribesmanLeftImgs = [
            Self.loadHiResCGImage(named: "tribesman_left_0.png", fallback: ClassicSpriteAtlas.tribesmanGrid0),
            Self.loadHiResCGImage(named: "tribesman_left_1.png", fallback: ClassicSpriteAtlas.tribesmanGrid1)
        ]
        let tribesmanRightImgs = [
            Self.loadHiResCGImage(named: "tribesman_right_0.png", fallback: ClassicSpriteAtlas.tribesmanGrid0),
            Self.loadHiResCGImage(named: "tribesman_right_1.png", fallback: ClassicSpriteAtlas.tribesmanGrid1)
        ]

        tribesmanDown = tribesmanDownImgs.map(Self.linearTexture)
        tribesmanUp = tribesmanUpImgs.map(Self.linearTexture)
        tribesmanLeft = tribesmanLeftImgs.map(Self.linearTexture)
        tribesmanRight = tribesmanRightImgs.map(Self.linearTexture)

        tribesmanVulnDown = [
            Self.linearTexture(Self.makeVulnerableVariant(tribesmanDownImgs[0], flashWhite: true)),
            Self.linearTexture(Self.makeVulnerableVariant(tribesmanDownImgs[1], flashWhite: false))
        ]
        tribesmanVulnUp = [
            Self.linearTexture(Self.makeVulnerableVariant(tribesmanUpImgs[0], flashWhite: true)),
            Self.linearTexture(Self.makeVulnerableVariant(tribesmanUpImgs[1], flashWhite: false))
        ]
        tribesmanVulnLeft = [
            Self.linearTexture(Self.makeVulnerableVariant(tribesmanLeftImgs[0], flashWhite: true)),
            Self.linearTexture(Self.makeVulnerableVariant(tribesmanLeftImgs[1], flashWhite: false))
        ]
        tribesmanVulnRight = [
            Self.linearTexture(Self.makeVulnerableVariant(tribesmanRightImgs[0], flashWhite: true)),
            Self.linearTexture(Self.makeVulnerableVariant(tribesmanRightImgs[1], flashWhite: false))
        ]

        // Stage 2 & Bonus: disk-first so future Nano Banana 3D sprites drop straight in
        let rollerImgs = [
            Self.loadOptionalHiResCGImage(named: "roller_0.png") ?? Self.drawProceduralRoller(frame: 0),
            Self.loadOptionalHiResCGImage(named: "roller_1.png") ?? Self.drawProceduralRoller(frame: 1)
        ]
        rollerWalk = rollerImgs.map(Self.linearTexture)
        rollerJump = rollerImgs.map { Self.linearTexture(Self.makeJumpVariant($0)) }

        let teddyImgs = [
            Self.loadOptionalHiResCGImage(named: "teddy_0.png") ?? Self.drawProceduralTeddy(frame: 0),
            Self.loadOptionalHiResCGImage(named: "teddy_1.png") ?? Self.drawProceduralTeddy(frame: 1)
        ]
        teddyWalk = teddyImgs.map(Self.linearTexture)
        teddyVulnerable = [
            Self.linearTexture(Self.makeVulnerableVariant(teddyImgs[0], flashWhite: true)),
            Self.linearTexture(Self.makeVulnerableVariant(teddyImgs[1], flashWhite: false))
        ]

        let bananasImg = Self.loadOptionalHiResCGImage(named: "bananas.png") ?? Self.drawProceduralBananas()
        bananas = Self.linearTexture(bananasImg)

        lifeMonkey = monkeyFront[0]
        lifeRoller = rollerWalk[0]
    }

    /// Computes proportional sprite dimensions matching `texture`'s natural aspect ratio.
    public static func size(for texture: SKTexture, targetHeight: CGFloat) -> CGSize {
        let natural = texture.size()
        guard natural.height > 0 && natural.width > 0 else {
            return CGSize(width: targetHeight, height: targetHeight)
        }
        let scale = targetHeight / natural.height
        return CGSize(width: natural.width * scale, height: targetHeight)
    }

    private static func linearTexture(_ image: CGImage) -> SKTexture {
        let tex = SKTexture(cgImage: image)
        tex.filteringMode = .linear
        tex.usesMipmaps = true
        return tex
    }

    public static func loadOptionalHiResCGImage(named filename: String) -> CGImage? {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("sprites/hires/\(filename)"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("assets/sprites/hires/\(filename)")
        ]
        for urlOpt in candidates {
            if let url = urlOpt,
               FileManager.default.fileExists(atPath: url.path),
               let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                return image
            }
        }
        return nil
    }

    public static func loadHiResCGImage(named filename: String, fallback: [String]) -> CGImage {
        if let img = loadOptionalHiResCGImage(named: filename) {
            return img
        }
        return ClassicSpriteAtlas.loadCGImage(named: filename, style: "classic", fallback: fallback)
    }

    // MARK: - Shaded Hi-Res Variant Filters

    /// Shifts luminance into luminous electric cyan-aqua while preserving 3D shading and adding a rim glow.
    public static func makeJumpVariant(_ image: CGImage) -> CGImage {
        let w = image.width
        let h = image.height
        var src = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: &src, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: colorSpace, bitmapInfo: bitmapInfo
        ) else {
            return image
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))

        var dst = src
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                let a = src[i + 3]
                if a == 0 {
                    // Subtle outer cyan halo if touching an opaque neighbor
                    var touch = false
                    if x > 0 && src[i - 1] > 40 { touch = true }
                    if !touch && x + 1 < w && src[i + 7] > 40 { touch = true }
                    if !touch && y > 0 && src[i - w * 4 + 3] > 40 { touch = true }
                    if !touch && y + 1 < h && src[i + w * 4 + 3] > 40 { touch = true }
                    if touch {
                        dst[i] = 28
                        dst[i + 1] = 200
                        dst[i + 2] = 220
                        dst[i + 3] = 220
                    }
                    continue
                }
                let af = Double(a) / 255.0
                let r = Double(src[i]) / af
                let g = Double(src[i + 1]) / af
                let b = Double(src[i + 2]) / af
                let lum = min(255.0, 0.299 * r + 0.587 * g + 0.114 * b)
                let nr = min(255.0, lum * 0.25)
                let ng = min(255.0, lum * 0.85 + 45.0)
                let nb = min(255.0, lum * 0.95 + 65.0)
                dst[i] = UInt8(max(0, min(255, nr * af)))
                dst[i + 1] = UInt8(max(0, min(255, ng * af)))
                dst[i + 2] = UInt8(max(0, min(255, nb * af)))
                dst[i + 3] = a
            }
        }

        let provider = CGDataProvider(data: Data(dst) as CFData)!
        return CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )!
    }

    /// Preserves shading while tinting toward glowing pearl-white or vivid crimson-coral.
    public static func makeVulnerableVariant(_ image: CGImage, flashWhite: Bool) -> CGImage {
        let w = image.width
        let h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: colorSpace, bitmapInfo: bitmapInfo
        ) else {
            return image
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))

        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = pixels[i + 3]
            if a == 0 { continue }
            let af = Double(a) / 255.0
            let r = Double(pixels[i]) / af
            let g = Double(pixels[i + 1]) / af
            let b = Double(pixels[i + 2]) / af
            let lum = min(255.0, 0.299 * r + 0.587 * g + 0.114 * b)
            let nr: Double
            let ng: Double
            let nb: Double
            if flashWhite {
                nr = min(255.0, 155.0 + lum * 0.42)
                ng = min(255.0, 165.0 + lum * 0.38)
                nb = min(255.0, 190.0 + lum * 0.30)
            } else {
                nr = min(255.0, 135.0 + lum * 0.50)
                ng = min(255.0, 22.0 + lum * 0.28)
                nb = min(255.0, 38.0 + lum * 0.26)
            }
            pixels[i] = UInt8(max(0, min(255, nr * af)))
            pixels[i + 1] = UInt8(max(0, min(255, ng * af)))
            pixels[i + 2] = UInt8(max(0, min(255, nb * af)))
            pixels[i + 3] = a
        }

        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )!
    }

    // MARK: - Procedural Shaded Placeholder Sprites (Stage 2 & Bonus)

    private static func makeCanvas(size: Int = 256, draw: (CGContext, CGFloat) -> Void) -> CGImage {
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high
        draw(ctx, CGFloat(size))
        return ctx.makeImage()!
    }

    private static func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    /// Shaded 3D-feel Paint Roller placeholder (golden wool cylinder, rotating magenta stripes, chrome fork, crimson handle).
    private static func drawProceduralRoller(frame: Int) -> CGImage {
        makeCanvas { ctx, s in
            let cs = CGColorSpaceCreateDeviceRGB()
            let bob: CGFloat = frame == 0 ? 0 : 4

            // Slight expressive tilt
            ctx.saveGState()
            ctx.translateBy(x: s * 0.5, y: s * 0.5 + bob)
            ctx.rotate(by: frame == 0 ? -0.10 : -0.03)
            ctx.translateBy(x: -s * 0.5, y: -s * 0.5)

            // 1. Metallic wire fork / axle (connects handle collar to right cap of roller)
            ctx.saveGState()
            let wire = CGMutablePath()
            wire.move(to: CGPoint(x: 128, y: 102))
            wire.addLine(to: CGPoint(x: 128, y: 124))
            wire.addCurve(to: CGPoint(x: 204, y: 146), control1: CGPoint(x: 128, y: 138), control2: CGPoint(x: 204, y: 132))
            wire.addLine(to: CGPoint(x: 204, y: 186))
            wire.addCurve(to: CGPoint(x: 192, y: 186), control1: CGPoint(x: 204, y: 194), control2: CGPoint(x: 192, y: 194))
            ctx.addPath(wire)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(color(0.28, 0.31, 0.36))
            ctx.setLineWidth(14)
            ctx.strokePath()
            ctx.addPath(wire)
            ctx.setStrokeColor(color(0.82, 0.86, 0.92))
            ctx.setLineWidth(8)
            ctx.strokePath()
            ctx.addPath(wire)
            ctx.setStrokeColor(color(0.98, 0.99, 1.0, 0.85))
            ctx.setLineWidth(3)
            ctx.strokePath()
            ctx.restoreGState()

            // 2. Brass ferrule collar
            let collarRect = CGRect(x: 112, y: 92, width: 32, height: 18)
            let collarPath = CGPath(roundedRect: collarRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
            ctx.saveGState()
            ctx.addPath(collarPath)
            ctx.clip()
            let collarGrad = CGGradient(
                colorsSpace: cs,
                colors: [color(0.75, 0.62, 0.25), color(0.98, 0.90, 0.56), color(0.55, 0.42, 0.14)] as CFArray,
                locations: [0.0, 0.38, 1.0]
            )!
            ctx.drawLinearGradient(collarGrad, start: CGPoint(x: 112, y: 100), end: CGPoint(x: 144, y: 100), options: [])
            ctx.restoreGState()

            // 3. Contoured crimson lacquered wooden handle
            ctx.saveGState()
            let handle = CGMutablePath()
            handle.move(to: CGPoint(x: 115, y: 94))
            handle.addCurve(to: CGPoint(x: 108, y: 40), control1: CGPoint(x: 112, y: 74), control2: CGPoint(x: 106, y: 56))
            handle.addCurve(to: CGPoint(x: 128, y: 18), control1: CGPoint(x: 110, y: 24), control2: CGPoint(x: 118, y: 18))
            handle.addCurve(to: CGPoint(x: 148, y: 40), control1: CGPoint(x: 138, y: 18), control2: CGPoint(x: 146, y: 24))
            handle.addCurve(to: CGPoint(x: 141, y: 94), control1: CGPoint(x: 150, y: 56), control2: CGPoint(x: 144, y: 74))
            handle.closeSubpath()
            ctx.addPath(handle)
            ctx.clip()
            let handleGrad = CGGradient(
                colorsSpace: cs,
                colors: [color(0.52, 0.05, 0.10), color(0.92, 0.18, 0.24), color(0.98, 0.44, 0.40), color(0.45, 0.04, 0.09)] as CFArray,
                locations: [0.0, 0.32, 0.50, 1.0]
            )!
            ctx.drawLinearGradient(handleGrad, start: CGPoint(x: 106, y: 55), end: CGPoint(x: 150, y: 55), options: [])
            // Wood glossy highlight streak
            ctx.setFillColor(color(1, 1, 1, 0.28))
            ctx.fillEllipse(in: CGRect(x: 118, y: 36, width: 8, height: 42))
            ctx.restoreGState()
            // Handle subtle dark outline & hanging hole
            ctx.addPath(handle)
            ctx.setStrokeColor(color(0.28, 0.02, 0.05, 0.85))
            ctx.setLineWidth(3)
            ctx.strokePath()
            ctx.setFillColor(color(0.18, 0.05, 0.07))
            ctx.fillEllipse(in: CGRect(x: 123, y: 27, width: 10, height: 10))

            // 4. Plump golden-yellow wool roller cylinder
            let rollerRect = CGRect(x: 42, y: 150, width: 162, height: 74)
            let rollerPath = CGPath(roundedRect: rollerRect, cornerWidth: 22, cornerHeight: 22, transform: nil)
            ctx.saveGState()
            ctx.addPath(rollerPath)
            ctx.clip()
            let woolGrad = CGGradient(
                colorsSpace: cs,
                colors: [color(0.76, 0.46, 0.04), color(1.0, 0.85, 0.22), color(1.0, 0.96, 0.62), color(0.95, 0.72, 0.10), color(0.60, 0.33, 0.02)] as CFArray,
                locations: [0.0, 0.26, 0.68, 0.86, 1.0]
            )!
            ctx.drawLinearGradient(woolGrad, start: CGPoint(x: 0, y: rollerRect.minY), end: CGPoint(x: 0, y: rollerRect.maxY), options: [])

            // Rotating magenta wet-paint stripes (offset vertically between frames!)
            let stripeOffset: CGFloat = frame == 0 ? 0 : 18
            for k in -1...2 {
                let sy = rollerRect.minY + CGFloat(k) * 24 + stripeOffset
                let band = CGRect(x: rollerRect.minX - 6, y: sy, width: rollerRect.width + 12, height: 11)
                ctx.setFillColor(color(0.94, 0.12, 0.64, 0.72))
                ctx.fill(band)
                ctx.setFillColor(color(1.0, 0.62, 0.88, 0.42))
                ctx.fill(CGRect(x: band.minX, y: band.midY + 1, width: band.width, height: 3))
            }

            // Fluffy wool specular sheen band along upper front
            let sheenGrad = CGGradient(
                colorsSpace: cs,
                colors: [color(1, 1, 1, 0.0), color(1, 1, 1, 0.42), color(1, 1, 1, 0.0)] as CFArray,
                locations: [0.0, 0.5, 1.0]
            )!
            ctx.drawLinearGradient(sheenGrad, start: CGPoint(x: 0, y: 194), end: CGPoint(x: 0, y: 218), options: [])
            ctx.restoreGState()

            // Roller end-cap (left & right rims)
            ctx.setFillColor(color(0.68, 0.42, 0.06))
            ctx.fillEllipse(in: CGRect(x: 38, y: 158, width: 22, height: 58))
            ctx.setFillColor(color(0.95, 0.76, 0.25))
            ctx.fillEllipse(in: CGRect(x: 42, y: 164, width: 14, height: 46))

            // Roller crisp dark rim
            ctx.addPath(rollerPath)
            ctx.setStrokeColor(color(0.32, 0.16, 0.02, 0.9))
            ctx.setLineWidth(3.5)
            ctx.strokePath()

            // Two cute specular cartoon eyes on the roller face for classic arcade charm
            let eyeY: CGFloat = frame == 0 ? 184 : 188
            for ex in [CGFloat(92), CGFloat(138)] {
                ctx.setFillColor(color(1, 1, 1))
                ctx.fillEllipse(in: CGRect(x: ex - 10, y: eyeY - 12, width: 20, height: 24))
                ctx.setStrokeColor(color(0.2, 0.08, 0.02, 0.7))
                ctx.setLineWidth(2)
                ctx.strokeEllipse(in: CGRect(x: ex - 10, y: eyeY - 12, width: 20, height: 24))
                ctx.setFillColor(color(0.12, 0.06, 0.18))
                ctx.fillEllipse(in: CGRect(x: ex - 4, y: eyeY - 6, width: 11, height: 13))
                ctx.setFillColor(color(1, 1, 1))
                ctx.fillEllipse(in: CGRect(x: ex, y: eyeY + 1, width: 4.5, height: 4.5))
            }

            ctx.restoreGState()
        }
    }

    /// Shaded 3D-feel plush cyan-blue Teddy Bear placeholder (radial shading, stitched cream patches, swinging limbs).
    private static func drawProceduralTeddy(frame: Int) -> CGImage {
        makeCanvas { ctx, s in
            let cs = CGColorSpaceCreateDeviceRGB()
            let swing: CGFloat = frame == 0 ? -10 : 10
            let bob: CGFloat = frame == 0 ? 0 : 4

            func plushSphere(rect: CGRect, light: CGColor, mid: CGColor, dark: CGColor, stroke: CGColor? = nil) {
                ctx.saveGState()
                ctx.addEllipse(in: rect)
                ctx.clip()
                let center = CGPoint(x: rect.minX + rect.width * 0.34, y: rect.minY + rect.height * 0.70)
                let grad = CGGradient(colorsSpace: cs, colors: [light, mid, dark] as CFArray, locations: [0.0, 0.55, 1.0])!
                ctx.drawRadialGradient(
                    grad,
                    startCenter: center, startRadius: rect.width * 0.05,
                    endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: max(rect.width, rect.height) * 0.62,
                    options: [.drawsAfterEndLocation]
                )
                ctx.restoreGState()
                if let stroke = stroke {
                    ctx.setStrokeColor(stroke)
                    ctx.setLineWidth(2.5)
                    ctx.strokeEllipse(in: rect)
                }
            }

            let furLight = color(0.46, 0.94, 0.98)
            let furMid = color(0.08, 0.68, 0.80)
            let furDark = color(0.04, 0.34, 0.46)
            let rim = color(0.03, 0.18, 0.28, 0.85)
            let creamLight = color(1.0, 0.97, 0.90)
            let creamMid = color(0.92, 0.84, 0.70)
            let creamDark = color(0.68, 0.58, 0.44)

            // Feet (alternating stride)
            let leftFootY: CGFloat = 20 + max(0, swing * 0.6)
            let rightFootY: CGFloat = 20 + max(0, -swing * 0.6)
            plushSphere(rect: CGRect(x: 74, y: leftFootY, width: 42, height: 34), light: furLight, mid: furMid, dark: furDark, stroke: rim)
            plushSphere(rect: CGRect(x: 140, y: rightFootY, width: 42, height: 34), light: furLight, mid: furMid, dark: furDark, stroke: rim)
            plushSphere(rect: CGRect(x: 84, y: leftFootY + 6, width: 22, height: 18), light: creamLight, mid: creamMid, dark: creamDark)
            plushSphere(rect: CGRect(x: 150, y: rightFootY + 6, width: 22, height: 18), light: creamLight, mid: creamMid, dark: creamDark)

            // Swinging plush arms
            ctx.saveGState()
            ctx.translateBy(x: 76, y: 112 + bob)
            ctx.rotate(by: -0.35 + swing * 0.025)
            plushSphere(rect: CGRect(x: -36, y: -16, width: 52, height: 34), light: furLight, mid: furMid, dark: furDark, stroke: rim)
            ctx.restoreGState()

            ctx.saveGState()
            ctx.translateBy(x: 180, y: 112 + bob)
            ctx.rotate(by: 0.35 + swing * 0.025)
            plushSphere(rect: CGRect(x: -16, y: -16, width: 52, height: 34), light: furLight, mid: furMid, dark: furDark, stroke: rim)
            ctx.restoreGState()

            // Round torso + cream stitched belly patch
            plushSphere(rect: CGRect(x: 70, y: 38 + bob, width: 116, height: 102), light: furLight, mid: furMid, dark: furDark, stroke: rim)
            plushSphere(rect: CGRect(x: 92, y: 50 + bob, width: 72, height: 64), light: creamLight, mid: creamMid, dark: creamDark)

            // Ears (back)
            let hy = bob
            plushSphere(rect: CGRect(x: 56, y: 186 + hy, width: 48, height: 48), light: furLight, mid: furMid, dark: furDark, stroke: rim)
            plushSphere(rect: CGRect(x: 152, y: 186 + hy, width: 48, height: 48), light: furLight, mid: furMid, dark: furDark, stroke: rim)
            plushSphere(rect: CGRect(x: 68, y: 198 + hy, width: 24, height: 24), light: creamLight, mid: creamMid, dark: creamDark)
            plushSphere(rect: CGRect(x: 164, y: 198 + hy, width: 24, height: 24), light: creamLight, mid: creamMid, dark: creamDark)

            // Head
            plushSphere(rect: CGRect(x: 64, y: 122 + hy, width: 128, height: 106), light: furLight, mid: furMid, dark: furDark, stroke: rim)

            // Subtle stitched center forehead seam
            ctx.saveGState()
            ctx.setStrokeColor(color(0.05, 0.30, 0.42, 0.45))
            ctx.setLineWidth(2)
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.move(to: CGPoint(x: s * 0.5, y: 182 + hy))
            ctx.addLine(to: CGPoint(x: s * 0.5, y: 222 + hy))
            ctx.strokePath()
            ctx.restoreGState()

            // Plush cream muzzle
            plushSphere(rect: CGRect(x: 96, y: 132 + hy, width: 64, height: 44), light: creamLight, mid: creamMid, dark: creamDark)

            // Glossy button nose & smile
            ctx.setFillColor(color(0.10, 0.08, 0.14))
            ctx.fillEllipse(in: CGRect(x: 117, y: 154 + hy, width: 22, height: 15))
            ctx.setFillColor(color(1, 1, 1, 0.65))
            ctx.fillEllipse(in: CGRect(x: 121, y: 161 + hy, width: 6, height: 4))

            ctx.setStrokeColor(color(0.18, 0.10, 0.14))
            ctx.setLineWidth(3)
            ctx.setLineCap(.round)
            let smile = CGMutablePath()
            smile.move(to: CGPoint(x: 114, y: 147 + hy))
            smile.addQuadCurve(to: CGPoint(x: 128, y: 147 + hy), control: CGPoint(x: 121, y: 139 + hy))
            smile.addQuadCurve(to: CGPoint(x: 142, y: 147 + hy), control: CGPoint(x: 135, y: 139 + hy))
            ctx.addPath(smile)
            ctx.strokePath()

            // Glossy dark button eyes
            for ex in [CGFloat(98), CGFloat(146)] {
                ctx.setFillColor(color(0.06, 0.06, 0.10))
                ctx.fillEllipse(in: CGRect(x: ex, y: 175 + hy, width: 16, height: 19))
                ctx.setFillColor(color(1, 1, 1, 0.92))
                ctx.fillEllipse(in: CGRect(x: ex + 3, y: 185 + hy, width: 5.5, height: 5.5))
                ctx.setFillColor(color(1, 1, 1, 0.4))
                ctx.fillEllipse(in: CGRect(x: ex + 9, y: 179 + hy, width: 3, height: 3))
            }

            // Cute rosy-red bow tie on neck for extra storybook charm
            ctx.setFillColor(color(0.92, 0.18, 0.28))
            let bow = CGMutablePath()
            bow.move(to: CGPoint(x: 128, y: 124 + hy))
            bow.addLine(to: CGPoint(x: 102, y: 134 + hy))
            bow.addLine(to: CGPoint(x: 102, y: 114 + hy))
            bow.closeSubpath()
            bow.move(to: CGPoint(x: 128, y: 124 + hy))
            bow.addLine(to: CGPoint(x: 154, y: 134 + hy))
            bow.addLine(to: CGPoint(x: 154, y: 114 + hy))
            bow.closeSubpath()
            ctx.addPath(bow)
            ctx.fillPath()
            ctx.setFillColor(color(1.0, 0.42, 0.48))
            ctx.fillEllipse(in: CGRect(x: 120, y: 116 + hy, width: 16, height: 16))
        }
    }

    /// Shaded tropical cluster of 4 golden bananas with warm highlights and green stem crown.
    private static func drawProceduralBananas() -> CGImage {
        makeCanvas { ctx, _ in
            let cs = CGColorSpaceCreateDeviceRGB()

            func banana(x: CGFloat, y: CGFloat, angle: CGFloat, scaleX: CGFloat = 1.0, brightness: CGFloat = 1.0) {
                ctx.saveGState()
                ctx.translateBy(x: x, y: y)
                ctx.rotate(by: angle)
                ctx.scaleBy(x: scaleX, y: 1.0)

                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: 82))
                p.addCurve(to: CGPoint(x: -54, y: -74), control1: CGPoint(x: -38, y: 40), control2: CGPoint(x: -64, y: -26))
                p.addQuadCurve(to: CGPoint(x: -38, y: -82), control: CGPoint(x: -48, y: -88))
                p.addCurve(to: CGPoint(x: 14, y: 78), control1: CGPoint(x: -24, y: -18), control2: CGPoint(x: -4, y: 38))
                p.closeSubpath()

                ctx.saveGState()
                ctx.addPath(p)
                ctx.clip()
                let g = CGGradient(
                    colorsSpace: cs,
                    colors: [
                        color(0.76 * brightness, 0.56 * brightness, 0.04),
                        color(1.0 * brightness, 0.88 * brightness, 0.18),
                        color(1.0, 0.96, 0.58),
                        color(0.68 * brightness, 0.48 * brightness, 0.04)
                    ] as CFArray,
                    locations: [0.0, 0.40, 0.65, 1.0]
                )!
                ctx.drawLinearGradient(g, start: CGPoint(x: -62, y: 0), end: CGPoint(x: 14, y: 0), options: [])
                ctx.restoreGState()

                ctx.addPath(p)
                ctx.setStrokeColor(color(0.36, 0.24, 0.04, 0.85))
                ctx.setLineWidth(3)
                ctx.strokePath()

                // Brown bottom tip
                ctx.setFillColor(color(0.28, 0.18, 0.07))
                ctx.fillEllipse(in: CGRect(x: -52, y: -86, width: 14, height: 11))

                ctx.restoreGState()
            }

            // Back bananas
            banana(x: 120, y: 126, angle: -0.22, scaleX: -1.0, brightness: 0.90)
            banana(x: 112, y: 126, angle: 0.08, brightness: 0.94)
            // Front bananas
            banana(x: 138, y: 124, angle: -0.10, scaleX: -1.0, brightness: 1.0)
            banana(x: 128, y: 124, angle: 0.26, brightness: 1.0)

            // Green-brown stem crown
            ctx.saveGState()
            let stem = CGMutablePath()
            stem.move(to: CGPoint(x: 106, y: 194))
            stem.addCurve(to: CGPoint(x: 118, y: 234), control1: CGPoint(x: 110, y: 214), control2: CGPoint(x: 114, y: 226))
            stem.addLine(to: CGPoint(x: 138, y: 232))
            stem.addCurve(to: CGPoint(x: 150, y: 194), control1: CGPoint(x: 136, y: 216), control2: CGPoint(x: 144, y: 204))
            stem.closeSubpath()
            ctx.addPath(stem)
            ctx.clip()
            let stemGrad = CGGradient(
                colorsSpace: cs,
                colors: [color(0.26, 0.44, 0.10), color(0.46, 0.72, 0.18), color(0.30, 0.34, 0.08)] as CFArray,
                locations: [0.0, 0.45, 1.0]
            )!
            ctx.drawLinearGradient(stemGrad, start: CGPoint(x: 104, y: 214), end: CGPoint(x: 152, y: 214), options: [])
            ctx.restoreGState()
            ctx.addPath(stem)
            ctx.setStrokeColor(color(0.16, 0.26, 0.06, 0.85))
            ctx.setLineWidth(2.5)
            ctx.strokePath()
        }
    }
}
