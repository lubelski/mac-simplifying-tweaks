import AppKit
import ApplicationServices
import MacSimplifyingTweaksCore

/// Small wrappers over the Accessibility API's C functions. Each call asks another app and
/// waits for its answer, up to the element's messaging timeout.
enum AX {
    /// How long to wait for an app's answer before giving up, in seconds. A hung app must not
    /// hold up clicks for long.
    static let timeout: Float = 0.25

    /// The `AXFullScreen` attribute. AppKit windows that can go full screen have it, and can set
    /// it. The SDK has no constant for it.
    static let fullScreen = "AXFullScreen"
    /// The full screen button's action that zooms instead, the same as Option-clicking it.
    static let zoomWindow = "AXZoomWindow"

    // A CF type that is safe to use from any thread.
    nonisolated(unsafe) static let systemWide: AXUIElement = {
        let element = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(element, timeout)
        return element
    }()

    static func application(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, timeout)
        return element
    }

    static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    static func bool(_ element: AXUIElement, _ attribute: String) -> Bool? {
        (value(element, attribute) as? NSNumber)?.boolValue
    }

    static func isSettable(_ element: AXUIElement, _ attribute: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .success && settable.boolValue
    }

    static func actions(_ element: AXUIElement) -> [String] {
        var names: CFArray?
        guard AXUIElementCopyActionNames(element, &names) == .success else { return [] }
        return names as? [String] ?? []
    }

    static func pid(_ element: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success ? pid : nil
    }

    static func windows(of app: AXUIElement) -> [AXUIElement] {
        (value(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
    }

    static func focusedWindow(of app: AXUIElement) -> AXUIElement? {
        guard let window = value(app, kAXFocusedWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() else {
            return nil
        }
        // The type check above makes this cast safe.
        return (window as! AXUIElement)
    }

    /// The full screen state of an app's focused window. It asks whether `AXFullScreen` can be
    /// set only when the window is in full screen, so a look at a window that is not costs two
    /// questions to the app: which window is focused, and whether it is in full screen.
    static func focusedWindowFullscreenState(_ pid: pid_t) -> WindowFullscreenState {
        guard let window = focusedWindow(of: application(pid)) else {
            return WindowFullscreenState(isFullScreen: nil, canSetFullScreen: false)
        }
        let isFullScreen = bool(window, fullScreen)
        return WindowFullscreenState(
            isFullScreen: isFullScreen, canSetFullScreen: isFullScreen == true && isSettable(window, fullScreen))
    }

    /// The element under a point in global screen coordinates, with its origin at the top left
    /// of the main screen, as Quartz events report it.
    static func element(at point: CGPoint) -> AXUIElement? {
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &element) == .success else {
            return nil
        }
        return element
    }

    static func describe(_ element: AXUIElement) -> ElementUnderPointer? {
        guard let pid = pid(element) else { return nil }
        return ElementUnderPointer(
            role: string(element, kAXRoleAttribute), subrole: string(element, kAXSubroleAttribute),
            processID: pid, actions: actions(element))
    }

    static func fullscreenState(of window: AXUIElement) -> WindowFullscreenState {
        WindowFullscreenState(isFullScreen: bool(window, fullScreen), canSetFullScreen: isSettable(window, fullScreen))
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        guard let position = value(window, kAXPositionAttribute), let size = value(window, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        // The type checks above make these casts safe.
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    @discardableResult
    static func setFrame(of window: AXUIElement, to frame: CGRect) -> Bool {
        var origin = frame.origin
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return false }
        let moved = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position) == .success
        let sized = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent) == .success
        return moved && sized
    }

    /// The name of the app that owns a process, for the activity log.
    static func appName(_ pid: pid_t) -> String {
        NSRunningApplication(processIdentifier: pid)?.localizedName ?? "an app"
    }
}
