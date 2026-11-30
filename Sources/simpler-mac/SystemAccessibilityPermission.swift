import AppKit
import ApplicationServices
import SimplerMacCore

/// Accessibility access, as the system grants it in System Settings, Privacy & Security,
/// Accessibility.
@MainActor
final class SystemAccessibilityPermission: AccessibilityPermission {
    /// Set once the system's request has been shown. macOS shows it only the first time, while
    /// the app is not yet in the Accessibility list, so after that the button opens the list.
    static let requestedKey = AccessibilityPreference.requestedKey
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    func request() {
        if defaults.bool(forKey: Self.requestedKey) {
            Self.openSystemSettings()
            return
        }
        defaults.set(true, forKey: Self.requestedKey)
        // The system's own request, which offers to open System Settings at the right list.
        let prompt = "AXTrustedCheckOptionPrompt" as CFString // kAXTrustedCheckOptionPrompt
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    /// Opens System Settings at Privacy & Security, Accessibility.
    static func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
