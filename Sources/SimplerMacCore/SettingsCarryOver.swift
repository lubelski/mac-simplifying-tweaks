import Foundation

/// Brings the person's settings over from the app's old name.
///
/// Up to version 0.1.1 the app's bundle ID was `dev.lubelski.mac-simplifying-tweaks`, so its
/// preferences sit in that domain. macOS treats the renamed app as a new app with an empty
/// domain. The first launch under the new ID copies the old settings across, once.
public enum SettingsCarryOver {
    /// The bundle ID, and so the preferences domain, that the app had before the rename.
    public static let oldDomain = "dev.lubelski.mac-simplifying-tweaks"

    /// Set after the carry-over has run, whether or not it found anything, so it runs once.
    public static let doneKey = "SettingsCarriedOverFromOldName"

    /// Keys left behind. `AccessibilityRequested` says macOS's own request was shown to the old
    /// app. macOS keys the Accessibility grant on the bundle ID, so the renamed app is not in
    /// the list yet and should show that request again.
    public static let skippedKeys: Set<String> = [AccessibilityPreference.requestedKey]

    /// What one run did.
    public struct Outcome: Equatable, Sendable {
        /// The keys copied, sorted.
        public var copiedKeys: [String]
        /// True when the old app was set to open at login and that setting came across. The
        /// login item belongs to the old bundle ID, so the renamed app registers its own.
        public var registersLoginItem: Bool

        public init(copiedKeys: [String], registersLoginItem: Bool) {
            self.copiedKeys = copiedKeys
            self.registersLoginItem = registersLoginItem
        }

        public static let nothing = Outcome(copiedKeys: [], registersLoginItem: false)
    }

    /// Copies every key of `old` into `defaults`, except `skippedKeys` and any key `defaults`
    /// already has, so nothing the renamed app wrote itself is overwritten. Does nothing after
    /// the first run.
    ///
    /// - Parameter old: the old domain's contents, from
    ///   `UserDefaults.standard.persistentDomain(forName: oldDomain)`. The app is not
    ///   sandboxed, so it can read another app's domain. `nil` when there is none.
    @discardableResult
    public static func run(old: [String: Any]?, into defaults: UserDefaults) -> Outcome {
        guard !defaults.bool(forKey: doneKey) else { return .nothing }
        defer { defaults.set(true, forKey: doneKey) }
        var copied: [String] = []
        for (key, value) in old ?? [:] where !skippedKeys.contains(key) && defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
            copied.append(key)
        }
        copied.sort()
        let opensAtLogin = copied.contains(GeneralPreference.openAtLoginKey)
            && defaults.bool(forKey: GeneralPreference.openAtLoginKey)
        return Outcome(copiedKeys: copied, registersLoginItem: opensAtLogin)
    }
}
