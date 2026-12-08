// swift-tools-version: 5.9
import PackageDescription

var targets: [Target] = [
    .target(name: "PasteBoxCore"),
    .testTarget(name: "PasteBoxCoreTests", dependencies: ["PasteBoxCore"]),
]

// The AppKit app only builds on macOS; the core and its tests also build on Linux.
#if os(macOS)
targets.append(.executableTarget(name: "PasteBox", dependencies: ["PasteBoxCore"]))
#endif

let package = Package(
    name: "PasteBox",
    platforms: [.macOS(.v13)],
    targets: targets
)
