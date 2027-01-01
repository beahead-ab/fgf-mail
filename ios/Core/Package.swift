// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FGFCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "FGFCore", targets: ["FGFCore"])],
    targets: [
        .target(name: "FGFCore"),
        .testTarget(name: "FGFCoreTests", dependencies: ["FGFCore"]),
    ]
)
