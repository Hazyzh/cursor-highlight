// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CursorHighlight",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "CursorHighlight", targets: ["CursorHighlight"])],
    targets: [
        .target(name: "HighlightCore"),
        .executableTarget(name: "CursorHighlight", dependencies: ["HighlightCore"]),
        .testTarget(name: "HighlightCoreTests", dependencies: ["HighlightCore"])
    ]
)
