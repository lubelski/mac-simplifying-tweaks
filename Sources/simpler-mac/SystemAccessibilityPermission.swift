import AppKit
import ApplicationServices
import SimplerMacCore

/// Accessibility access, as the system grants it in System Settings, Privacy & Security. On
/// macOS 27 that page is called Device Control and Data Access. Settings, System Access never
/// names it: the floating helper shows the person where to click instead.
@MainActor
final class SystemAccessibilityPermission: AccessibilityPermission {
    /// Set once the system's request has been shown. macOS shows it only while the app is not
    /// yet in the list, and showing it is what puts the app in the list, switch off.
    static let requestedKey = AccessibilityPreference.requestedKey
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    /// Asks macOS once, so the app lands in the list, then opens System Settings at that
    /// list. The floating helper (`AccessHelper`) takes it from there.
    func request() {
        if !defaults.bool(forKey: Self.requestedKey) {
            defaults.set(true, forKey: Self.requestedKey)
            let prompt = "AXTrustedCheckOptionPrompt" as CFString // kAXTrustedCheckOptionPrompt
            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        }
        Self.openSystemSettings()
    }

    /// The list of apps allowed to control the Mac, in System Settings, Privacy & Security.
    /// The page's identifier and anchor are in System Settings' own Privacy & Security
    /// extension (`SecurityPrivacyExtension.appex`): its Info.plist names the extension
    /// `com.apple.settings.PrivacySecurity.extension` and lets this URL scheme open it, and
    /// its search terms list the `Privacy_Accessibility` anchor. macOS 27 renamed the page,
    /// not the anchor.
    static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!

    /// Opens System Settings at that list.
    static func openSystemSettings() {
        NSWorkspace.shared.open(settingsURL)
    }
}
