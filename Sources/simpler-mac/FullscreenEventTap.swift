import AppKit
import ApplicationServices
import SimplerMacCore

/// The first two layers of Block full screen: an event tap that sees every left click and key
/// press before the app under it does, and drops the ones `FullscreenEventFilter` says would
/// go full screen. A click on the green button becomes a zoom.
///
/// The tap runs on a thread of its own. Finding what is under the pointer asks the app there
/// and waits for its answer, and on the main thread that would stall the app's own menu and
/// Settings. A click on this app's own windows is passed before that question is asked: the
/// system would answer it inside this process on the tap's thread, running SwiftUI views off
/// the main thread, which crashes.
final class FullscreenEventTap: @unchecked Sendable {
    /// What the tap did, reported on the main actor.
    enum Blocked: Sendable {
        case click(appPID: pid_t)
        case shortcut
    }

    private let report: @MainActor @Sendable (Blocked) -> Void
    // Touched only on the tap's thread, once it has started.
    private let ownProcessID = ProcessInfo.processInfo.processIdentifier
    private var filter = FullscreenEventFilter(ownProcessID: ProcessInfo.processInfo.processIdentifier)
    private var lastElement: AXUIElement?
    /// Whether `lastElement` listed the app's own zoom among its actions.
    private var lastElementCanZoom = false
    // Set on the main thread before the tap's thread starts, and cleared after it stops.
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var thread: Thread?
    private var runLoop: CFRunLoop?

    init(report: @escaping @MainActor @Sendable (Blocked) -> Void) {
        self.report = report
    }

    /// Makes the tap and starts its thread. False when the system refuses the tap, which it
    /// does without Accessibility access.
    @MainActor
    func start() -> Bool {
        guard tap == nil else { return true }
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .keyDown, .keyUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: fullscreenTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        tap = port
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            tap = nil
            return false
        }
        self.source = source
        let ready = DispatchSemaphore(value: 0)
        // CF types that are safe to hand to another thread.
        nonisolated(unsafe) let threadSource = source
        nonisolated(unsafe) let threadPort = port
        let thread = Thread { [weak self] in
            guard let self else { return }
            self.runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), threadSource, .commonModes)
            CGEvent.tapEnable(tap: threadPort, enable: true)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "Block full screen event tap"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
        ready.wait()
        return true
    }

    @MainActor
    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let runLoop {
            if let source { CFRunLoopRemoveSource(runLoop, source, .commonModes) }
            CFRunLoopStop(runLoop)
        }
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
        runLoop = nil
        thread = nil
    }

    /// Runs on the tap's thread for every event the tap sees.
    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let input: InputEvent
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // The system turns a tap off when it answers too slowly. Turn it back on.
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        case .leftMouseDown:
            input = .leftMouseDown(Modifiers(event.flags))
        case .leftMouseUp:
            input = .leftMouseUp
        case .keyDown:
            input = .keyDown(keyCode: event.getIntegerValueField(.keyboardEventKeycode), modifiers: Modifiers(event.flags))
        case .keyUp:
            input = .keyUp(keyCode: event.getIntegerValueField(.keyboardEventKeycode))
        default:
            return Unmanaged.passUnretained(event)
        }

        let location = event.location
        lastElement = nil
        let decision = filter.decide(
            input,
            // An Accessibility question about this app's own window is answered on this thread,
            // which would run its views off the main thread. So look at whose windows are under
            // the pointer first, and leave this app's alone.
            windowOwners: { ScreenWindow.owners(at: location, in: Self.onScreenWindows()) },
            element: {
                guard let element = AX.element(at: location) else { return nil }
                // A window of this app's could have appeared since the list was read. Asking
                // for the owner stays in this process and runs no views.
                guard AX.pid(element) != ownProcessID else { return nil }
                let described = AX.describe(element)
                lastElement = element
                lastElementCanZoom = described?.canZoom ?? false
                return described
            })
        switch decision {
        case .pass:
            return Unmanaged.passUnretained(event)
        case .swallow:
            if case .keyDown = input, event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                let report = report
                DispatchQueue.main.async { MainActor.assumeIsolated { report(.shortcut) } }
            }
            return nil
        case .swallowAndZoom:
            if let button = lastElement {
                zoom(from: button, listedZoom: lastElementCanZoom)
            }
            return nil
        }
    }

    /// Every window on screen, from the window server. It asks no app, so it is quick, and
    /// safe on the tap's thread.
    private static func onScreenWindows() -> [ScreenWindow] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return nil }
            return ScreenWindow(processID: pid, bounds: frame)
        }
    }

    /// Zooms the window whose green button was clicked: the button's own zoom when it has one,
    /// else the window resized to fill its screen's free area.
    ///
    /// The app's zoom toggles, so a second click puts the window back. AppKit answers the zoom
    /// only once its slide has finished, which can take longer than `AX.timeout`, so an
    /// unanswered zoom is left alone: filling the screen then would undo a zoom back to the
    /// earlier size (`FullscreenEventFilter.fillsScreenAfterZoom`).
    private func zoom(from button: AXUIElement, listedZoom: Bool) {
        let report = report
        // AXUIElement is a thread-safe CF type; the main thread uses it next.
        nonisolated(unsafe) let button = button
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                let pid = AX.pid(button) ?? 0
                let answer = Self.answer(to: AXUIElementPerformAction(button, AX.zoomWindow as CFString))
                if FullscreenEventFilter.fillsScreenAfterZoom(answer: answer, buttonListedZoom: listedZoom),
                   let window = AX.value(button, kAXWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() {
                    Self.fillScreen(window as! AXUIElement)
                }
                report(.click(appPID: pid))
            }
        }
    }

    /// The zoom's result, in the rules' terms.
    private static func answer(to result: AXError) -> FullscreenEventFilter.ZoomAnswer {
        switch result {
        case .success: .zoomed
        case .cannotComplete: .noAnswer
        case .actionUnsupported: .cannotZoom
        default: .failed
        }
    }

    @MainActor
    private static func fillScreen(_ window: AXUIElement) {
        guard let frame = AX.frame(of: window), let main = NSScreen.screens.first else { return }
        let screens = NSScreen.screens
        let height = main.frame.height
        let index = ZoomGeometry.screenIndex(holding: frame, screenFrames: screens.map(\.frame), mainScreenHeight: height) ?? 0
        AX.setFrame(of: window, to: ZoomGeometry.accessibilityFrame(visibleFrame: screens[index].visibleFrame, mainScreenHeight: height))
    }
}

/// The tap's C callback. It finds its `FullscreenEventTap` through the pointer the tap holds.
private func fullscreenTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    return Unmanaged<FullscreenEventTap>.fromOpaque(userInfo).takeUnretainedValue().handle(type: type, event: event)
}
