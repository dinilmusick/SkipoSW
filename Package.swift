// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SkipoSW",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "SkipoSW",
            targets: ["SkipoSW"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/dinilmusick/GutSW.git", branch: "main"),
        .package(url: "https://github.com/dinilmusick/KrnlSW.git", branch: "main"),
        .package(url: "https://github.com/dinilmusick/FrnlSW.git", branch: "main"),
        .package(url: "https://github.com/dinilmusick/KloksSW.git", branch: "main"),
        .package(url: "https://github.com/dinilmusick/FloksSW.git", branch: "main")
    ],
    targets: [
        .target(
            name: "SkipoSW",
            dependencies: ["GutSW", "KrnlSW", "FrnlSW", "KloksSW", "FloksSW"]
        ),
        .testTarget(
            name: "SkipoSWTests",
            dependencies: ["SkipoSW", "GutSW", "KrnlSW", "FrnlSW", "KloksSW", "FloksSW"]
        )
    ]
)
