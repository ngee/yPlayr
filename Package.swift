// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "YMusic",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "YMusic", path: "Sources/YMusic")
    ]
)
