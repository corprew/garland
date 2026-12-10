// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Garland",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Garland", path: "Sources/Garland")
    ]
)
