// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WindowGlow",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "WindowGlow", targets: ["WindowGlow"])
    ],
    targets: [
        .executableTarget(
            name: "WindowGlow",
            path: "Sources/WindowGlow"
        )
    ]
)
