// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "simpler-mac",
    platforms: [.macOS(.v27)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        // The simplification model, the switches and their storage, and every rule a
        // simplification follows, such as which clicks and keys Block full screen drops. No UI
        // and no system calls, so all of it is tested without a screen.
        .target(name: "SimplerMacCore"),
        // The app: the menu bar panel, Settings, the updater, and each simplification's system
        // side (event taps and Accessibility calls).
        .executableTarget(
            name: "simpler-mac",
            dependencies: ["SimplerMacCore", .product(name: "Sparkle", package: "Sparkle")]
        ),
        .testTarget(name: "SimplerMacCoreTests", dependencies: ["SimplerMacCore"]),
    ]
)
