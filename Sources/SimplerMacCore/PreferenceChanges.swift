import Foundation

/// One macOS preference: a key in another app's preferences domain, such as the Dock's
/// `wvous-tl-corner` in `com.apple.dock`.
public struct PreferenceKey: Hashable, Codable, Sendable, CustomStringConvertible {
    public let domain: String
    public let key: String

    public init(_ domain: String, _ key: String) {
        self.domain = domain
        self.key = key
    }

    public var description: String { "\(domain) \(key)" }

    /// The global domain, which every app reads: `defaults -g`, or `NSGlobalDomain`. The
    /// app's store reads and writes it as `kCFPreferencesAnyApplication`.
    public static let globalDomain = "NSGlobalDomain"
}

/// A preference's value. Only the kinds these settings use. A value of a kind not listed
/// here is never written over, since it could not be put back exactly.
public enum PreferenceValue: Hashable, Codable, Sendable, CustomStringConvertible {
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    /// A list of values of the kinds above, such as the Apple menu's list of allowed items.
    case array([PreferenceValue])

    /// Reads a value as `CFPreferences` returns it. A Boolean stays a Boolean, so it is put
    /// back as one. An array reads when every item in it does. Nil for any other kind, such
    /// as a dictionary or data.
    public init?(propertyList value: Any) {
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                self = .bool(number.boolValue)
            } else if CFNumberIsFloatType(number) {
                self = .double(number.doubleValue)
            } else {
                self = .int(number.intValue)
            }
        } else if let string = value as? String {
            self = .string(string)
        } else if let items = value as? [Any] {
            var values: [PreferenceValue] = []
            for item in items {
                guard let value = PreferenceValue(propertyList: item) else { return nil }
                values.append(value)
            }
            self = .array(values)
        } else {
            return nil
        }
    }

    /// The value to hand to `CFPreferences`, of the same kind it was read as.
    public var propertyList: Any {
        switch self {
        case .bool(let value): NSNumber(value: value)
        case .int(let value): NSNumber(value: value)
        case .double(let value): NSNumber(value: value)
        case .string(let value): value
        case .array(let values): values.map(\.propertyList) as NSArray
        }
    }

    /// Whether two values mean the same to the app that reads them. `defaults write -int 0`
    /// and System Settings' Boolean false are the same setting, so numbers and Booleans
    /// compare by number. Two arrays mean the same when they hold items that mean the same,
    /// in the same order.
    public func means(_ other: PreferenceValue) -> Bool {
        if case .array(let left) = self, case .array(let right) = other {
            return left.count == right.count && zip(left, right).allSatisfy { $0.means($1) }
        }
        switch (number, other.number) {
        case let (left?, right?): return left == right
        default: return self == other
        }
    }

    private var number: Double? {
        switch self {
        case .bool(let value): value ? 1 : 0
        case .int(let value): Double(value)
        case .double(let value): value
        case .string, .array: nil
        }
    }

    public var description: String {
        switch self {
        case .bool(let value): "\(value)"
        case .int(let value): "\(value)"
        case .double(let value): "\(value)"
        case .string(let value): "\"\(value)\""
        case .array(let values): "[\(values.map(\.description).joined(separator: ", "))]"
        }
    }
}

/// Reads and writes other apps' preferences. The app's is `CFPreferences`, for the current
/// user on any host, the same place `defaults` reads. Tests use one in memory.
@MainActor
public protocol PreferenceStore: AnyObject {
    /// The value now, read fresh, or nil when the key is not set. A value of a kind
    /// `PreferenceValue` does not hold reads as `.unreadable`.
    func read(_ key: PreferenceKey) -> PreferenceRead
    /// Sets a value, or deletes the key for nil, and saves it so the owning app sees it.
    func write(_ value: PreferenceValue?, for key: PreferenceKey)
}

/// What a store found under a key.
public enum PreferenceRead: Equatable, Sendable {
    case missing
    case value(PreferenceValue)
    /// Set, but to a kind this app cannot put back exactly, such as a dictionary.
    case unreadable

    public var value: PreferenceValue? {
        if case .value(let value) = self { value } else { nil }
    }
}

/// What a simplification that changes macOS settings does when something else changes one
/// of them while its switch is on.
public enum ChangedElsewhere: Sendable, Equatable {
    /// Writes the setting back. For Stage Manager, which one click in Control Center turns on:
    /// keeping it off is the whole point of the switch.
    case putBack
    /// The person changed it on purpose, in System Settings or in Terminal. Their choice
    /// wins: the switch turns itself off, and every other setting it changed goes back.
    case handBack
}

/// A simplification that works by setting some macOS preferences: which keys, to what, and
/// what it takes for the change to reach the running system.
public struct PreferenceChangeSpec: Sendable {
    public let info: SimplificationInfo
    /// Each key and the value the switch sets it to.
    public let changes: [(key: PreferenceKey, value: PreferenceValue)]
    /// Whether the Dock must restart to read the change. The Dock reads these keys only when
    /// it starts.
    public let restartsDock: Bool
    public let changedElsewhere: ChangedElsewhere
    /// How often, in seconds, to check the settings while the switch is on.
    public let checkInterval: TimeInterval
    /// What Settings, Debugging notes when the setting is put back, such as "Turned Stage
    /// Manager back off."
    public let putBackNote: String

    public init(
        info: SimplificationInfo, changes: [(key: PreferenceKey, value: PreferenceValue)], restartsDock: Bool,
        changedElsewhere: ChangedElsewhere, checkInterval: TimeInterval, putBackNote: String
    ) {
        self.info = info
        self.changes = changes
        self.restartsDock = restartsDock
        self.changedElsewhere = changedElsewhere
        self.checkInterval = checkInterval
        self.putBackNote = putBackNote
    }
}

/// The values a switch found before it changed anything, so they can be put back. Saved in
/// Simpler Mac's own preferences, so a quit, a crash, or an update between turning the switch
/// on and off still puts back the right values.
public struct SavedPreferences: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public let key: PreferenceKey
        /// Nil when the key was not set. Turning the switch off deletes it again.
        public let old: PreferenceValue?
    }

    public var entries: [Entry]
}

/// The rules for a simplification that changes macOS settings: what to write when the switch
/// turns on, what to check while it is on, and what to put back when it turns off. It reads
/// and writes through a `PreferenceStore`, and keeps what it found in `defaults`. It does not
/// restart the Dock: each call says whether anything changed, and the app restarts the Dock
/// if the spec needs it.
@MainActor
public struct PreferenceChanger {
    public let spec: PreferenceChangeSpec
    private let store: PreferenceStore
    private let defaults: UserDefaults

    public init(spec: PreferenceChangeSpec, store: PreferenceStore, defaults: UserDefaults) {
        self.spec = spec
        self.store = store
        self.defaults = defaults
    }

    /// Where the values found before turning on are kept, in Simpler Mac's own preferences.
    public static func savedKey(for id: String) -> String { "SavedSettings.\(id)" }

    /// The values found before the switch turned on, or nil when it has not changed anything.
    public var saved: SavedPreferences? {
        guard let data = defaults.data(forKey: Self.savedKey(for: spec.info.id)) else { return nil }
        return try? JSONDecoder().decode(SavedPreferences.self, from: data)
    }

    private func save(_ saved: SavedPreferences?) {
        let key = Self.savedKey(for: spec.info.id)
        if let saved, let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public enum TurnOnOutcome: Equatable, Sendable {
        /// Saved the old values and wrote the new ones. `changed` is false when every key
        /// already held its new value.
        case applied(changed: Bool)
        /// Already on from an earlier run, and the outcome of checking it.
        case resumed(CheckOutcome)
        /// A key holds a kind of value that could not be put back exactly. Nothing was
        /// written.
        case refused([PreferenceKey])
    }

    public enum CheckOutcome: Equatable, Sendable {
        /// Every key holds what the switch set.
        case holds
        /// These keys had changed, and were written back (`ChangedElsewhere.putBack`).
        case putBack([PreferenceKey])
        /// These keys had changed, and the person's change wins (`ChangedElsewhere.handBack`).
        /// Nothing was written. The app turns the switch off, which calls `turnOff()`.
        case changedElsewhere([PreferenceKey])
    }

    /// Turns the switch's settings on. The first time, saves every key's value, including
    /// keys that are not set, then writes the new values. After a relaunch with the switch
    /// still on, keeps the values it saved then, since the keys now hold its own, and checks
    /// them.
    public func turnOn() -> TurnOnOutcome {
        if saved != nil { return .resumed(check()) }
        var entries: [SavedPreferences.Entry] = []
        var unreadable: [PreferenceKey] = []
        for (key, _) in spec.changes {
            switch store.read(key) {
            case .missing: entries.append(.init(key: key, old: nil))
            case .value(let value): entries.append(.init(key: key, old: value))
            case .unreadable: unreadable.append(key)
            }
        }
        guard unreadable.isEmpty else { return .refused(unreadable) }
        save(SavedPreferences(entries: entries))
        var changed = false
        for (key, value) in spec.changes where !(store.read(key).value?.means(value) ?? false) {
            store.write(value, for: key)
            changed = true
        }
        return .applied(changed: changed)
    }

    /// Compares each key with what the switch set, and acts on a difference as the spec says.
    /// For a switch that is on.
    public func check() -> CheckOutcome {
        let differing = spec.changes.filter { !(store.read($0.key).value?.means($0.value) ?? false) }
        guard !differing.isEmpty else { return .holds }
        switch spec.changedElsewhere {
        case .putBack:
            for (key, value) in differing { store.write(value, for: key) }
            return .putBack(differing.map(\.key))
        case .handBack:
            return .changedElsewhere(differing.map(\.key))
        }
    }

    /// Puts back what the switch found before it turned on: the old value, or no value at all
    /// for a key that was not set. A key that no longer holds what the switch set was changed
    /// by the person since, so it keeps their value. Forgets the saved values. Returns whether
    /// any key changed.
    @discardableResult
    public func turnOff() -> Bool {
        guard let saved else { return false }
        var changed = false
        for entry in saved.entries {
            guard let set = spec.changes.first(where: { $0.key == entry.key })?.value else { continue }
            let now = store.read(entry.key)
            // Changed by someone else since: theirs to keep.
            guard now.value?.means(set) ?? false else { continue }
            // Already exactly the old value, so there is nothing to write.
            if let old = entry.old, old == now.value { continue }
            store.write(entry.old, for: entry.key)
            // A Boolean put back over the same number is the same setting to its app.
            if let old = entry.old, let value = now.value, old.means(value) { continue }
            changed = true
        }
        save(nil)
        return changed
    }
}
