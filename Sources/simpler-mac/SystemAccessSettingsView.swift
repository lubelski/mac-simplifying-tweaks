import SimplerMacCore
import SwiftUI

/// Settings, System Access: whether Simpler Mac has the permission it needs, what that
/// permission lets it do, and the steps to give it, written for someone who has never opened
/// System Settings. macOS calls the permission Accessibility access.
///
/// The **Allow…** button, at the top, is the only thing that asks for it. The app never asks
/// at launch.
struct SystemAccessSettingsView: View {
    let controller: SimplificationController

    /// The steps to give the permission, one per line, with the words the person will see on
    /// screen in bold.
    static let steps = [
        "Click the **Allow…** button at the top of this page.",
        "Your Mac shows a message that says **“Simpler Mac” would like to control this computer using accessibility features.** That is how your Mac words it for every app that asks. Click **Open System Settings**. If no message appears, System Settings opens by itself. Go on to the next step.",
        "The System Settings window opens at a list called **Accessibility**. Find **Simpler Mac** in the list, and click the switch beside it so that it turns on.",
        "Your Mac asks for your password. Type the password you use to log in to this Mac, or use your fingerprint, and click **Modify Settings**.",
        "Come back to this window. The top of this page turns green and says Simpler Mac has the permission it needs. You can close System Settings.",
    ]

    var body: some View {
        Form {
            Section {
                status
            }
            Section {
                Text("Simpler Mac watches for the clicks and key presses that would make your Mac do something confusing, and steps in. For example, when you click a window’s green button, it makes the window bigger instead of letting it cover the whole screen.")
                    .fixedSize(horizontal: false, vertical: true)
                Text("It does not read your files, your email, or your passwords. It does not keep anything you type, and it does not send what you do anywhere.")
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("What this permission lets Simpler Mac do")
            }
            if controller.isTrusted {
                Section {
                    Text("Open System Settings, click **Privacy & Security**, then **Accessibility**, and turn off the switch beside **Simpler Mac**. Its simplifications stop until you turn it on again.")
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text("To take the permission back")
                }
            } else {
                Section {
                    ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.callout.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(Color.accentColor))
                            Text(LocalizedStringKey(step))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("How to give it")
                }
            }
        }
        .formStyle(.grouped)
    }

    /// Whether the permission is given, in a word a glance can take in.
    private var status: some View {
        VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: controller.isTrusted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 30))
                .foregroundStyle(controller.isTrusted ? .green : .orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(controller.isTrusted
                     ? "Simpler Mac has the permission it needs"
                     : "Simpler Mac does not have permission yet")
                    .font(.title3.weight(.semibold))
                Text(controller.isTrusted
                     ? "The simplifications you turn on can work. There is nothing more to do here."
                     : "Until you give it, the simplifications you turn on can’t work. The steps are below.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
            if !controller.isTrusted {
                // The only place that asks for the permission. It sits at the top, so it is
                // in view without scrolling.
                HStack {
                    if controller.hasRequestedPermission {
                        ProgressView()
                            .controlSize(.small)
                        Text("Waiting for the switch beside Simpler Mac to turn on…")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Allow…") { controller.requestPermission() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
