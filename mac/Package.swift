// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BoomzAim",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "BoomzAim", path: "Sources/BoomzAim")
    ]
)
