// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NetTools",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "NetTools",
            path: "Sources/NetTools"
        ),
    ]
)
