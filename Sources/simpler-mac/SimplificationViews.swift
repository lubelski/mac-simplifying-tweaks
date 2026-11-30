import AppKit
import SimplerMacCore
import SwiftUI

/// One simplification: its name, its sentence, its switch, and a word when it waits for
/// system access. The menu panel lists simplifications with this row as it is. Settings,
/// Simplifications lists them with the same row, with the explanation and picture below.
struct SimplificationRow: View {
    let info: SimplificationInfo
    let controller: SimplificationController
    /// Shows the explanation and the picture under the sentence, in Settings.
    var showsExplanation = false

    var body: some View {
        let status = controller.status(of: info.id)
        VStack(alignment: .leading, spacing: 10) {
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
            if showsExplanation {
                Text(info.explanation)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                if let picture = info.picture {
                    SimplificationPictureView(picture: picture)
                }
            }
        }
    }
}

/// Says plainly in the menu panel that Simpler Mac needs the person's permission, and sends
/// them to Settings, System Access, which explains it and has the button that asks. Shown
/// only while a simplification waits for it.
struct SystemAccessNeededCallout: View {
    /// Opens Settings at System Access.
    let showSystemAccess: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("Simpler Mac needs your permission")
                    .font(.body.weight(.semibold))
            } icon: {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(.orange)
            }
            Text("Until you give it, some of the simplifications you turned on can’t work. It takes a minute, and Settings shows you each step.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Show Me How…", action: showSystemAccess)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.12)))
    }
}

/// The menu bar item: the app icon's switch, on while a simplification is working and off
/// while nothing is, drawn as a template so the menu bar colors it. See `MenuBarIconDrawing`.
enum MenuBarIcon {
    static func image(isOn: Bool) -> NSImage {
        let image = NSImage(size: MenuBarIconDrawing.size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            MenuBarIconDrawing.draw(in: context, isOn: isOn)
            return true
        }
        image.isTemplate = true
        return image
    }
}
