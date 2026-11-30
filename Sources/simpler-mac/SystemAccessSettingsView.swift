import SimplerMacCore
import SwiftUI

/// Settings, System Access: whether Simpler Mac has the permission it needs, in a picture and a
/// sentence, and one button that shows the person where to give it. macOS calls the
/// permission Accessibility access, and on macOS 27 lists it under a page called Device
/// Control and Data Access. This page names neither: the button opens that page and the
/// floating helper (`AccessHelper`) points at the switch.
///
/// The button is the only thing that asks for the permission. The app never asks at launch.
struct SystemAccessSettingsView: View {
    let controller: SimplificationController
    let helper: AccessHelper
    /// Opens the details below the status, for `--render-previews`.
    var showsDetails = false
    @State private var detailsShown: Bool?
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Form {
            Section {
                status
            }
            Section {
                DisclosureGroup(isExpanded: Binding(
                    get: { detailsShown ?? showsDetails },
                    set: { detailsShown = $0 })) {
                    details
                } label: {
                    Text("What Simpler Mac can and can’t see")
                }
            }
        }
        .formStyle(.grouped)
    }

    /// The app's icon with a badge, a sentence, and while the permission is missing, the
    /// button.
    private var status: some View {
        let trusted = controller.isTrusted
        return VStack(spacing: 14) {
            AppIconWithBadge(trusted: trusted)
            VStack(spacing: 6) {
                Text(trusted ? "Simpler Mac has the permission it needs" : "Simpler Mac needs your permission")
                    .font(.title2.weight(.semibold))
                Text(trusted
                     ? "The simplifications you turn on can work. There is nothing more to do here."
                     : "With it, Simpler Mac can step in when a click or a key would make your Mac do something confusing.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            if !trusted {
                Button {
                    helper.start(showSettings: { openSettings() })
                } label: {
                    Text(controller.hasRequestedPermission ? "Show Me Again" : "Show Me Where")
                        .frame(minWidth: 180)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                if controller.hasRequestedPermission {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Waiting for you to turn on the switch…")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    @ViewBuilder private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Simpler Mac watches for the clicks and key presses that would make your Mac do something confusing, and steps in. For example, when you click a window’s green button, it makes the window bigger instead of letting it cover the whole screen.")
            Text("It does not read your files, your email, or your passwords. It does not keep anything you type, and it does not send what you do anywhere.")
            if controller.isTrusted {
                Text("To take the permission back, turn off the switch beside Simpler Mac in System Settings. Its simplifications stop until you turn it on again.")
                Button("Open System Settings") { SystemAccessibilityPermission.openSystemSettings() }
                    .buttonStyle(.link)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 6)
    }
}

/// The app's icon, large, with a green check mark or an orange exclamation mark on its corner.
private struct AppIconWithBadge: View {
    let trusted: Bool

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: 96, height: 96)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white, trusted ? Color.green : Color.orange)
                    .background(Circle().fill(Color(nsColor: .windowBackgroundColor)).padding(1))
                    .offset(x: 6, y: 4)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(trusted ? "Permission given" : "Permission not given yet")
    }
}
