// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ThockBar",
    platforms: [.macOS(.v26)],
    targets: [
        // Pure sound synthesis + switch recipes (testable, no UI).
        .target(name: "ThockCore"),
        // Menu bar app: key listening, audio playback, UI.
        .executableTarget(name: "ThockBar", dependencies: ["ThockCore"]),
        .testTarget(name: "ThockCoreTests", dependencies: ["ThockCore"]),
    ],
    swiftLanguageModes: [.v5]
)
