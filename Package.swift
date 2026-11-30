// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "mac-simplifying-tweaks",
    platforms: [.macOS(.v27)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        // The tweak model, the switches and their storage, and every rule a tweak follows,
        // such as which clicks and keys the fullscreen tweak blocks. No UI and no system
        // calls, so all of it is tested without a screen.
        .target(name: "MacSimplifyingTweaksCore"),
        // The app: the menu bar panel, Settings, the updater, and each tweak's system side
        // (event taps and Accessibility calls).
        .executableTarget(
            name: "mac-simplifying-tweaks",
            dependencies: ["MacSimplifyingTweaksCore", .product(name: "Sparkle", package: "Sparkle")]
        ),
        .testTarget(name: "MacSimplifyingTweaksCoreTests", dependencies: ["MacSimplifyingTweaksCore"]),
    ]
)
