import Foundation
import MacSimplifyingTweaksCore
import Observation
import Sparkle

/// Keeps the app up to date with Sparkle. This is the only file that imports Sparkle.
///
/// Only a release build updates itself. `scripts/release.sh` writes the feed address and the
/// public signing key into Info.plist. A build without them, such as one from
/// `scripts/bundle.sh` alone, has no updater, so a development copy is never replaced.
@MainActor
@Observable
final class AppUpdater {
    /// Whether this build can update itself.
    let isAvailable: Bool

    @ObservationIgnored private let controller: SPUStandardUpdaterController?
    @ObservationIgnored private let delegate = Delegate()

    init(info: [String: Any]? = Bundle.main.infoDictionary) {
        guard AppUpdates.hasFeed(info) else {
            isAvailable = false
            controller = nil
            return
        }
        isAvailable = true
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: delegate, userDriverDelegate: nil)
    }

    /// A build with no feed, for previews.
    static func unavailable() -> AppUpdater {
        AppUpdater(info: nil)
    }

    /// False while a check is already running.
    var canCheck: Bool { controller?.updater.canCheckForUpdates ?? false }

    /// Whether Sparkle looks for, downloads, and installs updates without asking.
    var updatesAutomatically: Bool {
        get {
            guard let updater = controller?.updater else { return false }
            return updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates
        }
        set {
            controller?.updater.automaticallyChecksForUpdates = newValue
            controller?.updater.automaticallyDownloadsUpdates = newValue
        }
    }

    /// Checks now and shows Sparkle's own windows with the result.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    private final class Delegate: NSObject, SPUUpdaterDelegate {
        /// Sparkle normally installs a downloaded update when the app quits. A menu bar app
        /// stays open for weeks, so install and relaunch as soon as the update is ready. The
        /// tweaks keep nothing in memory that a relaunch would lose, so there is never a
        /// reason to wait.
        func updater(
            _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
            immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
        ) -> Bool {
            immediateInstallHandler()
            return true
        }
    }
}
