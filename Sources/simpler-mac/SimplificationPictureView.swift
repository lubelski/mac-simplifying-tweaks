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
            case .windowsStayOnDesktopClick: DesktopClickPicture()
            case .cornersDoNothing: CornersPicture()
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
        BeforeNowPanel(caption: caption, crossed: crossed, screen: screen)
    }
}

/// One half of a before and now picture: a small screen, and a caption under it with a red
/// cross or a green tick. The screen is drawn at `screenSize` and scaled to the width the page
/// gives it, up to `largestWidth`, so the picture grows with the Settings window.
private struct BeforeNowPanel<Screen: View>: View {
    /// The size each screen is drawn at, before it is scaled.
    static var screenSize: CGSize { CGSize(width: 184, height: 115) }
    /// The widest a screen is shown, so a picture in a very wide window stays a picture.
    static var largestWidth: CGFloat { 340 }

    let caption: String
    let crossed: Bool
    let screen: Screen

    init(caption: String, crossed: Bool, @ViewBuilder screen: () -> Screen) {
        self.caption = caption
        self.crossed = crossed
        self.screen = screen()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScaledDrawing(size: Self.screenSize) { screen }
            Label {
                Text(caption)
            } icon: {
                Image(systemName: crossed ? "xmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(crossed ? .red : .green)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: Self.largestWidth)
    }
}

/// Draws its content at a fixed size and scales all of it, lines and pointer included, to the
/// width it is given, keeping its shape.
private struct ScaledDrawing<Content: View>: View {
    let size: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        Color.clear
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                GeometryReader { geometry in
                    content
                        .frame(width: size.width, height: size.height)
                        .scaleEffect(geometry.size.width / size.width, anchor: .topLeading)
                }
            }
    }
}

/// A screen with one window, and a pointer on its green button. With the menu bar and the
/// Dock, the window fills the space between them, with a dashed outline where it was before it
/// grew. Without them, the window fills the screen edge to edge.
private struct MiniScreen: View {
    let showsMenuBarAndDock: Bool

    fileprivate static let desktop = LinearGradient(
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

/// A small desktop with a menu bar and a Dock, for the pictures below.
private struct MiniDesktop<Content: View>: View {
    @ViewBuilder let content: (CGSize) -> Content

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                MiniScreen.desktop
                Rectangle()
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.85))
                    .frame(height: 7)
                content(size)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1))
    }
}

/// The pointer, clicking: an arrow with a small ring where it clicks.
private struct ClickingPointer: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .strokeBorder(Color.white, lineWidth: 1.5)
                .frame(width: 14, height: 14)
                .offset(x: -7, y: -7)
            Image(systemName: "cursorarrow")
                .font(.system(size: 13))
                .foregroundStyle(.black)
                .shadow(color: .white, radius: 0.5)
                .offset(x: -3, y: -2)
        }
    }
}

/// Two small screens. Before: a click on the desktop picture pushed both windows to the edges
/// of the screen, so only their edges show. Now: the windows stay where they were.
private struct DesktopClickPicture: View {
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            BeforeNowPanel(caption: "Before: a click on the desktop pushed the windows away", crossed: true) {
                screen(pushedAside: true)
            }
            BeforeNowPanel(caption: "Now: the windows stay where they are", crossed: false) {
                screen(pushedAside: false)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func screen(pushedAside: Bool) -> some View {
        MiniDesktop { size in
            let window = CGSize(width: size.width * 0.42, height: size.height * 0.48)
            MiniWindow(highlightsGreen: false)
                .frame(width: window.width, height: window.height)
                .offset(x: pushedAside ? -window.width + 8 : size.width * 0.08, y: size.height * 0.16)
            MiniWindow(highlightsGreen: false)
                .frame(width: window.width, height: window.height)
                .offset(x: pushedAside ? size.width - 8 : size.width * 0.38, y: size.height * 0.34)
            ClickingPointer()
                .offset(x: size.width * 0.62, y: size.height * 0.2)
        }
    }
}

/// Two small screens with the pointer in a corner. Before: each corner did something, such
/// as spread out the windows. Now: the corners do nothing.
private struct CornersPicture: View {
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            BeforeNowPanel(caption: "Before: a corner made something happen", crossed: true) {
                screen(active: true)
            }
            BeforeNowPanel(caption: "Now: the corners do nothing", crossed: false) {
                screen(active: false)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func screen(active: Bool) -> some View {
        MiniDesktop { size in
            let alignments: [Alignment] = [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]
            ForEach(alignments.indices, id: \.self) { index in
                corner(active: active)
                    .frame(width: size.width, height: size.height, alignment: alignments[index])
            }
            Image(systemName: "cursorarrow")
                .font(.system(size: 13))
                .foregroundStyle(.black)
                .shadow(color: .white, radius: 0.5)
                .offset(x: size.width - 16, y: 12)
            if active {
                // What the corner did: every window spread out across the screen.
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { _ in
                        MiniWindow(highlightsGreen: false).frame(width: 40, height: 28)
                    }
                }
                .frame(width: size.width, height: size.height)
            }
        }
    }

    private func corner(active: Bool) -> some View {
        Circle()
            .fill(active ? Color.yellow.opacity(0.9) : Color.white.opacity(0.35))
            .overlay {
                Image(systemName: active ? "bolt.fill" : "nosign")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(active ? Color.black : Color.white)
            }
            .frame(width: 18, height: 18)
            .padding(4)
    }
}
