import Foundation
import Observation

/// What the simplifications did recently, such as each full screen they blocked, kept in
/// memory for Settings, Debugging. It is how someone trying the app can tell a
/// simplification is working.
@MainActor
@Observable
public final class ActivityLog {
    public struct Entry: Sendable, Equatable, Identifiable {
        public let id: Int
        public let date: Date
        public let text: String
    }

    /// The newest first.
    public private(set) var entries: [Entry] = []
    public let limit: Int
    @ObservationIgnored private var nextID = 0

    public init(limit: Int = 50) {
        self.limit = limit
    }

    public func record(_ text: String, at date: Date = Date()) {
        entries.insert(Entry(id: nextID, date: date, text: text), at: 0)
        nextID += 1
        if entries.count > limit { entries.removeLast(entries.count - limit) }
    }
}
