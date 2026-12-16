// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PulseStackCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "PulseStackCore", targets: ["PulseStackCore"])],
    targets: [
        .target(name: "PulseStackCore"),
        .testTarget(name: "PulseStackCoreTests", dependencies: ["PulseStackCore"]),
    ]
)
