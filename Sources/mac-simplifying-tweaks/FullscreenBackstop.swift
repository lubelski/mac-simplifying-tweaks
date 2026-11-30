import AppKit
import ApplicationServices
import MacSimplifyingTweaksCore

/// The third layer of Block full screen: whatever got a window into full screen, notice it
/// there and bring it back out.
///
/// It looks at an app's windows when the Space changes (going full screen moves to a Space
/// of its own), when an app comes to the front, and when an Accessibility observer on the app
/// reports a window created, resized, or focused. Those notices can all come before the window's
/// `AXFullScreen` turns true, so it also looks at the frontmost app's focused window on a timer,
/// often for a few seconds after any of them and once a second otherwise
/// (`FullscreenRestorePolicy.lookInterval`). That look runs off the main thread, since it waits
/// on the other app.
///
/// A window whose `AXFullScreen` is true gets it set to false, and is checked again after each
/// of `FullscreenRestorePolicy.checkDelays`, since a window still sliding into full screen can
/// ignore the first request.
@MainActor
final class FullscreenBackstop {
    /// What came of bringing an app's windows back out of full screen, for the activity log.
    enum Outcome {
        case restored
        case wouldNotLeave
    }

    private let report: @MainActor (pid_t, Outcome) -> Void
    private var observers: [pid_t: AXObserver] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []
    /// Apps with a restore under way, so a burst of notifications starts only one.
    private var restoring: Set<pid_t> = []
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    /// The timer loop that looks at the frontmost app's focused window.
    private var watch: Task<Void, Never>?
    /// When the backstop last gave up on each app whose window would not leave full screen.
    private var gaveUp: [pid_t: ContinuousClock.Instant] = [:]
    /// When the last sign came that a window may be on its way into full screen.
    private var lastSign: ContinuousClock.Instant?

    /// The notifications watched on each app's element. They cover all of its windows.
    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification,
        kAXMainWindowChangedNotification, kAXWindowResizedNotification,
    ]

    init(report: @escaping @MainActor (pid_t, Outcome) -> Void) {
        self.report = report
    }

    func start() {
        guard workspaceTokens.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        workspaceTokens = [
            center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { [weak self] in
                    self?.noteSign()
                    self?.checkFrontmost()
                }
            },
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
                let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
                MainActor.assumeIsolated { [weak self] in
                    self?.noteSign()
                    if let pid { self?.check(pid) }
                }
            },
            center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let pid = app?.processIdentifier
                MainActor.assumeIsolated { [weak self] in
                    if let pid { self?.observe(pid) }
                }
            },
            center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { note in
                let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
                MainActor.assumeIsolated { [weak self] in
                    if let pid { self?.forget(pid) }
                }
            },
        ]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            observe(app.processIdentifier)
            check(app.processIdentifier)
        }
        restartWatch()
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceTokens.forEach(center.removeObserver)
        workspaceTokens = []
        for pid in Array(observers.keys) { forget(pid) }
        restoring = []
        gaveUp = [:]
        watch?.cancel()
        watch = nil
        lastSign = nil
    }

    /// A sign that a window may be on its way into full screen: look at the focused window
    /// often for a while, starting now if the watch was resting.
    fileprivate func noteSign() {
        guard watch != nil else { return }
        let now = ContinuousClock.now
        let wake = FullscreenRestorePolicy.signWakesWatch(sincePreviousSign: lastSign.map { now - $0 })
        lastSign = now
        if wake { restartWatch() }
    }

    private func restartWatch() {
        watch?.cancel()
        watch = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let interval = self?.nextLookInterval() else { return }
                try? await Task.sleep(for: interval, tolerance: interval / 4)
                guard !Task.isCancelled, let self else { return }
                await self.lookAtFocusedWindow()
            }
        }
    }

    private func nextLookInterval() -> Duration {
        FullscreenRestorePolicy.lookInterval(sinceSign: lastSign.map { ContinuousClock.now - $0 })
    }

    /// Looks at the frontmost app's focused window off the main thread, and brings the app's
    /// windows back out of full screen if it is there.
    private func lookAtFocusedWindow() async {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, mayLook(at: pid) else { return }
        let state = await Task.detached(priority: .utility) { AX.focusedWindowFullscreenState(pid) }.value
        guard !Task.isCancelled, FullscreenRestorePolicy.decide(state) == .restore else { return }
        check(pid)
    }

    private func observe(_ pid: pid_t) {
        guard pid != ownPID, observers[pid] == nil else { return }
        var observer: AXObserver?
        guard AXObserverCreate(pid, backstopCallback, &observer) == .success, let observer else { return }
        let app = AX.application(pid)
        let me = Unmanaged.passUnretained(self).toOpaque()
        for name in Self.appNotifications {
            AXObserverAddNotification(observer, app, name as CFString, me)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    private func forget(_ pid: pid_t) {
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        restoring.remove(pid)
        gaveUp.removeValue(forKey: pid)
    }

    private func checkFrontmost() {
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { check(pid) }
    }

    /// Whether an app is one to look at now: not this app, not one being restored already,
    /// and not one given up on a moment ago.
    private func mayLook(at pid: pid_t) -> Bool {
        guard pid != ownPID, !restoring.contains(pid) else { return false }
        return FullscreenRestorePolicy.mayTryAgain(sinceGivingUp: gaveUp[pid].map { ContinuousClock.now - $0 })
    }

    /// Looks at every window of an app, and its focused window in case the list leaves it out,
    /// and brings any in full screen back out.
    fileprivate func check(_ pid: pid_t) {
        guard mayLook(at: pid) else { return }
        let app = AX.application(pid)
        var candidates = AX.windows(of: app)
        if let focused = AX.focusedWindow(of: app), !candidates.contains(where: { CFEqual($0, focused) }) {
            candidates.append(focused)
        }
        let windows = candidates.filter {
            FullscreenRestorePolicy.decide(AX.fullscreenState(of: $0)) == .restore
        }
        guard !windows.isEmpty else { return }
        restoring.insert(pid)
        // AXUIElement is a thread-safe CF type; this task stays on the main actor.
        nonisolated(unsafe) let targets = windows
        Task { @MainActor [weak self] in
            var attempt = 0
            var delay = FullscreenRestorePolicy.checkDelays[0]
            var restoredAny = false
            while true {
                for window in targets where AX.bool(window, AX.fullScreen) == true {
                    if AXUIElementSetAttributeValue(window, AX.fullScreen as CFString, kCFBooleanFalse) == .success {
                        restoredAny = true
                    }
                }
                try? await Task.sleep(for: delay)
                guard let self, self.restoring.contains(pid) else { return }
                let still = targets.contains { AX.bool($0, AX.fullScreen) == true }
                switch FullscreenRestorePolicy.next(afterAttempt: attempt, stillFullScreen: still) {
                case .done:
                    self.restoring.remove(pid)
                    if restoredAny { self.report(pid, .restored) }
                    return
                case .retry(let after):
                    attempt += 1
                    delay = after
                case .giveUp:
                    self.restoring.remove(pid)
                    self.gaveUp[pid] = .now
                    self.report(pid, .wouldNotLeave)
                    return
                }
            }
        }
    }
}

/// The Accessibility observers' C callback. It finds its `FullscreenBackstop` through the
/// pointer each notification was added with. Observers deliver on the main run loop.
private func backstopCallback(
    observer: AXObserver, element: AXUIElement, notification: CFString, refcon: UnsafeMutableRawPointer?
) {
    guard let refcon, let pid = AX.pid(element) else { return }
    // The pointer is only read here, on the main thread the observers deliver on.
    nonisolated(unsafe) let pointer = refcon
    MainActor.assumeIsolated {
        let backstop = Unmanaged<FullscreenBackstop>.fromOpaque(pointer).takeUnretainedValue()
        backstop.noteSign()
        backstop.check(pid)
    }
}
