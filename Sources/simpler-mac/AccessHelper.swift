import AppKit
import Observation
import SimplerMacCore
import SwiftUI

/// The guided grant: asks macOS once, opens System Settings at the list of apps that may
/// control the Mac, and shows a small floating panel beside System Settings' window that
/// shows the person which switch to turn on, with the app's icon to drag into the list if it
/// is not there. The panel follows the window, closes when System Settings closes, and when
/// access is given shows a moment of success, closes, and brings Settings back to the front.
///
/// The steps are in `AccessHelperFlow` and the placement in `AccessHelperPlacement`, both in
/// SimplerMacCore with tests. This class only looks and acts. It finds System Settings' window
/// through the window server's list, which needs no permission, since the permission is what
/// the person is about to give.
///
/// The idea of a panel that follows System Settings and offers the app to drag comes from
/// PermissionFlow (github.com/jaywcjlove/PermissionFlow, MIT License). This is a small version
/// of our own, written for this app.
@MainActor
@Observable
final class AccessHelper {
    private let controller: SimplificationController
    private(set) var flow = AccessHelperFlow()
    @ObservationIgnored private var panel: AccessHelperPanel?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var showSimplerMacSettings: (() -> Void)?
    @ObservationIgnored private var lastSettingsFrame: CGRect?

    /// How often to look while the flow runs. Fast enough that the panel keeps up with a
    /// dragged window, and access is noticed at once.
    static let lookInterval: TimeInterval = 1.0 / 20

    init(controller: SimplificationController) {
        self.controller = controller
    }

    /// For the System Access button: asks for access and starts guiding. `showSettings`
    /// brings Simpler Mac's Settings back to the front at the end.
    func start(showSettings: @escaping () -> Void) {
        showSimplerMacSettings = showSettings
        controller.requestPermission()
        if controller.isTrusted { return }
        flow.start(at: Date())
        lastSettingsFrame = nil
        startLooking()
    }

    /// Closes the panel and stops looking, without a result.
    func cancel() {
        flow.cancel()
        finishLooking()
    }

    private func startLooking() {
        timer?.invalidate()
        let timer = Timer(timeInterval: Self.lookInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.look() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func finishLooking() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func look() {
        controller.refreshPermission()
        let frame = Self.settingsWindowFrame()
        if let frame { lastSettingsFrame = frame }
        let outcome = flow.step(isTrusted: controller.isTrusted, settingsWindowVisible: frame != nil, at: Date())
        switch outcome {
        case .none, .showSuccess:
            if flow.showsPanel { showPanel() }
        case .close:
            finishLooking()
        case .finish:
            finishLooking()
            UserDefaults.standard.set(SettingsSection.systemAccess.rawValue, forKey: SettingsRootView.selectedSectionKey)
            NSApp.activate()
            showSimplerMacSettings?()
        }
    }

    private func showPanel() {
        let panel = panel ?? AccessHelperPanel(listedName: Self.listedName, bundleURL: Bundle.main.bundleURL)
        self.panel = panel
        panel.update(success: flow.showsSuccess)
        let screens = NSScreen.screens.map(\.visibleFrame)
        if let window = lastSettingsFrame, let screen = ScreenGeometry.screen(holding: window, among: screens) {
            let placed = AccessHelperPlacement.place(panel: panel.frame.size, besides: window, on: screen)
            if panel.frame.origin != placed.frame.origin { panel.setFrameOrigin(placed.frame.origin) }
        } else if let screen = NSScreen.main?.visibleFrame, !panel.isVisible {
            // Access came before System Settings' window did. Show success in the middle.
            panel.setFrameOrigin(CGPoint(x: screen.midX - panel.frame.width / 2, y: screen.midY - panel.frame.height / 2))
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// The name System Settings shows for this app in its list: the app's file name. A copy
    /// updated across the rename keeps its old file name, so this can differ from the app's
    /// display name.
    static var listedName: String {
        Bundle.main.bundleURL.deletingPathExtension().lastPathComponent
    }

    /// System Settings' main window, in AppKit coordinates, or nil if it is not on screen.
    private static func settingsWindowFrame() -> CGRect? {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: SettingsWindowFinder.bundleIdentifier)
        guard !apps.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return nil }
        let windows = list.compactMap { info -> WindowServerWindow? in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo)
            else { return nil }
            return WindowServerWindow(
                ownerPID: pid, layer: info[kCGWindowLayer as String] as? Int ?? 0,
                alpha: info[kCGWindowAlpha as String] as? Double ?? 1, bounds: bounds)
        }
        let found = apps.lazy.compactMap { SettingsWindowFinder.mainWindow(of: $0.processIdentifier, in: windows) }.first
        guard let found, let mainHeight = NSScreen.screens.first?.frame.height else { return nil }
        return ScreenGeometry.appKitFrame(fromWindowServer: found, mainDisplayHeight: mainHeight)
    }
}

/// The floating panel: borderless, never key, never activates the app, so System Settings
/// stays the app the person is using.
@MainActor
private final class AccessHelperPanel: NSPanel {
    private let hosting: NSHostingView<AccessHelperView>
    private let listedName: String
    private let bundleURL: URL

    init(listedName: String, bundleURL: URL) {
        self.listedName = listedName
        self.bundleURL = bundleURL
        hosting = NSHostingView(rootView: AccessHelperView(
            success: false, listedName: listedName, icon: NSApp.applicationIconImage, bundleURL: bundleURL))
        super.init(
            contentRect: CGRect(origin: .zero, size: AccessHelperView.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .utilityWindow
        // The panel's size is fixed. Don't let SwiftUI resize the window.
        hosting.sizingOptions = []
        hosting.frame = CGRect(origin: .zero, size: AccessHelperView.size)
        contentView = hosting
        hosting.rootView = makeView(success: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func update(success: Bool) {
        guard hosting.rootView.success != success else { return }
        hosting.rootView = makeView(success: success)
    }

    private func makeView(success: Bool) -> AccessHelperView {
        AccessHelperView(
            success: success, listedName: listedName, icon: NSApp.applicationIconImage, bundleURL: bundleURL,
            onDragChange: { [weak self] dragging in
                // While the icon is being dragged, let the drop land on whatever is under
                // the panel.
                self?.ignoresMouseEvents = dragging
                self?.alphaValue = dragging ? 0.6 : 1
            })
    }
}
