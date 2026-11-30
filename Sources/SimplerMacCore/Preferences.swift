import Foundation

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
