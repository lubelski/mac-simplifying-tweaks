import AppKit
import MacSimplifyingTweaksCore
import SwiftUI

/// One tweak: its name, its sentence, its switch, and a word when it waits for permission.
/// The menu panel and Settings, Tweaks both list tweaks with this row.
struct TweakRow: View {
    let info: TweakInfo
    let controller: TweakController

    var body: some View {
        let status = controller.status(of: info.id)
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(info.name)
                    .font(.body.weight(.semibold))
                Text(info.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if status == .waitingForPermission {
                    Label("Waiting for permission", systemImage: "hourglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 8)
            Toggle(info.name, isOn: Binding(
                get: { controller.isEnabled(info.id) },
                set: { controller.setEnabled(info.id, $0) }))
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

/// Says plainly that the app needs Accessibility access, and has the button that asks.
/// Shown only while a tweak waits for it.
struct PermissionCallout: View {
    let controller: TweakController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("Simpler Mac needs your permission")
                    .font(.body.weight(.semibold))
            } icon: {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(.orange)
            }
            Text(controller.hasRequestedPermission
                 ? "In the list that opened, turn on Simpler Mac. It starts working as soon as you do."
                 : "To keep windows from filling the screen, it needs to see your clicks and key presses. Click Allow, then turn on Simpler Mac in the list that opens.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                if controller.hasRequestedPermission {
                    Button("Open System Settings…") {
                        SystemAccessibilityPermission.openSystemSettings()
                    }
                } else {
                    Button("Allow…") { controller.requestPermission() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.12)))
    }
}
