import BBCIconMask
import CoreGraphics
import Foundation

/// Renders a full-bleed 1024x1024 macOS squircle app icon for Crazy Painter
/// using `BBCIconMask` and the Hi-Res Monkey hero sprite over a glossy painted rail grid.
public enum AppIconGenerator {
    public static func writePNG(to path: String) throws {
        let monkeyImage = loadHeroMonkey()

        let ok = BBCIconMask.render(
            to: URL(fileURLWithPath: path),
            backgroundColor: CGColor(srgbRed: 0.05, green: 0.11, blue: 0.16, alpha: 1.0),
            rimColor: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.22),
            rimWidth: 3.0
        ) { ctx, rect in
            let cs = CGColorSpaceCreateDeviceRGB()

            // 1. Full-bleed twilight-emerald to deep-indigo studio backdrop gradient
            let bgGrad = CGGradient(
                colorsSpace: cs,
                colors: [
                    CGColor(srgbRed: 0.04, green: 0.16, blue: 0.18, alpha: 1.0),
                    CGColor(srgbRed: 0.06, green: 0.10, blue: 0.24, alpha: 1.0),
                    CGColor(srgbRed: 0.08, green: 0.05, blue: 0.18, alpha: 1.0)
                ] as CFArray,
                locations: [0.0, 0.52, 1.0]
            )!
            ctx.drawLinearGradient(
                bgGrad,
                start: CGPoint(x: rect.minX, y: rect.maxY),
                end: CGPoint(x: rect.maxX, y: rect.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )

            // 2. Full-bleed painted tile grid (2x2 spanning seamlessly past squircle corners)
            let midX = rect.midX
            let midY = rect.midY
            let pad: CGFloat = 24
            let topLeft = CGRect(x: rect.minX - pad, y: midY, width: (midX - rect.minX) + pad, height: (rect.maxY - midY) + pad)
            let topRight = CGRect(x: midX, y: midY, width: (rect.maxX - midX) + pad, height: (rect.maxY - midY) + pad)
            let botLeft = CGRect(x: rect.minX - pad, y: rect.minY - pad, width: (midX - rect.minX) + pad, height: (midY - rect.minY) + pad)
            let botRight = CGRect(x: midX, y: rect.minY - pad, width: (rect.maxX - midX) + pad, height: (midY - rect.minY) + pad)

            // Recessed dark slate for unpainted cells
            ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.07, blue: 0.12, alpha: 0.45))
            ctx.fill(topRight)
            ctx.fill(botLeft)

            // Top-left cell: glossy sapphire-cobalt painted tile
            drawGlossyTile(
                in: topLeft,
                topColor: CGColor(srgbRed: 0.18, green: 0.52, blue: 0.98, alpha: 0.94),
                bottomColor: CGColor(srgbRed: 0.05, green: 0.18, blue: 0.62, alpha: 0.96),
                in: ctx, cs: cs
            )

            // Bottom-right cell: glossy ruby-crimson painted tile
            drawGlossyTile(
                in: botRight,
                topColor: CGColor(srgbRed: 0.96, green: 0.24, blue: 0.36, alpha: 0.94),
                bottomColor: CGColor(srgbRed: 0.54, green: 0.04, blue: 0.16, alpha: 0.96),
                in: ctx, cs: cs
            )

            // 3. Glowing rails across the whole squircle (cyan unpainted, neon-magenta painted)
            let drawGlowRail: (CGPoint, CGPoint, CGColor, CGColor, CGFloat) -> Void = { a, b, glow, core, width in
                ctx.saveGState()
                ctx.setLineCap(.round)
                ctx.setStrokeColor(glow)
                ctx.setLineWidth(width + 18)
                ctx.move(to: a)
                ctx.addLine(to: b)
                ctx.strokePath()
                ctx.setStrokeColor(core)
                ctx.setLineWidth(width)
                ctx.move(to: a)
                ctx.addLine(to: b)
                ctx.strokePath()
                ctx.restoreGState()
            }

            let cyanGlow = CGColor(srgbRed: 0.0, green: 0.92, blue: 1.0, alpha: 0.28)
            let cyanCore = CGColor(srgbRed: 0.18, green: 0.96, blue: 1.0, alpha: 0.95)
            let magGlow = CGColor(srgbRed: 1.0, green: 0.12, blue: 0.80, alpha: 0.38)
            let magCore = CGColor(srgbRed: 1.0, green: 0.32, blue: 0.88, alpha: 1.0)

            // Unpainted cyan horizontal & vertical cross
            drawGlowRail(CGPoint(x: rect.minX, y: midY), CGPoint(x: rect.maxX, y: midY), cyanGlow, cyanCore, 18)
            drawGlowRail(CGPoint(x: midX, y: rect.minY), CGPoint(x: midX, y: rect.maxY), cyanGlow, cyanCore, 18)

            // Painted neon-magenta rails bordering the top-left & bottom-right painted cells
            drawGlowRail(CGPoint(x: rect.minX, y: midY), CGPoint(x: midX, y: midY), magGlow, magCore, 22)
            drawGlowRail(CGPoint(x: midX, y: midY), CGPoint(x: midX, y: rect.maxY), magGlow, magCore, 22)
            drawGlowRail(CGPoint(x: midX, y: midY), CGPoint(x: rect.maxX, y: midY), magGlow, magCore, 22)
            drawGlowRail(CGPoint(x: midX, y: rect.minY), CGPoint(x: midX, y: midY), magGlow, magCore, 22)

            // Sparkling pearl-cyan beads along unpainted rails
            let beadPoints: [CGPoint] = [
                CGPoint(x: rect.minX + 120, y: midY),
                CGPoint(x: rect.maxX - 120, y: midY),
                CGPoint(x: midX, y: rect.minY + 120),
                CGPoint(x: midX, y: rect.maxY - 120)
            ]
            for bp in beadPoints {
                let r: CGFloat = 20
                ctx.setFillColor(CGColor(srgbRed: 0.0, green: 0.90, blue: 1.0, alpha: 0.35))
                ctx.fillEllipse(in: CGRect(x: bp.x - r * 1.4, y: bp.y - r * 1.4, width: r * 2.8, height: r * 2.8))
                ctx.setFillColor(CGColor(srgbRed: 0.85, green: 1.0, blue: 1.0, alpha: 1.0))
                ctx.fillEllipse(in: CGRect(x: bp.x - r * 0.72, y: bp.y - r * 0.72, width: r * 1.44, height: r * 1.44))
            }

            // 4. Warm golden spotlight halo behind the hero Monkey
            let spot = CGGradient(
                colorsSpace: cs,
                colors: [
                    CGColor(srgbRed: 1.0, green: 0.84, blue: 0.35, alpha: 0.42),
                    CGColor(srgbRed: 1.0, green: 0.65, blue: 0.20, alpha: 0.14),
                    CGColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.0)
                ] as CFArray,
                locations: [0.0, 0.55, 1.0]
            )!
            ctx.drawRadialGradient(
                spot,
                startCenter: CGPoint(x: midX, y: midY + 10), startRadius: 10,
                endCenter: CGPoint(x: midX, y: midY + 10), endRadius: 340,
                options: []
            )

            // 5. Hero Monkey sprite (large, crisp, aspect-preserving with soft drop shadow)
            let targetH: CGFloat = 570
            let aspect = CGFloat(monkeyImage.width) / max(1, CGFloat(monkeyImage.height))
            let drawW = targetH * aspect
            let drawRect = CGRect(
                x: midX - drawW * 0.5,
                y: midY - targetH * 0.5 - 12,
                width: drawW,
                height: targetH
            )
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: -18),
                blur: 32,
                color: CGColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.65)
            )
            ctx.interpolationQuality = .high
            ctx.draw(monkeyImage, in: drawRect)
            ctx.restoreGState()
        }
        if !ok {
            throw NSError(domain: "AppIconGenerator", code: 1, userInfo: [NSLocalizedDescriptionKey: "BBCIconMask.render failed"])
        }
    }

    private static func drawGlossyTile(
        in rect: CGRect,
        topColor: CGColor,
        bottomColor: CGColor,
        in ctx: CGContext,
        cs: CGColorSpace
    ) {
        let path = CGPath(rect: rect, transform: nil)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let grad = CGGradient(colorsSpace: cs, colors: [topColor, bottomColor] as CFArray, locations: [0.0, 1.0])!
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY),
            options: []
        )
        // Diagonal glossy sheen
        let sheen = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.24),
                CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0)
            ] as CFArray,
            locations: [0.0, 1.0]
        )!
        ctx.drawLinearGradient(
            sheen,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
        ctx.restoreGState()
    }

    private static func loadHeroMonkey() -> CGImage {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("sprites/hires/monkey_front_0.png"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("assets/sprites/hires/monkey_front_0.png")
        ]
        for case let url? in candidates {
            if let img = BBCIconMask.loadImage(at: url) {
                return img
            }
        }
        return ClassicSpriteAtlas.loadCGImage(
            named: "monkey_front_1.png",
            style: "classic",
            fallback: ClassicSpriteAtlas.monkeyGrid1
        )
    }
}
