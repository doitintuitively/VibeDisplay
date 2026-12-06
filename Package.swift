// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VibeDisplay",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "VibeDisplay", targets: ["VibeDisplay"]),
        .executable(name: "vibedisplayctl", targets: ["vibedisplayctl"])
    ],
    targets: [
        .target(
            name: "CVirtualDisplay",
            path: "Sources/CVirtualDisplay",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Foundation")
            ]
        ),
        .target(
            name: "VibeDisplayCore",
            path: "Sources/VibeDisplayCore"
        ),
        .executableTarget(
            name: "VibeDisplay",
            dependencies: ["CVirtualDisplay", "VibeDisplayCore"],
            path: "Sources/VibeDisplay",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Foundation"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "vibedisplayctl",
            dependencies: ["VibeDisplayCore"],
            path: "Sources/vibedisplayctl",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
