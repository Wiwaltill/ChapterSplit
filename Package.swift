// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChapterSplit", platforms: [.macOS(.v14)],
    products: [
        .library(name: "ChapterSplitCore", targets: ["ChapterSplitCore"]),
        .executable(name: "ChapterSplit", targets: ["ChapterSplitApp"]),
    ],
    targets: [
        .target(name: "ChapterSplitCore"),
        .executableTarget(name: "ChapterSplitApp", dependencies: ["ChapterSplitCore"]),
        .testTarget(
            name: "ChapterSplitCoreTests", dependencies: ["ChapterSplitCore"],
            resources: [.copy("Fixtures/concert.txt"), .copy("Fixtures/metadata.json")]),
    ], swiftLanguageModes: [.v5])
