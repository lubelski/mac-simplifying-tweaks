import AppKit
import ApplicationServices
import MacSimplifyingTweaksCore

/// The third layer of Block full screen: whatever got a window into full screen, notice it
/// there and bring it back out.
///
/// It looks at an app's windows when the Space changes (going full screen moves to a Space
/// of its own), when an app comes to the front, and when an Accessibility observer on the app
/// reports a window created, resized, or focused. A window whose `AXFullScreen` is true gets
/// it set to false, and is checked again after each of `FullscreenRestorePolicy.checkDelays`,
/// since a window still sliding into full screen can ignore the first request.
@MainActor
final class FullscreenBackstop {
    private let report: @MainActor (pid_t) -> Void
    private var observers: [pid_t: AXObserver] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []
    /// Apps with a restore under way, so a burst of notifications starts only one.
    private var restoring: Set<pid_t> = []
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    /// The notifications watched on each app's element. They cover all of its windows.
    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification,
        kAXMainWindowChangedNotification, kAXWindowResizedNotification,
    ]

    init(report: @escaping @MainActor (pid_t) -> Void) {
        self.report = report
    }

    func start() {
        guard workspaceTokens.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        workspaceTokens = [
            center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { [weak self] in self?.checkFrontmost() }
            },
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
                let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
                MainActor.assumeIsolated { [weak self] in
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
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceTokens.forEach(center.removeObserver)
        workspaceTokens = []
        for pid in Array(observers.keys) { forget(pid) }
        restoring = []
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
    }

    private func checkFrontmost() {
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { check(pid) }
    }

    /// Looks at every window of an app, and brings any in full screen back out.
    fileprivate func check(_ pid: pid_t) {
        guard pid != ownPID, !restoring.contains(pid) else { return }
        let windows = AX.windows(of: AX.application(pid)).filter {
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
                    if restoredAny { self.report(pid) }
                    return
                case .retry(let after):
                    attempt += 1
                    delay = after
                case .giveUp:
                    self.restoring.remove(pid)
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
        Unmanaged<FullscreenBackstop>.fromOpaque(pointer).takeUnretainedValue().check(pid)
    }
}
