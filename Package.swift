// swift-tools-version:5.9
import PackageDescription

// The logic (AtodeyaroCore) also builds on Linux, so it can be tested without a Mac.
// The app itself needs SwiftUI and is only part of the package on macOS.
var products: [Product] = []
var targets: [Target] = [
    .target(
        name: "AtodeyaroCore",
        swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
    ),
    .testTarget(name: "AtodeyaroCoreTests", dependencies: ["AtodeyaroCore"]),
]

#if os(macOS)
products.append(.executable(name: "AtodeyaroMenuBar", targets: ["AtodeyaroMenuBar"]))
targets.append(.executableTarget(name: "AtodeyaroMenuBar", dependencies: ["AtodeyaroCore"]))
targets.append(.testTarget(name: "AtodeyaroMenuBarTests", dependencies: ["AtodeyaroMenuBar", "AtodeyaroCore"]))
#endif

let package = Package(
    name: "atodeyaro-menubar",
    platforms: [.macOS(.v14)],
    products: products,
    targets: targets
)
