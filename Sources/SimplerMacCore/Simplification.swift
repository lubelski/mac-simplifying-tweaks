import Foundation

/// What a person reads about a simplification: its name, one plain sentence, a short
/// explanation, and, if it helps, a picture.
public struct SimplificationInfo: Sendable, Equatable, Identifiable {
    /// A stable identifier. The switch's preference key is made from it, so never change it
    /// once a simplification has shipped.
    public let id: String
    /// A short name, such as "Block full screen".
    public let name: String
    /// One sentence a person who is not technical understands.
    public let summary: String
    /// Two or three plain sentences: what used to happen, what happens now, and how to get
    /// the old behavior back.
    public let explanation: String
    /// A drawing that shows the change, or nil when words are enough.
    public let picture: SimplificationPicture?
    /// Whether the simplification can only work once the person allows system access
    /// (Accessibility access, in System Settings).
    public let needsAccessibility: Bool
    /// Whether the switch is on before the person has ever touched it. Block full screen
    /// starts on. A simplification that changes a macOS setting starts off, so the app changes
    /// nothing the person did not choose.
    public let isOnByDefault: Bool

    public init(
        id: String, name: String, summary: String, explanation: String,
        picture: SimplificationPicture? = nil, needsAccessibility: Bool, isOnByDefault: Bool
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.explanation = explanation
        self.picture = picture
        self.needsAccessibility = needsAccessibility
        self.isOnByDefault = isOnByDefault
    }
}

/// A drawing that shows what a simplification changes. The app draws each case in SwiftUI
/// (`SimplificationPictureView`), so renders show it. To add one, add a case here and its
/// drawing there.
public enum SimplificationPicture: String, Sendable, Equatable, CaseIterable {
    /// Before: a window fills the whole screen and hides everything else. Now: the green
    /// button makes the window bigger, and the menu bar and the Dock stay in view.
    case windowGrowsInsteadOfFullScreen

    /// What the picture shows, in words, for VoiceOver.
    public var description: String {
        switch self {
        case .windowGrowsInsteadOfFullScreen:
            "Before, a window covered the whole screen. Now the window grows from its old size to fill the space, and the menu bar and the Dock stay in view."
        }
    }
}

/// One change to how the Mac behaves, with an on and off switch.
///
/// Every simplification is this one kind of thing. The app lists them all the same way,
/// stores one switch per simplification, and starts and stops them through
/// `SimplificationController`. A simplification only does its work between `start()` and
/// `stop()`. To add one, write one type that conforms, and add it to the app's
/// `SimplificationRegistry`.
@MainActor
public protocol Simplification: AnyObject {
    /// The name and sentences, available without making the simplification, for lists and
    /// previews.
    static var info: SimplificationInfo { get }
    init(context: SimplificationContext)
    /// Begins the simplification's work. Called only while its switch is on and, if it needs
    /// it, system access is allowed. Called again after a `stop()`.
    func start()
    /// Ends the simplification's work and puts back anything it holds, such as an event tap.
    func stop()
}

/// What the app hands every simplification when it makes one.
public struct SimplificationContext: Sendable {
    /// Notes something the simplification did, such as a full screen it blocked, for
    /// Settings, Debugging. Call it on the main actor.
    public let record: @MainActor @Sendable (String) -> Void

    public init(record: @escaping @MainActor @Sendable (String) -> Void) {
        self.record = record
    }

    /// A context that notes nothing, for previews and tests.
    public static let silent = SimplificationContext(record: { _ in })
}

extension Simplification {
    public var info: SimplificationInfo { Self.info }
}

/// Where a simplification stands, as the menu and Settings show it.
public enum SimplificationStatus: Sendable, Equatable {
    /// Its switch is off.
    case off
    /// Its switch is on, and it waits for system access before it can work.
    case waitingForPermission
    /// Its switch is on and it is working.
    case on

    public static func of(isEnabled: Bool, needsAccessibility: Bool, isTrusted: Bool) -> SimplificationStatus {
        guard isEnabled else { return .off }
        return needsAccessibility && !isTrusted ? .waitingForPermission : .on
    }

    /// Whether the simplification should be running.
    public var runs: Bool { self == .on }
}
