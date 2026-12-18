import AppKit
import CoreGraphics
import ImageIO
import SpriteKit
import UniformTypeIdentifiers

/// Original clean-room BBC Micro MODE 2 pixel-art sprites loaded from `assets/sprites/classic/*.png`
/// (with built-in 16x16 grids as fallback defaults and initial export source).
public final class ClassicSpriteAtlas {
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

    private static let classicManifest: [(filename: String, rows: [String])] = [
        ("monkey_front_0.png", monkeyGrid0),
        ("monkey_front_1.png", monkeyGrid1),
        ("monkey_left_0.png", monkeyGrid0),
        ("monkey_left_1.png", monkeyGrid1),
        ("monkey_right_0.png", monkeyGrid0),
        ("monkey_right_1.png", monkeyGrid1),
        ("monkey_climb_0.png", monkeyGrid0),
        ("monkey_climb_1.png", monkeyGrid1),
        ("tribesman_down_0.png", tribesmanGrid0),
        ("tribesman_down_1.png", tribesmanGrid1),
        ("tribesman_up_0.png", tribesmanGrid0),
        ("tribesman_up_1.png", tribesmanGrid1),
        ("tribesman_left_0.png", tribesmanGrid0),
        ("tribesman_left_1.png", tribesmanGrid1),
        ("tribesman_right_0.png", tribesmanGrid0),
        ("tribesman_right_1.png", tribesmanGrid1),
        ("roller_0.png", rollerGrid0),
        ("roller_1.png", rollerGrid1),
        ("roller_jump_0.png", recolor(rollerGrid0, map: ["Y": "C", "R": "C", "W": "W", "M": "C"])),
        ("roller_jump_1.png", recolor(rollerGrid1, map: ["Y": "C", "R": "C", "W": "W", "M": "C"])),
        ("teddy_0.png", teddyGrid0),
        ("teddy_1.png", teddyGrid1),
        ("teddy_vuln_0.png", recolor(teddyGrid0, map: ["C": "W", "W": "R", "B": "W"])),
        ("teddy_vuln_1.png", recolor(teddyGrid1, map: ["C": "R", "W": "W", "B": "R"])),
        ("bananas.png", bananasGrid)
    ]

    public init(style: String = "classic") {
        let frontImgs = [
            Self.loadCGImage(named: "monkey_front_0.png", style: style, fallback: Self.monkeyGrid0),
            Self.loadCGImage(named: "monkey_front_1.png", style: style, fallback: Self.monkeyGrid1)
        ]
        let leftImgs = [
            Self.loadCGImage(named: "monkey_left_0.png", style: style, fallback: Self.monkeyGrid0),
            Self.loadCGImage(named: "monkey_left_1.png", style: style, fallback: Self.monkeyGrid1)
        ]
        let rightImgs = [
            Self.loadCGImage(named: "monkey_right_0.png", style: style, fallback: Self.monkeyGrid0),
            Self.loadCGImage(named: "monkey_right_1.png", style: style, fallback: Self.monkeyGrid1)
        ]
        let climbImgs = [
            Self.loadCGImage(named: "monkey_climb_0.png", style: style, fallback: Self.monkeyGrid0),
            Self.loadCGImage(named: "monkey_climb_1.png", style: style, fallback: Self.monkeyGrid1)
        ]

        monkeyFront = frontImgs.map(Self.nearestTexture)
        monkeyLeft = leftImgs.map(Self.nearestTexture)
        monkeyRight = rightImgs.map(Self.nearestTexture)
        monkeyClimb = climbImgs.map(Self.nearestTexture)

        monkeyJumpFront = frontImgs.map { Self.nearestTexture(Self.recolorToCyanJump($0)) }
        monkeyJumpLeft = leftImgs.map { Self.nearestTexture(Self.recolorToCyanJump($0)) }
        monkeyJumpRight = rightImgs.map { Self.nearestTexture(Self.recolorToCyanJump($0)) }
        monkeyJumpClimb = climbImgs.map { Self.nearestTexture(Self.recolorToCyanJump($0)) }

        let tribesmanDownImgs = [
            Self.loadCGImage(named: "tribesman_down_0.png", style: style, fallback: Self.tribesmanGrid0),
            Self.loadCGImage(named: "tribesman_down_1.png", style: style, fallback: Self.tribesmanGrid1)
        ]
        let tribesmanUpImgs = [
            Self.loadCGImage(named: "tribesman_up_0.png", style: style, fallback: Self.tribesmanGrid0),
            Self.loadCGImage(named: "tribesman_up_1.png", style: style, fallback: Self.tribesmanGrid1)
        ]
        let tribesmanLeftImgs = [
            Self.loadCGImage(named: "tribesman_left_0.png", style: style, fallback: Self.tribesmanGrid0),
            Self.loadCGImage(named: "tribesman_left_1.png", style: style, fallback: Self.tribesmanGrid1)
        ]
        let tribesmanRightImgs = [
            Self.loadCGImage(named: "tribesman_right_0.png", style: style, fallback: Self.tribesmanGrid0),
            Self.loadCGImage(named: "tribesman_right_1.png", style: style, fallback: Self.tribesmanGrid1)
        ]

        tribesmanDown = tribesmanDownImgs.map(Self.nearestTexture)
        tribesmanUp = tribesmanUpImgs.map(Self.nearestTexture)
        tribesmanLeft = tribesmanLeftImgs.map(Self.nearestTexture)
        tribesmanRight = tribesmanRightImgs.map(Self.nearestTexture)

        tribesmanVulnDown = [
            Self.nearestTexture(Self.recolorToVulnerable(tribesmanDownImgs[0], flashWhite: true)),
            Self.nearestTexture(Self.recolorToVulnerable(tribesmanDownImgs[1], flashWhite: false))
        ]
        tribesmanVulnUp = [
            Self.nearestTexture(Self.recolorToVulnerable(tribesmanUpImgs[0], flashWhite: true)),
            Self.nearestTexture(Self.recolorToVulnerable(tribesmanUpImgs[1], flashWhite: false))
        ]
        tribesmanVulnLeft = [
            Self.nearestTexture(Self.recolorToVulnerable(tribesmanLeftImgs[0], flashWhite: true)),
            Self.nearestTexture(Self.recolorToVulnerable(tribesmanLeftImgs[1], flashWhite: false))
        ]
        tribesmanVulnRight = [
            Self.nearestTexture(Self.recolorToVulnerable(tribesmanRightImgs[0], flashWhite: true)),
            Self.nearestTexture(Self.recolorToVulnerable(tribesmanRightImgs[1], flashWhite: false))
        ]
        rollerWalk = [
            Self.loadTexture(named: "roller_0.png", style: style, fallback: Self.rollerGrid0),
            Self.loadTexture(named: "roller_1.png", style: style, fallback: Self.rollerGrid1)
        ]
        rollerJump = [
            Self.loadTexture(named: "roller_jump_0.png", style: style, fallback: Self.recolor(Self.rollerGrid0, map: ["Y": "C", "R": "C", "W": "W", "M": "C"])),
            Self.loadTexture(named: "roller_jump_1.png", style: style, fallback: Self.recolor(Self.rollerGrid1, map: ["Y": "C", "R": "C", "W": "W", "M": "C"]))
        ]
        teddyWalk = [
            Self.loadTexture(named: "teddy_0.png", style: style, fallback: Self.teddyGrid0),
            Self.loadTexture(named: "teddy_1.png", style: style, fallback: Self.teddyGrid1)
        ]
        teddyVulnerable = [
            Self.loadTexture(named: "teddy_vuln_0.png", style: style, fallback: Self.recolor(Self.teddyGrid0, map: ["C": "W", "W": "R", "B": "W"])),
            Self.loadTexture(named: "teddy_vuln_1.png", style: style, fallback: Self.recolor(Self.teddyGrid1, map: ["C": "R", "W": "W", "B": "R"]))
        ]
        bananas = Self.loadTexture(named: "bananas.png", style: style, fallback: Self.bananasGrid)
        lifeMonkey = monkeyFront[0]
        lifeRoller = rollerWalk[0]
    }

    private static func nearestTexture(_ image: CGImage) -> SKTexture {
        let tex = SKTexture(cgImage: image)
        tex.filteringMode = .nearest
        return tex
    }

    /// Derives a cyan/white BBC Jump invulnerability variant directly from any loaded sprite CGImage.
    public static func recolorToCyanJump(_ image: CGImage) -> CGImage {
        transformOpaquePixels(image) { r, g, b in
            if r < 64 && g < 64 && b < 64 {
                return (0, 0, 0)
            } else if r > 192 && g > 192 {
                return (255, 255, 255)
            } else {
                return (0, 255, 255)
            }
        }
    }

    /// Derives a flashing white/red BBC Power Mode vulnerable variant directly from any loaded sprite CGImage.
    public static func recolorToVulnerable(_ image: CGImage, flashWhite: Bool) -> CGImage {
        transformOpaquePixels(image) { r, g, b in
            if r < 64 && g < 64 && b < 64 {
                return (0, 0, 0)
            }
            let isAccent = (r > 192 && g > 192) // white or yellow accents (spear, eyes, teeth)
            if flashWhite {
                return isAccent ? (255, 0, 0) : (255, 255, 255)
            } else {
                return isAccent ? (255, 255, 255) : (255, 0, 0)
            }
        }
    }

    private static func transformOpaquePixels(
        _ image: CGImage,
        map: (UInt8, UInt8, UInt8) -> (UInt8, UInt8, UInt8)
    ) -> CGImage {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            return image
        }
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let a = pixels[offset + 3]
            if a < 128 {
                pixels[offset] = 0
                pixels[offset + 1] = 0
                pixels[offset + 2] = 0
                pixels[offset + 3] = 0
                continue
            }
            let (nr, ng, nb) = map(pixels[offset], pixels[offset + 1], pixels[offset + 2])
            pixels[offset] = nr
            pixels[offset + 1] = ng
            pixels[offset + 2] = nb
            pixels[offset + 3] = 255
        }

        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }

    public static func loadCGImage(named filename: String, style: String = "classic", fallback: [String]) -> CGImage {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("sprites/\(style)/\(filename)"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("assets/sprites/\(style)/\(filename)")
        ]
        for urlOpt in candidates {
            if let url = urlOpt,
               FileManager.default.fileExists(atPath: url.path),
               let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                return image
            }
        }
        return makeCGImage(from: fallback)
    }

    public static func exportClassicSprites(to directoryPath: String, overwrite: Bool = false) throws {
        let dirURL = URL(fileURLWithPath: directoryPath, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        for entry in classicManifest {
            let fileURL = dirURL.appendingPathComponent(entry.filename)
            if !overwrite && FileManager.default.fileExists(atPath: fileURL.path) {
                continue
            }
            let image = makeCGImage(from: entry.rows)
            guard let dest = CGImageDestinationCreateWithURL(fileURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                throw NSError(domain: "ClassicSpriteAtlas", code: 1)
            }
            CGImageDestinationAddImage(dest, image, nil)
            if !CGImageDestinationFinalize(dest) {
                throw NSError(domain: "ClassicSpriteAtlas", code: 2)
            }
        }
    }

    private static func loadTexture(named filename: String, style: String, fallback: [String]) -> SKTexture {
        let tex = SKTexture(cgImage: loadCGImage(named: filename, style: style, fallback: fallback))
        tex.filteringMode = .nearest
        return tex
    }

    public static func makeCGImage(from rows: [String]) -> CGImage {
        let height = rows.count
        let width = rows.first?.count ?? 16
        var pixels = [UInt8](repeating: 0, count: width * height * 4)

        for (y, row) in rows.enumerated() {
            for (x, ch) in row.prefix(width).enumerated() {
                let (r, g, b, a) = BBCPalette.rgbaBytes(for: ch)
                let offset = (y * width + x) * 4
                pixels[offset] = r
                pixels[offset + 1] = g
                pixels[offset + 2] = b
                pixels[offset + 3] = a
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }

    private static func texture(from rows: [String]) -> SKTexture {
        let tex = SKTexture(cgImage: makeCGImage(from: rows))
        tex.filteringMode = .nearest
        return tex
    }

    private static func recolor(_ rows: [String], map: [Character: Character]) -> [String] {
        rows.map { row in
            String(row.map { map[$0] ?? $0 })
        }
    }

    // MARK: - 16x16 Clean-Room Pixel Grids

    static let monkeyGrid0: [String] = [
        ".....GGGGGG.....",
        "....GGGGGGGG....",
        "..GGGGYYYYGGGG..",
        ".GGKGGYWKKWYGGK.",
        ".GG.GGYYYYYYGG..",
        "....GGYKKKKYGG..",
        ".....GGGGGGGG...",
        "...GGGGGGGGGGGG.",
        "..GGG.GGGGGG.GGG",
        ".GG...GGGGGG...G",
        ".....GGGGGGGG...",
        "....GGGG..GGGG..",
        "....GGG....GGG..",
        "...GGG......GGG.",
        "..YYY........YYY",
        "................"
    ]

    static let monkeyGrid1: [String] = [
        ".....GGGGGG.....",
        "....GGGGGGGG....",
        "..GGGGYYYYGGGG..",
        ".GGKGGYWKKWYGGK.",
        ".GG.GGYYYYYYGG..",
        "....GGYKKKKYGG..",
        ".....GGGGGGGG...",
        "..GGGGGGGGGGGG..",
        ".GGG..GGGGGG.GGG",
        ".G....GGGGGG..GG",
        ".....GGGGGGGG...",
        "....GGGG..GGGG..",
        "...GGG......GGG.",
        "...YYY......YYY.",
        "................",
        "................"
    ]

    static let tribesmanGrid0: [String] = [
        "....W..YY..W....",
        "...WW.YYYY.WW...",
        "....RRRRRRRR....",
        "...RRRRRRRRRR...",
        "...RRWWRRWWRR...",
        "...RRKWRRKWWR...",
        "....RRRRRRRR....",
        "..Y..RRRRRR..Y..",
        ".YY.RRRRRRRR.YY.",
        ".Y..RRYYYYRR..Y.",
        "....RRRRRRRR....",
        "....RRR..RRR....",
        "...RRR....RRR...",
        "...RR......RR...",
        "..WWW......WWW..",
        "................"
    ]

    static let tribesmanGrid1: [String] = [
        ".....W.YY.W.....",
        "....WWYYYYWW....",
        "....RRRRRRRR....",
        "...RRRRRRRRRR...",
        "...RRWWRRWWRR...",
        "...RRKWWRRKWR...",
        "....RRRRRRRR....",
        ".Y...RRRRRR...Y.",
        ".YY.RRRRRRRR.YY.",
        "..Y.RRYYYYRR.Y..",
        "....RRRRRRRR....",
        "....RRR..RRR....",
        "....RRR..RRR....",
        "...WW......WW...",
        "................",
        "................"
    ]

    static let rollerGrid0: [String] = [
        "..YYYYYYYYYYYY..",
        ".YWWWWWWWWWWWWY.",
        ".YYYYYYYYYYYYYY.",
        ".YYYYMMYYYYMMYY.",
        ".YYYYYYYYYYYYYY.",
        "..YYYYYYYYYYYY..",
        ".......WW.......",
        "......WWWW......",
        ".......WW.......",
        ".......RR.......",
        "......RRRR......",
        "......RRRR......",
        "......RRRR......",
        "......RRRR......",
        ".......RR.......",
        "................"
    ]

    static let rollerGrid1: [String] = [
        "..YYYYYYYYYYYY..",
        ".YYYYMMYYYYMMYY.",
        ".YWWWWWWWWWWWWY.",
        ".YYYYYYYYYYYYYY.",
        ".YYYYYYYYYYYYYY.",
        "..YYYYYYYYYYYY..",
        ".......WW.......",
        "......WWWW......",
        ".......WW.......",
        ".......RR.......",
        "......RRRR......",
        "......RRRR......",
        "......RRRR......",
        "......RRRR......",
        ".......RR.......",
        "................"
    ]

    static let teddyGrid0: [String] = [
        "..CCC......CCC..",
        ".CCWCC....CCWCC.",
        ".CCCCCCCCCCCCCC.",
        "..CCCKCCCCKCCC..",
        "..CCCCWWWWCCCC..",
        "...CCCWKKWCCC...",
        "....CCCCCCCC....",
        "..CCCCCCCCCCCC..",
        ".CCCCWWWWWWCCCC.",
        ".CC..WWWWWW..CC.",
        ".....CCCCCC.....",
        "....CCCCCCCC....",
        "...CCCC..CCCC...",
        "..CCCC....CCCC..",
        "..WWW......WWW..",
        "................"
    ]

    static let teddyGrid1: [String] = [
        "..CCC......CCC..",
        ".CCWCC....CCWCC.",
        ".CCCCCCCCCCCCCC.",
        "..CCCKCCCCKCCC..",
        "..CCCCWWWWCCCC..",
        "...CCCWKKWCCC...",
        "....CCCCCCCC....",
        "..CCCCCCCCCCCC..",
        ".CCCCWWWWWWCCCC.",
        "..CC.WWWWWW.CC..",
        ".....CCCCCC.....",
        "....CCCCCCCC....",
        "....CCC..CCC....",
        "...WWW....WWW...",
        "................",
        "................"
    ]

    static let bananasGrid: [String] = [
        ".......GG.......",
        "......GGG.......",
        ".....GGGG.......",
        "....YY.YY.YY....",
        "...YYY.YY.YYY...",
        "..YYYY.YY..YYY..",
        "..YYY..YYY..YY..",
        ".YYYY..YYY..YYY.",
        ".YYY...YYY..YYY.",
        ".YYY...YYY..YYY.",
        "..YYY..YYYY.YY..",
        "..YYYY..YYYYYY..",
        "...YYYY..YYYY...",
        "....YYYYYYYY....",
        ".....YYYYYY.....",
        "................"
    ]
}
