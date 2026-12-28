// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FitCore",
    platforms: [.iOS("26.0"), .macOS(.v14)],
    products: [.library(name: "FitCore", targets: ["FitCore"])],
    targets: [
        .target(name: "FitCore"),
        .testTarget(name: "FitCoreTests", dependencies: ["FitCore"]),
    ]
)
