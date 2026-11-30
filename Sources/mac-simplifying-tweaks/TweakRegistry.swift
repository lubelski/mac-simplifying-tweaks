import MacSimplifyingTweaksCore

/// Every tweak the app has, in the order the menu and Settings list them.
///
/// To add a tweak, write a type that conforms to `Tweak` in a file of its own and add one
/// line here.
enum TweakRegistry {
    @MainActor static let all: [any Tweak.Type] = [
        BlockFullscreenTweak.self,
    ]

    /// The live tweaks, which act on the Mac once started.
    @MainActor
    static func makeAll(context: TweakContext) -> [any Tweak] {
        all.map { $0.init(context: context) }
    }
}
