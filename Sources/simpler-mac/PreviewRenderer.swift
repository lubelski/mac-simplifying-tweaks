import AppKit
import SimplerMacCore
import SwiftUI

/// `--render-previews <folder>`: draws the menu panel and each Settings page offscreen
/// with stand-in simplifications, writes PNG files, and exits. It never shows a window, never
/// takes focus, never starts a simplification, and never reads or writes the real preferences.
@MainActor
enum PreviewRenderer {
    static let argument = "--render-previews"

    /// A stand-in for a real simplification: the same name and sentences, and a start and stop
    /// that do nothing.
    private final class PreviewSimplification: Simplification {
        nonisolated(unsafe) static var current: SimplificationInfo?
        static var info: SimplificationInfo { current! }
        private let shown: SimplificationInfo
        var info: SimplificationInfo { shown }
        required init(context: SimplificationContext) { shown = Self.current! }
        func start() {}
        func stop() {}
    }

    private final class StandInPermission: AccessibilityPermission {
        var trusted: Bool
        init(trusted: Bool) { self.trusted = trusted }
        func isTrusted() -> Bool { trusted }
        func request() {}
    }

    static func render(to folder: URL) {
        let app = NSApplication.shared
        // No Dock icon, no menu bar, and no activation.
        app.setActivationPolicy(.prohibited)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            print("Could not create \(folder.path): \(error.localizedDescription)")
            exit(1)
        }

        let suite = "dev.lubelski.simpler-mac.preview"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        func model(
            trusted: Bool, off: Set<String> = [], on: Set<String> = [], asked: Bool = false, activity: [String] = []
        ) -> AppModel {
            defaults.removePersistentDomain(forName: suite)
            let simplifications: [any Simplification] = SimplificationRegistry.all.map { type in
                PreviewSimplification.current = type.info
                return PreviewSimplification(context: .silent)
            }
            let controller = SimplificationController(
                simplifications: simplifications, permission: StandInPermission(trusted: trusted), defaults: defaults)
            for id in off { controller.setEnabled(id, false) }
            for id in on { controller.setEnabled(id, true) }
            if asked { controller.requestPermission() }
            let log = ActivityLog()
            let start = Calendar.current.date(bySettingHour: 10, minute: 4, second: 0, of: Date())!
            for (offset, text) in activity.enumerated() {
                log.record(text, at: start.addingTimeInterval(Double(offset) * 95))
            }
            return AppModel(simplifications: controller, log: log, updater: .unavailable())
        }

        var written: [URL] = []
        func save(_ name: String, _ image: NSBitmapImageRep?) {
            guard let image, let data = image.representation(using: .png, properties: [:]) else {
                print("Could not render \(name)")
                return
            }
            let url = folder.appending(path: "\(name).png")
            do {
                try data.write(to: url)
                written.append(url)
            } catch {
                print("Could not write \(url.path): \(error.localizedDescription)")
            }
        }

        let looks: [(String, NSAppearance.Name)] = [("light", .aqua), ("dark", .darkAqua)]
        let fullscreen = BlockFullscreenSimplification.info.id
        // A mix of switches: two of the settings on, two off.
        let mixed: Set<String> = [
            DesktopClickKeepsWindowsSimplification.info.id, TurnOffScreenCornersSimplification.info.id,
        ]

        // The menu panel: before access is allowed, working, with the switch off, and with a
        // mix of switches on and off before access is allowed, where the settings work
        // without it.
        let panels: [(String, AppModel)] = [
            ("panel-needs-permission", model(trusted: false)),
            ("panel-working", model(trusted: true)),
            ("panel-switch-off", model(trusted: true, off: [fullscreen])),
            ("panel-mixed-needs-permission", model(trusted: false, on: mixed)),
        ]
        for (name, panelModel) in panels {
            for (look, appearance) in looks {
                save("\(name)-\(look)", window(MenuPanel(model: panelModel).fixedSize(), size: nil, defaults: defaults, appearance: appearance))
            }
        }

        let placeholderBuild = BuildInfo(
            version: "0.1", build: "12", commit: "0a1b2c3", signing: "Signed with a certificate from team TEAM000000")

        // Settings, each page, at the size the window opens at. System Access before and
        // after access is allowed, light and dark. Each simplification's page in both looks,
        // with a mix of switches so the sidebar shows some on and some off.
        let sample = [
            "Zoomed a window in Safari in place of full screen.",
            "Blocked the full screen shortcut in Notes.",
            "Brought Preview back out of full screen.",
        ]
        let mixedModel = model(trusted: true, on: mixed)
        var settings: [(String, SettingsSection, AppModel, [(String, NSAppearance.Name)])] = [
            ("settings-general", .general, model(trusted: true), looks),
            ("settings-system-access-needs-permission", .systemAccess, model(trusted: false), looks),
            ("settings-system-access-after-allow-pressed", .systemAccess, model(trusted: false, asked: true), [("light", .aqua)]),
            ("settings-system-access-allowed", .systemAccess, model(trusted: true), looks),
        ]
        for info in mixedModel.simplifications.infos {
            settings.append(("settings-simplification-\(info.id)", .simplification(info.id), mixedModel, looks))
        }
        settings += [
            ("settings-simplification-\(fullscreen)-needs-permission", .simplification(fullscreen),
             model(trusted: false, on: mixed), looks),
            ("settings-debugging-mixed", .debugging, model(trusted: false, on: mixed), [("light", .aqua)]),
            ("settings-debugging", .debugging, model(trusted: true, activity: sample), looks),
        ]
        func saveSettings(_ name: String, _ section: SettingsSection, _ settingsModel: AppModel,
                          _ styles: [(String, NSAppearance.Name)], size: CGSize) {
            for (look, appearance) in styles {
                defaults.set(section.rawValue, forKey: SettingsRootView.selectedSectionKey)
                save("\(name)-\(look)", window(
                    SettingsRootView(model: settingsModel, previewBuild: placeholderBuild),
                    size: size, defaults: defaults, appearance: appearance))
            }
        }
        for (name, section, settingsModel, styles) in settings {
            saveSettings(name, section, settingsModel, styles, size: SettingsRootView.size)
        }

        // The window at its smallest and at a large size, light and dark: the pages with
        // pictures, and the fixed pages at the smallest size.
        let large = CGSize(width: 1200, height: 860)
        let corners = TurnOffScreenCornersSimplification.info.id
        for id in [fullscreen, corners] {
            saveSettings("settings-window-minimum-\(id)", .simplification(id), mixedModel, looks,
                         size: SettingsRootView.minimumSize)
            saveSettings("settings-window-large-\(id)", .simplification(id), mixedModel, looks, size: large)
        }
        for (name, section) in [("general", SettingsSection.general), ("system-access", .systemAccess), ("debugging", .debugging)] {
            saveSettings("settings-window-minimum-\(name)", section, model(trusted: true, activity: sample),
                         [("light", .aqua)], size: SettingsRootView.minimumSize)
        }
        saveSettings("settings-window-minimum-\(DesktopClickKeepsWindowsSimplification.info.id)",
                     .simplification(DesktopClickKeepsWindowsSimplification.info.id), mixedModel, [("light", .aqua)],
                     size: SettingsRootView.minimumSize)

        // General as a release build shows it, with the Updates group.
        let detailWidth = SettingsRootView.size.width - SettingsRootView.sidebarWidth
        save("settings-general-release-build-dark", window(
            GeneralSettingsView(updater: .unavailable(), showsUpdatesForPreview: true).frame(width: detailWidth),
            size: CGSize(width: detailWidth, height: 360), defaults: defaults, appearance: .darkAqua))

        // System Access in full, every line, as it scrolls in the window.
        for (name, trusted) in [("needs-permission", false), ("allowed", true)] {
            for (look, appearance) in looks {
                save("settings-system-access-full-page-\(name)-\(look)", window(
                    SystemAccessSettingsView(controller: model(trusted: trusted).simplifications)
                        .frame(width: detailWidth),
                    size: CGSize(width: detailWidth, height: trusted ? 470 : 740), defaults: defaults,
                    appearance: appearance))
            }
        }

        // The menu bar item on and off, on a light and a dark bar.
        save("menubar-icon", image(MenuBarIconStrip(), size: CGSize(width: 520, height: 120)))

        for url in written { print(url.path) }
    }

    /// A view made of AppKit-backed controls (lists, forms, switches), drawn in a window that
    /// is never put on screen. With no size, the view's own fitting size.
    private static func window(
        _ view: some View, size: CGSize?, defaults: UserDefaults, appearance: NSAppearance.Name
    ) -> NSBitmapImageRep? {
        let root = view
            .environment(\.isRenderingPreview, true)
            // A window that is never on screen is never key, and controls in a window that is
            // not key draw without the accent color. Draw them as the frontmost window does.
            .environment(\.controlActiveState, .key)
            .defaultAppStorage(defaults)
            .frame(width: size?.width, height: size?.height)
            // A real window draws its background behind the content. This one is never on
            // screen, so draw it here, or areas without a background come out transparent.
            .background(Color(nsColor: .windowBackgroundColor))
        let hosting = NSHostingView(rootView: root)
        let fitted = size ?? hosting.fittingSize
        hosting.frame = CGRect(origin: .zero, size: fitted)
        let window = RenderWindow(
            contentRect: CGRect(origin: CGPoint(x: -20000, y: -20000), size: fitted),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = hosting
        // Give SwiftUI a moment to lay out and fill the lists. The window stays off screen.
        for _ in 0..<5 {
            hosting.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.contentView = nil
        return rep
    }

    /// A window that says it is key without ever being on screen, so AppKit controls such as
    /// switches draw in the accent color, as they do in the frontmost window.
    private final class RenderWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    /// A pure SwiftUI view, drawn with `ImageRenderer`.
    private static func image(_ view: some View, size: CGSize, scale: CGFloat = 2) -> NSBitmapImageRep? {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = scale
        guard let cgImage = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: cgImage)
    }
}

/// The menu bar item on and off, on a light and a dark menu bar, at its real size and larger,
/// for `--render-previews`.
private struct MenuBarIconStrip: View {
    var body: some View {
        VStack(spacing: 0) {
            bar(background: Color(white: 0.93), ink: .black)
            bar(background: Color(white: 0.14), ink: .white)
        }
    }

    private func bar(background: Color, ink: Color) -> some View {
        HStack(spacing: 28) {
            item(isOn: true, "Working", ink)
            item(isOn: false, "Waiting for permission, or all off", ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background)
    }

    private func item(isOn: Bool, _ caption: String, _ ink: Color) -> some View {
        HStack(spacing: 8) {
            Image(nsImage: MenuBarIcon.image(isOn: isOn))
                .renderingMode(.template)
            Image(nsImage: MenuBarIcon.image(isOn: isOn))
                .renderingMode(.template)
                .resizable()
                .frame(width: MenuBarIconDrawing.size.width * 2, height: MenuBarIconDrawing.size.height * 2)
            Text(caption).font(.system(size: 11))
        }
        .foregroundStyle(ink)
    }
}
