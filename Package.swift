// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "ForceMiddleClick",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "ForceMiddleClickCore"),
        .executableTarget(name: "ForceMiddleClick", dependencies: ["ForceMiddleClickCore"]),
        .testTarget(name: "ForceMiddleClickCoreTests", dependencies: ["ForceMiddleClickCore"]),
    ]
)
