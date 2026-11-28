// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RemoDeckCore",
    platforms: [.macOS(.v13)],
    products: [.library(name: "RemoDeckCore", targets: ["RemoDeckCore"])],
    targets: [
        .target(name: "RemoDeckCore"),
        .executableTarget(name: "rdclient", dependencies: ["RemoDeckCore"]),
        .executableTarget(name: "gen-vectors", dependencies: ["RemoDeckCore"]),
        .testTarget(name: "RemoDeckCoreTests", dependencies: ["RemoDeckCore"]),
    ]
)
