// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "aswitch",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "audioswitcher", path: "Sources"),
        .testTarget(name: "AudioSwitcherTests", path: "Tests")
    ]
)
