import AppKit
import ApplicationServices
import MacSimplifyingTweaksCore

/// The first two layers of Block full screen: an event tap that sees every left click and key
/// press before the app under it does, and drops the ones `FullscreenEventFilter` says would
/// go full screen. A click on the green button becomes a zoom.
///
/// The tap runs on a thread of its own. Finding what is under the pointer asks the app there
/// and waits for its answer, and on the main thread that would stall the app's own menu and
/// Settings, and deadlock when the click is on the app itself.
final class FullscreenEventTap: @unchecked Sendable {
    /// What the tap did, reported on the main actor.
    enum Blocked: Sendable {
        case click(appPID: pid_t)
        case shortcut
    }

    private let report: @MainActor @Sendable (Blocked) -> Void
    // Touched only on the tap's thread, once it has started.
    private var filter = FullscreenEventFilter(ownProcessID: ProcessInfo.processInfo.processIdentifier)
    private var lastElement: AXUIElement?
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
        let decision = filter.decide(input) {
            guard let element = AX.element(at: location) else { return nil }
            lastElement = element
            return AX.describe(element)
        }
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
                zoom(from: button)
            }
            return nil
        }
    }

    /// Zooms the window whose green button was clicked: the button's own zoom when it has one,
    /// else the window resized to fill its screen's free area.
    private func zoom(from button: AXUIElement) {
        let report = report
        // AXUIElement is a thread-safe CF type; the main thread uses it next.
        nonisolated(unsafe) let button = button
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                let pid = AX.pid(button) ?? 0
                if AXUIElementPerformAction(button, AX.zoomWindow as CFString) != .success,
                   let window = AX.value(button, kAXWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() {
                    Self.fillScreen(window as! AXUIElement)
                }
                report(.click(appPID: pid))
            }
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
