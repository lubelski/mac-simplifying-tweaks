import AppKit
import SimplerMacCore

/// A simplification that works by changing macOS settings, described by a
/// `PreferenceChangeSpec`. The rules are in `PreferenceChanger`. This class does the system
/// side: it writes through `CFPreferences`, restarts the Dock when the spec needs it, and
/// checks the settings on a timer while the switch is on.
///
/// Quitting stops the timer and leaves the settings as they are, so a relaunch or an update
/// does not restart the Dock. Only turning the switch off puts them back.
///
/// Each one is a subclass that names its spec, so it is still one type in the registry.
@MainActor
class PreferenceSimplification: Simplification {
    /// The spec this simplification follows. Every subclass overrides it.
    class var spec: PreferenceChangeSpec { fatalError("A PreferenceSimplification names its spec.") }
    static var info: SimplificationInfo { spec.info }

    private let context: SimplificationContext
    private let changer: PreferenceChanger
    private var timer: Timer?

    required init(context: SimplificationContext) {
        self.context = context
        changer = PreferenceChanger(spec: Self.spec, store: SystemPreferenceStore.shared, defaults: .standard)
    }

    private var spec: PreferenceChangeSpec { changer.spec }

    func start() {
        switch changer.turnOn() {
        case .applied(let changed):
            if changed { settingsChanged() }
        case .resumed(let outcome):
            guard handle(outcome) else { return }
        case .refused(let keys):
            context.record("Could not turn on “\(spec.info.name)”: a setting holds something unexpected (\(keys.map(\.description).joined(separator: ", "))).")
            handBack()
            return
        }
        let timer = Timer(timeInterval: spec.checkInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = spec.checkInterval / 4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func switchedOff() {
        if changer.turnOff() { settingsChanged() }
    }

    private func check() {
        handle(changer.check())
    }

    /// Acts on a check. Returns false when the switch is being turned off.
    @discardableResult
    private func handle(_ outcome: PreferenceChanger.CheckOutcome) -> Bool {
        switch outcome {
        case .holds:
            return true
        case .putBack:
            context.record(spec.putBackNote)
            settingsChanged()
            return true
        case .changedElsewhere:
            context.record("“\(spec.info.name)” was changed outside Simpler Mac, so its switch is now off.")
            handBack()
            return false
        }
    }

    /// Turns the switch off, which puts back the settings nobody else changed. Not from inside
    /// `start()`, which the controller is in the middle of.
    private func handBack() {
        stop()
        let id = spec.info.id
        let switchOff = context.switchOff
        DispatchQueue.main.async {
            MainActor.assumeIsolated { switchOff(id) }
        }
    }

    private func settingsChanged() {
        if spec.restartsDock { DockRestarter.shared.restartSoon() }
    }
}

/// Click the desktop picture, and the windows stay put.
final class DesktopClickKeepsWindowsSimplification: PreferenceSimplification {
    override class var spec: PreferenceChangeSpec { .desktopClickKeepsWindows }
}

/// Stage Manager stays off, and is put back off if something turns it on.
final class KeepStageManagerOffSimplification: PreferenceSimplification {
    override class var spec: PreferenceChangeSpec { .keepStageManagerOff }
}

/// The Dock's contents, size and position are locked.
final class KeepDockAsItIsSimplification: PreferenceSimplification {
    override class var spec: PreferenceChangeSpec { .keepDockAsItIs }
}

/// The four screen corners do nothing.
final class TurnOffScreenCornersSimplification: PreferenceSimplification {
    override class var spec: PreferenceChangeSpec { .turnOffScreenCorners }
}

/// "Ask Siri" no longer heads every right-click menu.
final class HideAskSiriSimplification: PreferenceSimplification {
    override class var spec: PreferenceChangeSpec { .hideAskSiri }
}

/// Other apps' preferences through `CFPreferences`, for the current user on any host, which
/// is where `defaults` and System Settings keep them. The app is not sandboxed, so it may
/// write another app's domain. Each read synchronizes first, so it sees a change another
/// process made. `PreferenceKey.globalDomain` is the global domain, `kCFPreferencesAnyApplication`.
@MainActor
final class SystemPreferenceStore: PreferenceStore {
    static let shared = SystemPreferenceStore()

    private func domain(_ key: PreferenceKey) -> CFString {
        key.domain == PreferenceKey.globalDomain ? kCFPreferencesAnyApplication : key.domain as CFString
    }

    func read(_ key: PreferenceKey) -> PreferenceRead {
        let domain = domain(key)
        CFPreferencesAppSynchronize(domain)
        guard let value = CFPreferencesCopyAppValue(key.key as CFString, domain) else { return .missing }
        guard let read = PreferenceValue(propertyList: value) else { return .unreadable }
        return .value(read)
    }

    func write(_ value: PreferenceValue?, for key: PreferenceKey) {
        let domain = domain(key)
        CFPreferencesSetAppValue(key.key as CFString, value?.propertyList as CFPropertyList?, domain)
        CFPreferencesAppSynchronize(domain)
    }
}

/// Restarts the Dock so it reads its settings again, which it does only when it starts. Two
/// requests close together, such as two Dock simplifications at launch, restart it once.
@MainActor
final class DockRestarter {
    static let shared = DockRestarter()
    private var pending = false

    func restartSoon() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            MainActor.assumeIsolated {
                self.pending = false
                self.restartNow()
            }
        }
    }

    private func restartNow() {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/killall")
        process.arguments = ["Dock"]
        try? process.run()
    }
}
