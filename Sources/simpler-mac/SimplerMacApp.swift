import AppKit
import SimplerMacCore
import SwiftUI

/// The app's scenes: the menu bar item with its panel, and Settings. Started from
/// `main.swift`, which handles `--render-previews` first.
struct SimplerMacApp: App {
    @State private var model = AppModel.live()

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: model)
        } label: {
            // The app icon's switch: on while a simplification is working, off while nothing
            // is, such as while the app waits for system access.
            Image(nsImage: MenuBarIcon.image(isOn: model.simplifications.isWorking))
                .accessibilityLabel(model.simplifications.needsPermission
                                    ? "\(AppName.display), needs your permission" : AppName.display)
                .help(AppName.display)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsRootView(model: model)
        }
        // The window can be resized, down to the smallest size the content allows.
        .windowResizability(.contentMinSize)
        .defaultSize(SettingsRootView.size)
    }
}
