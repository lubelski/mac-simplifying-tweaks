import AppKit
import MacSimplifyingTweaksCore
import SwiftUI

/// `--render-previews <folder>`: draws the menu panel and each Settings section offscreen
/// with stand-in tweaks, writes PNG files, and exits. It never shows a window, never takes
/// focus, never starts a tweak, and never reads or writes the real preferences.
@MainActor
enum PreviewRenderer {
    static let argument = "--render-previews"

    /// A stand-in for a real tweak: the same name and sentence, and a start and stop that do
    /// nothing.
    private final class PreviewTweak: Tweak {
        nonisolated(unsafe) static var current: TweakInfo?
        static var info: TweakInfo { current! }
        private let shown: TweakInfo
        var info: TweakInfo { shown }
        required init(context: TweakContext) { shown = Self.current! }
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

        let suite = "dev.lubelski.mac-simplifying-tweaks.preview"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        func model(trusted: Bool, off: Set<String> = [], asked: Bool = false, activity: [String] = []) -> AppModel {
            defaults.removePersistentDomain(forName: suite)
            let tweaks: [any Tweak] = TweakRegistry.all.map { type in
                PreviewTweak.current = type.info
                return PreviewTweak(context: .silent)
            }
            let controller = TweakController(tweaks: tweaks, permission: StandInPermission(trusted: trusted), defaults: defaults)
            for id in off { controller.setEnabled(id, false) }
            if asked { controller.requestPermission() }
            let log = ActivityLog()
            let start = Calendar.current.date(bySettingHour: 10, minute: 4, second: 0, of: Date())!
            for (offset, text) in activity.enumerated() {
                log.record(text, at: start.addingTimeInterval(Double(offset) * 95))
            }
            return AppModel(tweaks: controller, log: log, updater: .unavailable())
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
        let fullscreen = BlockFullscreenTweak.info.id

        // The menu panel: before access is allowed, after the Allow button, working, and
        // with the switch off.
        let panels: [(String, AppModel)] = [
            ("panel-needs-permission", model(trusted: false)),
            ("panel-after-allow-pressed", model(trusted: false, asked: true)),
            ("panel-working", model(trusted: true)),
            ("panel-switch-off", model(trusted: true, off: [fullscreen])),
        ]
        for (name, panelModel) in panels {
            for (look, appearance) in looks {
                save("\(name)-\(look)", window(MenuPanel(model: panelModel).fixedSize(), size: nil, defaults: defaults, appearance: appearance))
            }
        }

        let placeholderBuild = BuildInfo(
            version: "0.1", build: "12", commit: "0a1b2c3", signing: "Signed with a certificate from team TEAM000000")

        // Settings, each section, dark. Tweaks also before access is allowed, and light.
        let sample = [
            "Zoomed a window in Safari in place of full screen.",
            "Blocked the full screen shortcut in Notes.",
            "Brought Preview back out of full screen.",
        ]
        let settings: [(String, SettingsSection, AppModel, [(String, NSAppearance.Name)])] = [
            ("settings-general", .general, model(trusted: true), [("dark", .darkAqua)]),
            ("settings-tweaks", .tweaks, model(trusted: true), looks),
            ("settings-tweaks-needs-permission", .tweaks, model(trusted: false), looks),
            ("settings-experiments", .experiments, model(trusted: true), [("dark", .darkAqua)]),
            ("settings-debugging", .debugging, model(trusted: true, activity: sample), [("dark", .darkAqua)]),
        ]
        for (name, section, settingsModel, styles) in settings {
            for (look, appearance) in styles {
                defaults.set(section.rawValue, forKey: SettingsRootView.selectedSectionKey)
                save("\(name)-\(look)", window(
                    SettingsRootView(model: settingsModel, previewBuild: placeholderBuild),
                    size: SettingsRootView.size, defaults: defaults,
                    appearance: appearance))
            }
        }

        // General as a release build shows it, with the Updates group.
        let detailWidth = SettingsRootView.size.width - SettingsRootView.sidebarWidth
        save("settings-general-release-build-dark", window(
            GeneralSettingsView(updater: .unavailable(), showsUpdatesForPreview: true).frame(width: detailWidth),
            size: CGSize(width: detailWidth, height: 360), defaults: defaults, appearance: .darkAqua))

        // The menu bar item's two looks, on a light and a dark bar.
        save("menubar-icon", image(MenuBarIconStrip(), size: CGSize(width: 360, height: 88)))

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

/// The menu bar item as it looks working and while it needs permission, on a light and a dark
/// menu bar, for `--render-previews`.
private struct MenuBarIconStrip: View {
    var body: some View {
        VStack(spacing: 0) {
            bar(background: Color(white: 0.93), ink: .black)
            bar(background: Color(white: 0.14), ink: .white)
        }
    }

    private func bar(background: Color, ink: Color) -> some View {
        HStack(spacing: 28) {
            item("checkmark.shield", "Working", ink)
            item("exclamationmark.shield", "Needs permission", ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background)
    }

    private func item(_ symbol: String, _ caption: String, _ ink: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 15))
            Text(caption).font(.system(size: 11))
        }
        .foregroundStyle(ink)
    }
}
