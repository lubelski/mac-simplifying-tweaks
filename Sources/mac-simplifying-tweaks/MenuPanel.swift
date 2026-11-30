import AppKit
import MacSimplifyingTweaksCore
import SwiftUI

/// The panel that opens from the menu bar item: the tweaks, each with its switch, and the
/// way to Settings and updates.
struct MenuPanel: View {
    let model: AppModel
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(AppName.display)
                .font(.headline)
            if model.tweaks.needsPermission {
                PermissionCallout(controller: model.tweaks)
            }
            ForEach(model.tweaks.infos) { info in
                TweakRow(info: info, controller: model.tweaks)
            }
            Divider()
            VStack(spacing: 0) {
                PanelButton(title: "Settings…") {
                    dismiss()
                    // An accessory app is not active, so its window would open behind the app
                    // in front. The person asked for it, so bring the app forward.
                    NSApp.activate()
                    openSettings()
                }
                if model.updater.isAvailable {
                    PanelButton(title: "Check for Updates…") {
                        dismiss()
                        NSApp.activate()
                        model.updater.checkForUpdates()
                    }
                    .disabled(!model.updater.canCheck)
                }
                PanelButton(title: "Quit \(AppName.display)") {
                    NSApp.terminate(nil)
                }
            }
            .padding(.horizontal, -8)
        }
        .padding(16)
        .frame(width: 340)
    }
}

/// A full-width row that acts like a menu item, highlighted under the pointer.
private struct PanelButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isEnabled ? .primary : .secondary)
        .background(RoundedRectangle(cornerRadius: 6).fill(hovering && isEnabled ? Color.primary.opacity(0.1) : .clear))
        .onHover { hovering = $0 }
    }
}
