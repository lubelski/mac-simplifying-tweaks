import Foundation
import Testing
@testable import SimplerMacCore

/// Preferences in memory, never the real ones. Counts writes.
@MainActor
private final class FakePreferenceStore: PreferenceStore {
    var values: [PreferenceKey: PreferenceRead] = [:]
    var writes = 0

    func read(_ key: PreferenceKey) -> PreferenceRead { values[key] ?? .missing }

    func write(_ value: PreferenceValue?, for key: PreferenceKey) {
        writes += 1
        values[key] = value.map(PreferenceRead.value) ?? .missing
    }

    subscript(_ domain: String, _ key: String) -> PreferenceRead {
        get { read(PreferenceKey(domain, key)) }
        set { values[PreferenceKey(domain, key)] = newValue }
    }
}

@MainActor
@Suite struct PreferenceChangerTests {
    private let dock = PreferenceChangeSpec.dock
    private let windowManager = PreferenceChangeSpec.windowManager

    private func freshDefaults() -> UserDefaults {
        let name = "dev.lubelski.simpler-mac.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func turningOnSavesTheOldValuesAndWritesTheNewOnes() {
        let store = FakePreferenceStore()
        store[dock, "size-immutable"] = .value(.bool(false))
        let changer = PreferenceChanger(spec: .keepDockAsItIs, store: store, defaults: freshDefaults())
        #expect(changer.turnOn() == .applied(changed: true))
        for key in ["contents-immutable", "size-immutable", "position-immutable"] {
            #expect(store[dock, key] == .value(.bool(true)))
        }
        let saved = changer.saved?.entries.map { "\($0.key.key)=\($0.old?.description ?? "missing")" }
        #expect(saved == ["contents-immutable=missing", "size-immutable=false", "position-immutable=missing"])
    }

    /// A key that was not set before is deleted again, not set to false.
    @Test func turningOffPutsBackEachValueAndDeletesKeysThatWereNotSet() {
        let store = FakePreferenceStore()
        store[dock, "size-immutable"] = .value(.bool(false))
        let changer = PreferenceChanger(spec: .keepDockAsItIs, store: store, defaults: freshDefaults())
        _ = changer.turnOn()
        #expect(changer.turnOff())
        #expect(store[dock, "contents-immutable"] == .missing)
        #expect(store[dock, "position-immutable"] == .missing)
        #expect(store[dock, "size-immutable"] == .value(.bool(false)))
        #expect(changer.saved == nil)
        // Off again changes nothing.
        #expect(!changer.turnOff())
    }

    /// Every corner gets its own action and modifier back, exactly.
    @Test func screenCornersComeBackExactly() {
        let store = FakePreferenceStore()
        let before: [(String, Int, Int)] = [("tl", 2, 0), ("tr", 5, 1_048_576), ("bl", 3, 0), ("br", 14, 0)]
        for (corner, action, modifier) in before {
            store[dock, "wvous-\(corner)-corner"] = .value(.int(action))
            store[dock, "wvous-\(corner)-modifier"] = .value(.int(modifier))
        }
        let changer = PreferenceChanger(spec: .turnOffScreenCorners, store: store, defaults: freshDefaults())
        #expect(changer.turnOn() == .applied(changed: true))
        for (corner, _, _) in before {
            #expect(store[dock, "wvous-\(corner)-corner"] == .value(.int(1)))
            #expect(store[dock, "wvous-\(corner)-modifier"] == .value(.int(0)))
        }
        #expect(changer.turnOff())
        for (corner, action, modifier) in before {
            #expect(store[dock, "wvous-\(corner)-corner"] == .value(.int(action)))
            #expect(store[dock, "wvous-\(corner)-modifier"] == .value(.int(modifier)))
        }
    }

    /// After a quit or a crash with the switch on, the keys hold the switch's own values. A
    /// relaunch keeps the values saved the first time, so off still puts back the person's.
    @Test func aRelaunchKeepsTheValuesSavedTheFirstTime() {
        let store = FakePreferenceStore()
        let defaults = freshDefaults()
        store[windowManager, "EnableStandardClickToShowDesktop"] = .value(.bool(true))
        #expect(PreferenceChanger(spec: .desktopClickKeepsWindows, store: store, defaults: defaults).turnOn()
                == .applied(changed: true))

        let relaunched = PreferenceChanger(spec: .desktopClickKeepsWindows, store: store, defaults: defaults)
        #expect(relaunched.turnOn() == .resumed(.holds))
        #expect(relaunched.saved?.entries.first?.old == .bool(true))
        relaunched.turnOff()
        #expect(store[windowManager, "EnableStandardClickToShowDesktop"] == .value(.bool(true)))
    }

    /// Stage Manager turned on anyway, such as from Control Center, is turned back off.
    @Test func stageManagerIsPutBackOff() {
        let store = FakePreferenceStore()
        let changer = PreferenceChanger(spec: .keepStageManagerOff, store: store, defaults: freshDefaults())
        _ = changer.turnOn()
        #expect(changer.check() == .holds)
        store[windowManager, "GloballyEnabled"] = .value(.bool(true))
        let key = PreferenceKey(windowManager, "GloballyEnabled")
        #expect(changer.check() == .putBack([key]))
        #expect(store[windowManager, "GloballyEnabled"] == .value(.bool(false)))
        #expect(changer.check() == .holds)
    }

    /// A setting the person changed in System Settings is theirs. The check writes nothing,
    /// and turning off leaves their value and puts back every other key.
    @Test func aSettingChangedElsewhereIsHandedBack() {
        let store = FakePreferenceStore()
        store[dock, "wvous-tl-corner"] = .value(.int(2))
        store[dock, "wvous-br-corner"] = .value(.int(14))
        let changer = PreferenceChanger(spec: .turnOffScreenCorners, store: store, defaults: freshDefaults())
        _ = changer.turnOn()
        store[dock, "wvous-tl-corner"] = .value(.int(4))
        let writes = store.writes
        #expect(changer.check() == .changedElsewhere([PreferenceKey(dock, "wvous-tl-corner")]))
        #expect(store.writes == writes)

        changer.turnOff()
        #expect(store[dock, "wvous-tl-corner"] == .value(.int(4)))
        #expect(store[dock, "wvous-br-corner"] == .value(.int(14)))
        #expect(store[dock, "wvous-tr-corner"] == .missing)
    }

    /// When every key already holds the new value, nothing is written, so the Dock need not
    /// restart, and off puts back the same values without a restart either.
    @Test func nothingChangesWhenTheSettingIsAlreadyThere() {
        let store = FakePreferenceStore()
        store[windowManager, "GloballyEnabled"] = .value(.bool(false))
        let changer = PreferenceChanger(spec: .keepStageManagerOff, store: store, defaults: freshDefaults())
        #expect(changer.turnOn() == .applied(changed: false))
        #expect(store.writes == 0)
        #expect(!changer.turnOff())
        #expect(store[windowManager, "GloballyEnabled"] == .value(.bool(false)))
    }

    /// `defaults write -int 0` and a Boolean false are the same setting.
    @Test func aNumberAndABooleanMeanTheSame() {
        #expect(PreferenceValue.int(0).means(.bool(false)))
        #expect(PreferenceValue.int(1).means(.bool(true)))
        #expect(!PreferenceValue.int(2).means(.bool(true)))
        #expect(!PreferenceValue.string("1").means(.int(1)))

        let store = FakePreferenceStore()
        store[windowManager, "GloballyEnabled"] = .value(.int(0))
        let changer = PreferenceChanger(spec: .keepStageManagerOff, store: store, defaults: freshDefaults())
        #expect(changer.turnOn() == .applied(changed: false))
        #expect(changer.check() == .holds)
    }

    /// A value of a kind that could not be put back exactly is never written over.
    @Test func anUnexpectedValueIsLeftAlone() {
        let store = FakePreferenceStore()
        store[dock, "size-immutable"] = .unreadable
        let changer = PreferenceChanger(spec: .keepDockAsItIs, store: store, defaults: freshDefaults())
        #expect(changer.turnOn() == .refused([PreferenceKey(dock, "size-immutable")]))
        #expect(store.writes == 0)
        #expect(changer.saved == nil)
    }

    @Test func aBooleanIsReadAndWrittenAsABoolean() {
        #expect(PreferenceValue(propertyList: kCFBooleanTrue as Any) == .bool(true))
        #expect(PreferenceValue(propertyList: NSNumber(value: 3)) == .int(3))
        #expect(PreferenceValue(propertyList: NSNumber(value: 0.5)) == .double(0.5))
        #expect(PreferenceValue(propertyList: "text") == .string("text"))
        #expect(PreferenceValue(propertyList: [1, 2]) == nil)
        let written = PreferenceValue.bool(false).propertyList as! NSNumber
        #expect(CFGetTypeID(written) == CFBooleanGetTypeID())
    }

    /// The four start off, so nothing on the Mac changes until the person chooses, and none
    /// waits for Accessibility access.
    @Test func theFourStartOffAndNeedNoAccess() {
        let infos = PreferenceChangeSpec.all.map(\.info)
        #expect(infos.count == 4)
        #expect(infos.allSatisfy { !$0.isOnByDefault && !$0.needsAccessibility })
        #expect(Set(infos.map(\.id)).count == 4)
        #expect(!infos.map(\.id).contains(SimplificationInfo.blockFullscreen.id))
        #expect(PreferenceChangeSpec.keepStageManagerOff.changedElsewhere == .putBack)
        #expect(PreferenceChangeSpec.turnOffScreenCorners.changes.count == 8)
        #expect(PreferenceChangeSpec.keepDockAsItIs.restartsDock)
        #expect(PreferenceChangeSpec.turnOffScreenCorners.restartsDock)
        #expect(!PreferenceChangeSpec.keepStageManagerOff.restartsDock)
    }

    /// Each simplification has a short name of its own for the Settings sidebar, short enough
    /// to fit beside its icon and its on or off word.
    @Test func everySimplificationHasAShortSidebarName() {
        let infos = [SimplificationInfo.blockFullscreen] + PreferenceChangeSpec.all.map(\.info)
        #expect(infos.allSatisfy { $0.shortName.count <= 16 && !$0.shortName.isEmpty })
        #expect(Set(infos.map(\.shortName)).count == infos.count)
        #expect(infos.allSatisfy { $0.symbolName != "switch.2" })
    }

    /// The saved values live in Simpler Mac's own preferences under a stable key.
    @Test func theSavedValuesKeyIsStable() {
        #expect(PreferenceChanger.savedKey(for: "turn-off-screen-corners") == "SavedSettings.turn-off-screen-corners")
    }
}

/// Records each call, to check when the controller says a switch was turned off.
@MainActor
private final class SwitchedOffRecorder: Simplification {
    static let info = SimplificationInfo(
        id: "setting", name: "Setting", summary: "Changes a setting.", explanation: "It changes a setting.",
        needsAccessibility: false, isOnByDefault: false)
    var calls: [String] = []
    init(context: SimplificationContext) {}
    func start() { calls.append("start") }
    func stop() { calls.append("stop") }
    func switchedOff() { calls.append("switchedOff") }
}

@MainActor
private final class AlwaysTrusted: AccessibilityPermission {
    func isTrusted() -> Bool { true }
    func request() {}
}

@MainActor
@Suite struct SwitchedOffTests {
    private func controller(_ simplification: SwitchedOffRecorder) -> SimplificationController {
        let name = "dev.lubelski.simpler-mac.tests.\(UUID().uuidString)"
        return SimplificationController(
            simplifications: [simplification], permission: AlwaysTrusted(), defaults: UserDefaults(suiteName: name)!)
    }

    /// Turning the switch off stops the simplification, then lets it put its setting back.
    @Test func turningTheSwitchOffCallsSwitchedOffAfterStop() {
        let simplification = SwitchedOffRecorder(context: .silent)
        let controller = controller(simplification)
        controller.setEnabled("setting", true)
        controller.setEnabled("setting", false)
        #expect(simplification.calls == ["start", "stop", "switchedOff"])
        // Off again is not a change.
        controller.setEnabled("setting", false)
        #expect(simplification.calls.count == 3)
    }

    /// Quitting stops it but leaves its setting, so a relaunch or an update changes nothing.
    @Test func quittingDoesNotCallSwitchedOff() {
        let simplification = SwitchedOffRecorder(context: .silent)
        let controller = controller(simplification)
        controller.setEnabled("setting", true)
        controller.stopAll()
        #expect(simplification.calls == ["start", "stop"])
    }
}
