import AppKit
import SwiftUI

/// The floating helper's content. While guiding, it shows a picture of the row the person
/// looks for in System Settings' list, this app's icon and name with a switch that flips on,
/// and one line that says so. Under it, the icon again, to drag into the list if the app is
/// not there. When access is given, a large check mark.
///
/// It names nothing macOS shows except the app's own name as the list shows it, so it reads
/// right whatever macOS calls the page.
struct AccessHelperView: View {
    static let size = CGSize(width: 420, height: 212)

    let success: Bool
    /// The app's name as System Settings lists it: its file name.
    let listedName: String
    let icon: NSImage
    let bundleURL: URL
    /// Draws the switch on or off and holds it there, for `--render-previews`. Nil animates.
    var frozenSwitch: Bool?
    var onDragChange: (Bool) -> Void = { _ in }

    var body: some View {
        ZStack {
            if success {
                successContent
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else {
                hintContent
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: success)
        .padding(18)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private var hintContent: some View {
        VStack(spacing: 12) {
            SwitchRowPicture(name: listedName, icon: icon, frozen: frozenSwitch)
            Text("Turn on the switch next to \(listedName)")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack(spacing: 12) {
                AppDragSource(url: bundleURL, icon: icon, onDragChange: onDragChange)
                    .frame(width: 52, height: 52)
                    .help("Drag into the list")
                Text("or drag me into the list")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Image(systemName: "hand.draw")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
    }

    private var successContent: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.white, .green)
            Text("All set")
                .font(.title.weight(.semibold))
            Text("Simpler Mac can help now.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A picture of the row to look for: the app's icon and name, and a switch that turns on
/// under a pointing hand, over and over. It is a drawing, not a control.
private struct SwitchRowPicture: View {
    let name: String
    let icon: NSImage
    let frozen: Bool?
    @State private var on = false

    var body: some View {
        let isOn = frozen ?? on
        HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 32, height: 32)
            Text(name)
                .font(.body)
                .lineLimit(1)
            Spacer(minLength: 8)
            PictureSwitch(isOn: isOn)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "hand.point.up.left.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.primary)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                        .scaleEffect(isOn ? 0.85 : 1, anchor: .topLeading)
                        .offset(x: 14, y: 20)
                }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.06)))
        .padding(.trailing, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A picture of \(name) in the list, with its switch turning on")
        .task(id: frozen == nil) {
            guard frozen == nil else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(on ? 1.6 : 1.1))
                withAnimation(.spring(duration: 0.35)) { on.toggle() }
            }
        }
    }
}

/// A drawn switch in the shape of a macOS switch, with a glow while it is off to draw the eye.
private struct PictureSwitch: View {
    let isOn: Bool

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? Color.accentColor : Color.primary.opacity(0.18))
            Circle()
                .fill(.white)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                .padding(2)
        }
        .frame(width: 38, height: 22)
        .background(
            Capsule()
                .stroke(Color.accentColor.opacity(isOn ? 0 : 0.55), lineWidth: 3)
                .padding(-4))
    }
}

/// The app's icon, which the person can drag into System Settings' list as they would drag
/// the app from Finder. AppKit, since SwiftUI's drag gives no way to know when a drag ends,
/// and the panel lets the drop through while one is under way.
///
/// The pasteboard carries the bundle as a file URL and as a file name list, as a drag from
/// Finder does. PermissionFlow found System Settings takes the drop more reliably that way.
private struct AppDragSource: NSViewRepresentable {
    let url: URL
    let icon: NSImage
    let onDragChange: (Bool) -> Void

    func makeNSView(context: Context) -> AppDragSourceView {
        AppDragSourceView(url: url, icon: icon, onDragChange: onDragChange)
    }

    func updateNSView(_ view: AppDragSourceView, context: Context) {
        view.onDragChange = onDragChange
    }
}

final class AppDragSourceView: NSView, NSDraggingSource {
    private let url: URL
    private let icon: NSImage
    var onDragChange: (Bool) -> Void
    private var mouseDownPoint: NSPoint?

    init(url: URL, icon: NSImage, onDragChange: @escaping (Bool) -> Void) {
        self.url = url
        self.icon = icon
        self.onDragChange = onDragChange
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Simpler Mac. Drag into the list.")
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        icon.draw(in: bounds)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - start.x, point.y - start.y) > 3 else { return }
        mouseDownPoint = nil
        let item = NSDraggingItem(pasteboardWriter: AppBundlePasteboardWriter(url: url))
        item.setDraggingFrame(bounds, contents: icon)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownPoint = nil
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        onDragChange(true)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragChange(false)
    }
}

/// The app bundle on the pasteboard, as a file URL and as Finder's file name list.
private final class AppBundlePasteboardWriter: NSObject, NSPasteboardWriting {
    private static let filenames = NSPasteboard.PasteboardType("NSFilenamesPboardType")
    private let url: URL

    init(url: URL) { self.url = url }

    func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        [.fileURL, Self.filenames, .string]
    }

    func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        switch type {
        case .fileURL: url.absoluteString
        case Self.filenames: [url.path]
        case .string: url.path
        default: nil
        }
    }
}
