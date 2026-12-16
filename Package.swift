// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "myShot",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "myshot", targets: ["MyShotApp"])
    ],
    targets: [
        .executableTarget(
            name: "MyShotApp",
            path: "Sources/MyShotApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AVKit"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreImage"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Carbon"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("Vision"),
                .linkedFramework("AppIntents")
            ]
        ),
        .testTarget(
            name: "MyShotAppTests",
            dependencies: ["MyShotApp"],
            path: "Tests/MyShotAppTests"
        )
    ]
)
