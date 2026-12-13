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
    targets: [
        .target(
            name: "SkipoSW"
        ),
        .testTarget(
            name: "SkipoSWTests",
            dependencies: ["SkipoSW"]
        )
    ]
)
