// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "CrazyPainter",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "CrazyPainterCore", targets: ["CrazyPainterCore"]),
        .executable(name: "CrazyPainterApp", targets: ["CrazyPainterApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.4.0"),
    ],
    targets: [
        .target(
            name: "CrazyPainterCore",
            dependencies: [.product(name: "BBCHighScores", package: "BBCGameKit")],
            path: "Sources/CrazyPainterCore"
        ),
        .executableTarget(
            name: "CrazyPainterApp",
            dependencies: [
                "CrazyPainterCore",
                .product(name: "BBCAppShell", package: "BBCGameKit"),
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
                .product(name: "BBCIconMask", package: "BBCGameKit"),
            ],
            path: "Sources/CrazyPainterApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SpriteKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .testTarget(
            name: "CrazyPainterCoreTests",
            dependencies: ["CrazyPainterCore"],
            path: "Tests/CrazyPainterCoreTests"
        )
    ]
)
