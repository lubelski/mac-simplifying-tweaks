import CoreGraphics
import Foundation

// The floating helper that guides the person through giving Simpler Mac system access. The
// app opens System Settings at the right page and shows a small panel beside its window, with
// a picture of the switch to turn on and the app's icon to drag into the list. This file holds
// the parts that need no screen: where the panel goes, which window is System Settings' main
// window, and the steps of the flow. The panel, the timer, and the system calls are in the
// app target (`AccessHelper.swift` there).

/// One on-screen window, as the window server lists it. The app reads these without any
/// permission, from `CGWindowListCopyWindowInfo`.
public struct WindowServerWindow: Sendable, Equatable {
    public let ownerPID: pid_t
    /// The window's layer. Ordinary app windows are on layer 0.
    public let layer: Int
    public let alpha: Double
    /// The window's bounds in the window server's coordinates: origin at the top left of the
    /// main display, y growing downward.
    public let bounds: CGRect

    public init(ownerPID: pid_t, layer: Int, alpha: Double, bounds: CGRect) {
        self.ownerPID = ownerPID
        self.layer = layer
        self.alpha = alpha
        self.bounds = bounds
    }
}

/// Finds System Settings' main window among the window server's list.
public enum SettingsWindowFinder {
    /// System Settings' bundle identifier.
    public static let bundleIdentifier = "com.apple.systempreferences"
    /// Smaller windows are sheets, popovers or the window while it opens, not the main window.
    public static let minimumSize = CGSize(width: 320, height: 240)

    /// The largest visible ordinary window that the process owns, or nil if it shows none.
    public static func mainWindow(of pid: pid_t, in windows: [WindowServerWindow]) -> CGRect? {
        windows
            .filter {
                $0.ownerPID == pid && $0.layer == 0 && $0.alpha > 0
                    && $0.bounds.width >= minimumSize.width && $0.bounds.height >= minimumSize.height
            }
            .map(\.bounds)
            .max { $0.width * $0.height < $1.width * $1.height }
    }
}

public enum ScreenGeometry {
    /// Turns a rectangle in the window server's coordinates (origin at the top left of the
    /// main display, y down) into AppKit's (origin at the bottom left of the main display,
    /// y up). Both are measured from the main display, so this holds on every display.
    public static func appKitFrame(fromWindowServer rect: CGRect, mainDisplayHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainDisplayHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The screen area that holds most of `rect`, from the screens' visible frames, or the
    /// first screen's if it is on none of them.
    public static func screen(holding rect: CGRect, among screens: [CGRect]) -> CGRect? {
        let best = screens.max { area($0.intersection(rect)) < area($1.intersection(rect)) }
        guard let best, area(best.intersection(rect)) > 0 else { return screens.first }
        return best
    }

    private static func area(_ rect: CGRect) -> CGFloat {
        rect.isNull || rect.isEmpty ? 0 : rect.width * rect.height
    }
}

/// Where the helper panel sits relative to System Settings' window, in AppKit coordinates.
public enum AccessHelperPlacement {
    /// The space between the window and the panel.
    public static let gap: CGFloat = 12
    /// System Settings' sidebar, at its usual width. The panel centers under the part of the
    /// window beside it, where the list of apps is.
    public static let sidebarWidth: CGFloat = 230

    /// Which side of the window the panel went to.
    public enum Side: Sendable, Equatable {
        case below, right, left
        /// No side had room, so the panel sits over the bottom of the window.
        case over
    }

    /// The panel's frame, and which side it went to. It goes below the window when there is
    /// room, centered under the list, else to the right, else to the left, else over the
    /// window's bottom edge. It always stays inside `screen`, the visible frame of the screen
    /// the window is on.
    public static func place(panel size: CGSize, besides window: CGRect, on screen: CGRect) -> (frame: CGRect, side: Side) {
        let contentMinX = window.minX + min(sidebarWidth, window.width / 3)
        let contentMidX = (contentMinX + window.maxX) / 2

        let belowY = window.minY - gap - size.height
        if belowY >= screen.minY {
            let x = clamp(contentMidX - size.width / 2, screen.minX + gap, screen.maxX - size.width - gap)
            return (CGRect(origin: CGPoint(x: x, y: belowY), size: size), .below)
        }
        // Beside the window, level with the lower part of the list.
        let sideY = clamp(window.minY + gap, screen.minY + gap, screen.maxY - size.height - gap)
        let rightX = window.maxX + gap
        if rightX + size.width <= screen.maxX {
            return (CGRect(origin: CGPoint(x: rightX, y: sideY), size: size), .right)
        }
        let leftX = window.minX - gap - size.width
        if leftX >= screen.minX {
            return (CGRect(origin: CGPoint(x: leftX, y: sideY), size: size), .left)
        }
        let x = clamp(contentMidX - size.width / 2, screen.minX + gap, screen.maxX - size.width - gap)
        let y = clamp(window.minY + gap, screen.minY + gap, screen.maxY - size.height - gap)
        return (CGRect(origin: CGPoint(x: x, y: y), size: size), .over)
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        high < low ? low : min(max(value, low), high)
    }
}

/// The steps of the guided grant, from the button press to the green status. The app feeds it
/// what it sees several times a second and acts on what it returns. It reads no clock itself,
/// so tests drive it with made-up times.
public struct AccessHelperFlow: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        /// Nothing on screen.
        case idle
        /// System Settings was asked to open, and its window has not shown yet.
        case openingSettings(since: Date)
        /// The panel shows the hint beside System Settings' window.
        case guiding(missedLooks: Int)
        /// Access was given. The panel shows its success state until `since` plus
        /// `successDuration`.
        case succeeded(since: Date)
    }

    /// What the app does after a step.
    public enum Outcome: Sendable, Equatable {
        /// Nothing changes on screen beyond the panel following the window.
        case none
        /// Access was just given: show the success state.
        case showSuccess
        /// Close the panel. The person closed System Settings, or it never opened.
        case close
        /// Close the panel and bring Simpler Mac's Settings to the front, showing the green
        /// status.
        case finish
    }

    /// How long the success state shows before the panel closes.
    public static let successDuration: TimeInterval = 1.8
    /// How long to wait for System Settings' window before giving up.
    public static let openingLimit: TimeInterval = 20
    /// How many looks in a row may miss System Settings' window before the panel closes. The
    /// window drops out of the list for a moment while System Settings swaps pages or asks
    /// for a password, and that must not close the panel.
    public static let missesBeforeClose = 8

    public private(set) var phase: Phase = .idle

    public init() {}

    /// Whether the panel is on screen.
    public var showsPanel: Bool {
        switch phase {
        case .guiding, .succeeded: true
        case .idle, .openingSettings: false
        }
    }

    /// Whether the panel shows its success state.
    public var showsSuccess: Bool {
        if case .succeeded = phase { return true }
        return false
    }

    /// Whether the flow is running, so the app keeps looking.
    public var isActive: Bool { phase != .idle }

    /// The button was pressed and System Settings was asked to open. Starts over if the flow
    /// was already running.
    public mutating func start(at now: Date) {
        phase = .openingSettings(since: now)
    }

    /// Stops the flow without a result, such as when the app quits.
    public mutating func cancel() {
        phase = .idle
    }

    /// One look: whether access is given now, and whether System Settings' window is on
    /// screen.
    public mutating func step(isTrusted: Bool, settingsWindowVisible: Bool, at now: Date) -> Outcome {
        switch phase {
        case .idle:
            return .none
        case .openingSettings(let since):
            if isTrusted {
                phase = .succeeded(since: now)
                return .showSuccess
            }
            if settingsWindowVisible {
                phase = .guiding(missedLooks: 0)
                return .none
            }
            if now.timeIntervalSince(since) >= Self.openingLimit {
                phase = .idle
                return .close
            }
            return .none
        case .guiding(let missed):
            if isTrusted {
                phase = .succeeded(since: now)
                return .showSuccess
            }
            if settingsWindowVisible {
                if missed != 0 { phase = .guiding(missedLooks: 0) }
                return .none
            }
            if missed + 1 >= Self.missesBeforeClose {
                phase = .idle
                return .close
            }
            phase = .guiding(missedLooks: missed + 1)
            return .none
        case .succeeded(let since):
            if now.timeIntervalSince(since) >= Self.successDuration {
                phase = .idle
                return .finish
            }
            return .none
        }
    }
}
