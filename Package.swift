// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Taalam",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Taalam"),
        .testTarget(name: "TaalamTests", dependencies: ["Taalam"])
    ]
)
