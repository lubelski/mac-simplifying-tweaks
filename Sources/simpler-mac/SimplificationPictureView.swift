import SimplerMacCore
import SwiftUI

/// Draws a `SimplificationPicture` in SwiftUI shapes, so it scales, follows light and dark,
/// and shows in `--render-previews`.
struct SimplificationPictureView: View {
    let picture: SimplificationPicture

    var body: some View {
        Group {
            switch picture {
            case .windowGrowsInsteadOfFullScreen: WindowGrowsPicture()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(picture.description)
    }
}

/// Two small screens side by side. Before: the green button made one window cover the whole
/// screen. Now: the window grows into the space between the menu bar and the Dock.
private struct WindowGrowsPicture: View {
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            panel(caption: "Before: the window covers everything", crossed: true) {
                MiniScreen(showsMenuBarAndDock: false)
            }
            panel(caption: "Now: the window grows, and the menu bar and Dock stay", crossed: false) {
                MiniScreen(showsMenuBarAndDock: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func panel(caption: String, crossed: Bool, @ViewBuilder screen: () -> some View) -> some View {
        VStack(spacing: 6) {
            screen()
                .frame(width: 184, height: 115)
            Label {
                Text(caption)
            } icon: {
                Image(systemName: crossed ? "xmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(crossed ? .red : .green)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 184, alignment: .leading)
        }
    }
}

/// A screen with one window, and a pointer on its green button. With the menu bar and the
/// Dock, the window fills the space between them, with a dashed outline where it was before it
/// grew. Without them, the window fills the screen edge to edge.
private struct MiniScreen: View {
    let showsMenuBarAndDock: Bool

    private static let desktop = LinearGradient(
        colors: [Color(red: 0.42, green: 0.66, blue: 0.86), Color(red: 0.25, green: 0.48, blue: 0.72)],
        startPoint: .top, endPoint: .bottom)

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Self.desktop
                if showsMenuBarAndDock {
                    // The menu bar.
                    Rectangle()
                        .fill(Color(nsColor: .windowBackgroundColor).opacity(0.85))
                        .frame(height: 7)
                    // The window that grew, filling the space between the menu bar and the
                    // Dock.
                    MiniWindow(highlightsGreen: true)
                        .frame(width: size.width - 8, height: size.height - 31)
                        .offset(x: 4, y: 10)
                    // Where the window was before it grew.
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                        .frame(width: size.width * 0.45, height: size.height * 0.42)
                        .offset(x: size.width * 0.3, y: size.height * 0.3)
                    // The Dock.
                    dock
                        .frame(width: size.width, height: size.height - 3, alignment: .bottom)
                } else {
                    MiniWindow(highlightsGreen: true)
                        .frame(width: size.width, height: size.height)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1))
    }

    private var dock: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill([Color.orange, .green, .pink, .yellow, .purple][index].opacity(0.9))
                    .frame(width: 8, height: 8)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 4).fill(Color(nsColor: .windowBackgroundColor).opacity(0.85)))
    }
}

/// A window: a title bar with its three buttons, and a few lines of content.
private struct MiniWindow: View {
    /// Rings the green button and points at it.
    let highlightsGreen: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                Circle().fill(Color.red).frame(width: 5, height: 5)
                Circle().fill(Color.yellow).frame(width: 5, height: 5)
                Circle().fill(Color.green).frame(width: 5, height: 5)
                    .overlay {
                        if highlightsGreen {
                            Circle().strokeBorder(Color.primary, lineWidth: 1).frame(width: 9, height: 9)
                        }
                    }
            }
            .padding(.horizontal, 5)
            .frame(height: 10)
            Rectangle().fill(Color.secondary.opacity(0.3)).frame(height: 0.5)
            VStack(alignment: .leading, spacing: 4) {
                ForEach([0.8, 0.6, 0.7, 0.4], id: \.self) { fraction in
                    GeometryReader { geometry in
                        Capsule()
                            .fill(Color.secondary.opacity(0.35))
                            .frame(width: geometry.size.width * fraction, height: 3)
                    }
                    .frame(height: 3)
                }
            }
            .padding(6)
            Spacer(minLength: 0)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(alignment: .topLeading) {
            if highlightsGreen {
                Image(systemName: "cursorarrow")
                    .font(.system(size: 11))
                    .foregroundStyle(.black)
                    .shadow(color: .white, radius: 0.5)
                    .offset(x: 18, y: 6)
            }
        }
        .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
    }
}
