import Foundation
import Observation

/// Whether this app may use the Accessibility API, and the way to ask for it.
@MainActor
public protocol AccessibilityPermission: AnyObject {
    /// Whether access is allowed now. Cheap, so it can be read every second or two.
    func isTrusted() -> Bool
    /// Asks the system to show its request for access. Only ever called from a button the
    /// person presses, never at launch.
    func request()
}

/// Holds the tweaks, their switches, and the Accessibility state, and starts and stops each
/// tweak so that exactly the ones whose status is `.on` are running.
///
/// A switch is on unless the person turned it off, so every tweak starts working as soon as
/// access is allowed. The switches persist in `UserDefaults` under `TweakEnabled.<id>`.
@MainActor
@Observable
public final class TweakController {
    public let tweaks: [any Tweak]
    /// Whether Accessibility access is allowed, as of the last `refreshPermission()`.
    public private(set) var isTrusted: Bool
    /// Whether the person has pressed the button that asks for access, this run.
    public private(set) var hasRequestedPermission = false
    private var enabled: [String: Bool]
    @ObservationIgnored private var running: Set<String> = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let permission: AccessibilityPermission

    public static func enabledKey(for id: String) -> String { "TweakEnabled.\(id)" }

    public init(tweaks: [any Tweak], permission: AccessibilityPermission, defaults: UserDefaults = .standard) {
        self.tweaks = tweaks
        self.permission = permission
        self.defaults = defaults
        isTrusted = permission.isTrusted()
        var enabled: [String: Bool] = [:]
        for tweak in tweaks {
            enabled[tweak.info.id] = defaults.object(forKey: Self.enabledKey(for: tweak.info.id)) as? Bool ?? true
        }
        self.enabled = enabled
    }

    /// The tweaks' names and sentences, in the order they are listed.
    public var infos: [TweakInfo] { tweaks.map(\.info) }

    /// Whether any tweak waits for Accessibility access. The menu says so when it does.
    public var needsPermission: Bool {
        infos.contains { status(of: $0.id) == .waitingForPermission }
    }

    public func isEnabled(_ id: String) -> Bool { enabled[id] ?? true }

    public func status(of id: String) -> TweakStatus {
        guard let tweak = tweaks.first(where: { $0.info.id == id }) else { return .off }
        return TweakStatus.of(isEnabled: isEnabled(id), needsAccessibility: tweak.info.needsAccessibility, isTrusted: isTrusted)
    }

    /// Flips a tweak's switch, saves it, and starts or stops the tweak to match.
    public func setEnabled(_ id: String, _ on: Bool) {
        guard tweaks.contains(where: { $0.info.id == id }) else { return }
        enabled[id] = on
        defaults.set(on, forKey: Self.enabledKey(for: id))
        apply()
    }

    /// Reads the Accessibility state again and starts or stops tweaks to match. The app calls
    /// this at launch and on a timer, since the system sends no notice when access changes.
    public func refreshPermission() {
        let now = permission.isTrusted()
        if now != isTrusted { isTrusted = now }
        apply()
    }

    /// Shows the system's request for access. For the button in the menu and in Settings.
    public func requestPermission() {
        hasRequestedPermission = true
        permission.request()
        refreshPermission()
    }

    /// Stops every running tweak, for quitting.
    public func stopAll() {
        for tweak in tweaks where running.contains(tweak.info.id) {
            tweak.stop()
        }
        running.removeAll()
    }

    /// Starts each tweak that should run and is not running, and stops each that runs and
    /// should not.
    private func apply() {
        for tweak in tweaks {
            let id = tweak.info.id
            let shouldRun = status(of: id).runs
            if shouldRun, !running.contains(id) {
                running.insert(id)
                tweak.start()
            } else if !shouldRun, running.contains(id) {
                running.remove(id)
                tweak.stop()
            }
        }
    }

    /// The ids of the tweaks running now, for tests and Settings, Debugging.
    public var runningIDs: Set<String> { running }
}
