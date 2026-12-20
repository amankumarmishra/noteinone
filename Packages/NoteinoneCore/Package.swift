// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NoteinoneCore",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "NoteinoneCore", targets: ["NoteinoneCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.12.1")
    ],
    targets: [
        .target(
            name: "NoteinoneCore",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift")]
        ),
        .testTarget(name: "NoteinoneCoreTests", dependencies: ["NoteinoneCore"])
    ]
)
