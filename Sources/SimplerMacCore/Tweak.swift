import Foundation

/// What a person reads about a tweak: its name and one plain sentence.
public struct TweakInfo: Sendable, Equatable, Identifiable {
    /// A stable identifier. The switch's preference key is made from it, so never change it
    /// once a tweak has shipped.
    public let id: String
    /// A short name, such as "Block full screen".
    public let name: String
    /// One sentence a person who is not technical understands.
    public let summary: String
    /// Whether the tweak can only work once the person allows Accessibility access.
    public let needsAccessibility: Bool

    public init(id: String, name: String, summary: String, needsAccessibility: Bool) {
        self.id = id
        self.name = name
        self.summary = summary
        self.needsAccessibility = needsAccessibility
    }
}

/// One change to how the Mac behaves, with an on and off switch.
///
/// Every tweak is this one kind of thing. The app lists them all the same way, stores one
/// switch per tweak, and starts and stops them through `TweakController`. A tweak only does
/// its work between `start()` and `stop()`. To add a tweak, write one type that conforms,
/// and add it to the app's `TweakRegistry`.
@MainActor
public protocol Tweak: AnyObject {
    /// The name and sentence, available without making the tweak, for lists and previews.
    static var info: TweakInfo { get }
    init(context: TweakContext)
    /// Begins the tweak's work. Called only while its switch is on and, if it needs it,
    /// Accessibility access is allowed. Called again after a `stop()`.
    func start()
    /// Ends the tweak's work and puts back anything it holds, such as an event tap.
    func stop()
}

/// What the app hands every tweak when it makes one.
public struct TweakContext: Sendable {
    /// Notes something the tweak did, such as a full screen it blocked, for Settings,
    /// Debugging. Call it on the main actor.
    public let record: @MainActor @Sendable (String) -> Void

    public init(record: @escaping @MainActor @Sendable (String) -> Void) {
        self.record = record
    }

    /// A context that notes nothing, for previews and tests.
    public static let silent = TweakContext(record: { _ in })
}

extension Tweak {
    public var info: TweakInfo { Self.info }
}

/// Where a tweak stands, as the menu and Settings show it.
public enum TweakStatus: Sendable, Equatable {
    /// Its switch is off.
    case off
    /// Its switch is on, and it waits for Accessibility access before it can work.
    case waitingForPermission
    /// Its switch is on and it is working.
    case on

    public static func of(isEnabled: Bool, needsAccessibility: Bool, isTrusted: Bool) -> TweakStatus {
        guard isEnabled else { return .off }
        return needsAccessibility && !isTrusted ? .waitingForPermission : .on
    }

    /// Whether the tweak should be running.
    public var runs: Bool { self == .on }
}
