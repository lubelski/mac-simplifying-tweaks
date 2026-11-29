import AppKit
import MacSimplifyingTweaksCore
import Observation

/// Everything the scenes share: the tweaks and their switches, the activity log, and the
/// updater.
@MainActor
@Observable
final class AppModel {
    let tweaks: TweakController
    let log: ActivityLog
    let updater: AppUpdater
    @ObservationIgnored private var permissionTimer: Timer?

    init(tweaks: TweakController, log: ActivityLog, updater: AppUpdater) {
        self.tweaks = tweaks
        self.log = log
        self.updater = updater
    }

    /// The running app: the real tweaks, Accessibility access, and preferences.
    static func live() -> AppModel {
        let log = ActivityLog()
        let context = TweakContext(record: { log.record($0) })
        let controller = TweakController(
            tweaks: TweakRegistry.makeAll(context: context), permission: SystemAccessibilityPermission())
        let model = AppModel(tweaks: controller, log: log, updater: AppUpdater())
        model.begin()
        return model
    }

    /// Starts the tweaks whose switches are on, if access allows, and keeps reading the
    /// Accessibility state, since the system sends no notice when the person changes it.
    private func begin() {
        tweaks.refreshPermission()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tweaks.refreshPermission() }
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.tweaks.stopAll() }
        }
    }
}
