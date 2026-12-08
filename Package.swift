// swift-tools-version:5.9
// Lets the pure game logic (Wanderkin/Core) build and test without the iOS app,
// e.g. `swift test` on the cloud Mac. The app itself is built from project.yml.
import PackageDescription

let package = Package(
    name: "WanderkinCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "WanderkinCore", targets: ["WanderkinCore"])],
    targets: [
        .target(name: "WanderkinCore", path: "Wanderkin/Core"),
        .testTarget(name: "WanderkinCoreTests", dependencies: ["WanderkinCore"], path: "Tests/WanderkinCoreTests"),
    ]
)
