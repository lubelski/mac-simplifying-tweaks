import Foundation
import Testing
@testable import MacSimplifyingTweaksCore

@MainActor
private final class StandInPermission: AccessibilityPermission {
    var trusted: Bool
    var requests = 0
    init(trusted: Bool) { self.trusted = trusted }
    func isTrusted() -> Bool { trusted }
    func request() { requests += 1 }
}

/// Counts its starts and stops.
@MainActor
private final class CountingTweak: Tweak {
    static let info = TweakInfo(id: "counting", name: "Counting", summary: "Counts.", needsAccessibility: true)
    var starts = 0
    var stops = 0
    init(context: TweakContext) {}
    func start() { starts += 1 }
    func stop() { stops += 1 }
}

@MainActor
private final class NoPermissionTweak: Tweak {
    static let info = TweakInfo(id: "plain", name: "Plain", summary: "Needs nothing.", needsAccessibility: false)
    var starts = 0
    init(context: TweakContext) {}
    func start() { starts += 1 }
    func stop() {}
}

@MainActor
@Suite struct TweakControllerTests {
    private func freshDefaults() -> UserDefaults {
        let name = "dev.lubelski.mac-simplifying-tweaks.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func statusFollowsTheSwitchAndThePermission() {
        #expect(TweakStatus.of(isEnabled: false, needsAccessibility: true, isTrusted: true) == .off)
        #expect(TweakStatus.of(isEnabled: true, needsAccessibility: true, isTrusted: false) == .waitingForPermission)
        #expect(TweakStatus.of(isEnabled: true, needsAccessibility: true, isTrusted: true) == .on)
        #expect(TweakStatus.of(isEnabled: true, needsAccessibility: false, isTrusted: false) == .on)
    }

    @Test func aTweakIsOnByDefaultAndStartsOnceAccessIsAllowed() {
        let permission = StandInPermission(trusted: false)
        let tweak = CountingTweak(context: .silent)
        let controller = TweakController(tweaks: [tweak], permission: permission, defaults: freshDefaults())
        controller.refreshPermission()
        #expect(controller.isEnabled("counting"))
        #expect(controller.status(of: "counting") == .waitingForPermission)
        #expect(controller.needsPermission)
        #expect(tweak.starts == 0)

        permission.trusted = true
        controller.refreshPermission()
        #expect(controller.status(of: "counting") == .on)
        #expect(!controller.needsPermission)
        #expect(tweak.starts == 1)
        // Reading the permission again does not start it twice.
        controller.refreshPermission()
        #expect(tweak.starts == 1)
        #expect(controller.runningIDs == ["counting"])
    }

    @Test func losingAccessStopsTheTweakAndGettingItBackRestartsIt() {
        let permission = StandInPermission(trusted: true)
        let tweak = CountingTweak(context: .silent)
        let controller = TweakController(tweaks: [tweak], permission: permission, defaults: freshDefaults())
        controller.refreshPermission()
        permission.trusted = false
        controller.refreshPermission()
        #expect(tweak.stops == 1)
        #expect(controller.status(of: "counting") == .waitingForPermission)
        permission.trusted = true
        controller.refreshPermission()
        #expect(tweak.starts == 2)
    }

    @Test func theSwitchStartsAndStopsTheTweakAndPersists() {
        let defaults = freshDefaults()
        let permission = StandInPermission(trusted: true)
        let tweak = CountingTweak(context: .silent)
        let controller = TweakController(tweaks: [tweak], permission: permission, defaults: defaults)
        controller.refreshPermission()
        controller.setEnabled("counting", false)
        #expect(tweak.stops == 1)
        #expect(controller.status(of: "counting") == .off)
        #expect(defaults.object(forKey: TweakController.enabledKey(for: "counting")) as? Bool == false)

        // The next launch reads the switch back, off, and starts nothing.
        let next = CountingTweak(context: .silent)
        let relaunched = TweakController(tweaks: [next], permission: permission, defaults: defaults)
        relaunched.refreshPermission()
        #expect(!relaunched.isEnabled("counting"))
        #expect(next.starts == 0)

        relaunched.setEnabled("counting", true)
        #expect(next.starts == 1)
    }

    @Test func anOffTweakDoesNotWaitForPermission() {
        let controller = TweakController(
            tweaks: [CountingTweak(context: .silent)], permission: StandInPermission(trusted: false), defaults: freshDefaults())
        controller.setEnabled("counting", false)
        #expect(!controller.needsPermission)
    }

    @Test func aTweakThatNeedsNoAccessRunsWithout() {
        let tweak = NoPermissionTweak(context: .silent)
        let controller = TweakController(tweaks: [tweak], permission: StandInPermission(trusted: false), defaults: freshDefaults())
        controller.refreshPermission()
        #expect(tweak.starts == 1)
        #expect(!controller.needsPermission)
    }

    @Test func askingForAccessGoesThroughThePermission() {
        let permission = StandInPermission(trusted: false)
        let controller = TweakController(tweaks: [CountingTweak(context: .silent)], permission: permission, defaults: freshDefaults())
        #expect(!controller.hasRequestedPermission)
        controller.requestPermission()
        #expect(permission.requests == 1)
        #expect(controller.hasRequestedPermission)
    }

    @Test func stopAllStopsWhatRuns() {
        let tweak = CountingTweak(context: .silent)
        let controller = TweakController(tweaks: [tweak], permission: StandInPermission(trusted: true), defaults: freshDefaults())
        controller.refreshPermission()
        controller.stopAll()
        #expect(tweak.stops == 1)
        #expect(controller.runningIDs.isEmpty)
    }

    @Test func unknownIDsAreIgnored() {
        let controller = TweakController(
            tweaks: [CountingTweak(context: .silent)], permission: StandInPermission(trusted: true), defaults: freshDefaults())
        controller.setEnabled("nope", false)
        #expect(controller.status(of: "nope") == .off)
    }

    @Test func theActivityLogKeepsTheNewestFirstUpToItsLimit() {
        let log = ActivityLog(limit: 3)
        for n in 1...5 { log.record("entry \(n)") }
        #expect(log.entries.map(\.text) == ["entry 5", "entry 4", "entry 3"])
        #expect(Set(log.entries.map(\.id)).count == 3)
    }

    @Test func signingIsDescribedInWords() {
        #expect(BuildInfo.describeSigning(isSigned: false, isAdHoc: false, teamID: nil).hasPrefix("Not signed"))
        #expect(BuildInfo.describeSigning(isSigned: true, isAdHoc: true, teamID: nil) == "Signed ad hoc")
        #expect(BuildInfo.describeSigning(isSigned: true, isAdHoc: false, teamID: "TEAM123456").contains("TEAM123456"))
    }

    @Test func onlyAReleaseBuildHasAFeed() {
        #expect(!AppUpdates.hasFeed(nil))
        #expect(!AppUpdates.hasFeed(["SUFeedURL": "https://example.com/appcast.xml"]))
        #expect(!AppUpdates.hasFeed(["SUFeedURL": "", "SUPublicEDKey": "key"]))
        #expect(AppUpdates.hasFeed(["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": "key"]))
    }
}
