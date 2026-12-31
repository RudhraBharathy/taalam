// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Taalam",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Taalam", resources: [.process("Art")]),
        .testTarget(name: "TaalamTests", dependencies: ["Taalam"])
    ]
)
