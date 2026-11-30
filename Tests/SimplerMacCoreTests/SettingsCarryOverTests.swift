import Foundation
import Testing
@testable import SimplerMacCore

@Suite struct SettingsCarryOverTests {
    private func freshDefaults() -> UserDefaults {
        let name = "dev.lubelski.simpler-mac.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func copiesTheSwitchesAndSkipsTheAccessibilityRequest() {
        let defaults = freshDefaults()
        let old: [String: Any] = [
            "TweakEnabled.block-fullscreen": false,
            "AccessibilityRequested": true,
            "SUAutomaticallyUpdate": false,
        ]
        let outcome = SettingsCarryOver.run(old: old, into: defaults)
        #expect(outcome.copiedKeys == ["SUAutomaticallyUpdate", "TweakEnabled.block-fullscreen"])
        #expect(outcome.registersLoginItem == false)
        #expect(defaults.object(forKey: "TweakEnabled.block-fullscreen") as? Bool == false)
        #expect(defaults.object(forKey: "AccessibilityRequested") == nil)
        #expect(defaults.bool(forKey: SettingsCarryOver.doneKey))
    }

    @Test func neverOverwritesWhatTheNewAppAlreadyHas() {
        let defaults = freshDefaults()
        defaults.set(true, forKey: "TweakEnabled.block-fullscreen")
        let outcome = SettingsCarryOver.run(old: ["TweakEnabled.block-fullscreen": false], into: defaults)
        #expect(outcome.copiedKeys.isEmpty)
        #expect(defaults.bool(forKey: "TweakEnabled.block-fullscreen") == true)
    }

    @Test func runsOnlyOnce() {
        let defaults = freshDefaults()
        SettingsCarryOver.run(old: nil, into: defaults)
        let second = SettingsCarryOver.run(old: ["TweakEnabled.block-fullscreen": false], into: defaults)
        #expect(second == .nothing)
        #expect(defaults.object(forKey: "TweakEnabled.block-fullscreen") == nil)
    }

    @Test func registersTheLoginItemOnlyWhenOpenAtLoginCameAcrossOn() {
        let on = SettingsCarryOver.run(old: [GeneralPreference.openAtLoginKey: true], into: freshDefaults())
        #expect(on.registersLoginItem)
        let off = SettingsCarryOver.run(old: [GeneralPreference.openAtLoginKey: false], into: freshDefaults())
        #expect(!off.registersLoginItem)
        #expect(off.copiedKeys == [GeneralPreference.openAtLoginKey])
    }

    @Test func readsAnotherDomainFromDisk() {
        // The live app reads the old domain with persistentDomain(forName:). Check that a
        // domain written by one UserDefaults is readable that way by another.
        let name = "dev.lubelski.simpler-mac.tests.old.\(UUID().uuidString)"
        let writer = UserDefaults(suiteName: name)!
        writer.set(false, forKey: "TweakEnabled.block-fullscreen")
        defer { writer.removePersistentDomain(forName: name) }
        let read = UserDefaults.standard.persistentDomain(forName: name)
        #expect(read?["TweakEnabled.block-fullscreen"] as? Bool == false)
    }
}
