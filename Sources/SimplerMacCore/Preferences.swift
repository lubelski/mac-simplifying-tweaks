import Foundation

/// A feature being tried, behind a switch in Settings, Experiments. Every experiment is off
/// until the owner turns it on, and may change or go. Kept in the app's preferences.
///
/// There are none yet. Add a case here, with its key, title, and description, to put one in
/// the Experiments section. (An enum with no cases can't have raw values, so `key` is spelled
/// out per case.)
public enum Experiment: CaseIterable, Sendable, Identifiable {
    public var id: String { key }

    /// The preference key, such as `ExperimentSomething`.
    public var key: String {
        switch self {}
    }

    public var title: String {
        switch self {}
    }

    public var description: String {
        switch self {}
    }

    public func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key)
    }

    public func set(_ on: Bool, _ defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: key)
    }
}

/// The General settings, as keys, so views and the app read them the same way.
public enum GeneralPreference {
    /// Whether the app opens at login. The switch registers or removes the login item when
    /// the person flips it. Nothing else turns it on.
    public static let openAtLoginKey = "OpenAtLogin"
}

/// Keys for the app's Accessibility bookkeeping.
public enum AccessibilityPreference {
    /// Set once macOS's own request for Accessibility access has been shown.
    public static let requestedKey = "AccessibilityRequested"
}
