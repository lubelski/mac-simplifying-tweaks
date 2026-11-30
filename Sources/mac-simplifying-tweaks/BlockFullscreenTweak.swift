import AppKit
import MacSimplifyingTweaksCore

/// Stops windows from going full screen. macOS has no setting for this, so it works in three
/// layers:
///
/// 1. A click on a window's green full screen button zooms the window instead
///    (`FullscreenEventTap`).
/// 2. The full screen shortcuts, Control-Command-F and Globe-F, do nothing
///    (`FullscreenEventTap`).
/// 3. A window that goes full screen another way, such as from the View menu or a button in a
///    web page, is brought back out (`FullscreenBackstop`).
///
/// The rules for each layer are in `FullscreenEventFilter` and `FullscreenRestorePolicy`.
@MainActor
final class BlockFullscreenTweak: Tweak {
    static let info = TweakInfo(
        id: "block-fullscreen",
        name: "Block full screen",
        summary: "Stops windows from filling the whole screen by accident.",
        needsAccessibility: true)

    private let context: TweakContext
    private var tap: FullscreenEventTap?
    private var backstop: FullscreenBackstop?

    init(context: TweakContext) {
        self.context = context
    }

    func start() {
        let record = context.record
        let tap = FullscreenEventTap { blocked in
            switch blocked {
            case .click(let pid):
                record("Zoomed a window in \(AX.appName(pid)) in place of full screen.")
            case .shortcut:
                let name = NSWorkspace.shared.frontmostApplication?.localizedName ?? "an app"
                record("Blocked the full screen shortcut in \(name).")
            }
        }
        if tap.start() {
            self.tap = tap
        } else {
            record("Could not watch clicks and keys. Accessibility access may have been turned off.")
        }
        let backstop = FullscreenBackstop { pid, outcome in
            switch outcome {
            case .restored:
                record("Brought \(AX.appName(pid)) back out of full screen.")
            case .wouldNotLeave:
                record("Could not bring \(AX.appName(pid)) back out of full screen.")
            }
        }
        backstop.start()
        self.backstop = backstop
    }

    func stop() {
        tap?.stop()
        tap = nil
        backstop?.stop()
        backstop = nil
    }
}
