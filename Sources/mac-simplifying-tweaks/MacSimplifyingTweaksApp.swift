import AppKit
import MacSimplifyingTweaksCore
import SwiftUI

/// The app's scenes: the menu bar item with its panel, and Settings. Started from
/// `main.swift`, which handles `--render-previews` first.
struct MacSimplifyingTweaksApp: App {
    @State private var model = AppModel.live()

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: model)
        } label: {
            // A shield for a Mac kept simple, with a mark that says when it needs the person.
            Image(systemName: model.tweaks.needsPermission ? "exclamationmark.shield" : "checkmark.shield")
                .accessibilityLabel(model.tweaks.needsPermission ? "\(AppName.display), needs permission" : AppName.display)
                .help(AppName.display)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsRootView(model: model)
        }
    }
}
