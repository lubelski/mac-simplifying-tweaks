import CoreGraphics
import Foundation
import Testing
@testable import SimplerMacCore

@Suite struct FullscreenEventFilterTests {
    static let ownPID: pid_t = 100
    static let otherPID: pid_t = 200
    static let f = FullscreenEventFilter.fKeyCode

    /// The green button of a window that can go full screen, as AppKit reports it.
    static let fullScreenButton = ElementUnderPointer(
        role: "AXButton", subrole: "AXFullScreenButton", processID: otherPID,
        actions: ["AXPress", "AXZoomWindow", "AXShowMenu"])
    /// The green button of a window that can only zoom.
    static let zoomButton = ElementUnderPointer(
        role: "AXButton", subrole: "AXZoomButton", processID: otherPID, actions: ["AXPress", "AXShowMenu"])
    static let textArea = ElementUnderPointer(role: "AXTextArea", subrole: nil, processID: otherPID)

    /// The pointer is over other apps' windows only.
    static func noOwnWindow() -> Set<pid_t> { [otherPID] }

    private func filter() -> FullscreenEventFilter { FullscreenEventFilter(ownProcessID: Self.ownPID) }

    @Test func aClickOnTheFullScreenButtonBecomesAZoomAndItsReleaseIsDropped() {
        var filter = filter()
        #expect(filter.decide(.leftMouseDown([]), windowOwners: Self.noOwnWindow, element: { Self.fullScreenButton }) == .swallowAndZoom)
        #expect(filter.decide(.leftMouseUp, windowOwners: Self.noOwnWindow, element: { nil }) == .swallow)
        // Only that one release.
        #expect(filter.decide(.leftMouseUp, windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
    }

    @Test func otherClicksGoThrough() {
        var filter = filter()
        #expect(filter.decide(.leftMouseDown([]), windowOwners: Self.noOwnWindow, element: { Self.zoomButton }) == .pass)
        #expect(filter.decide(.leftMouseUp, windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
        #expect(filter.decide(.leftMouseDown([]), windowOwners: Self.noOwnWindow, element: { Self.textArea }) == .pass)
        #expect(filter.decide(.leftMouseDown([]), windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
        #expect(filter.decide(.leftMouseUp, windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
    }

    @Test func optionClickGoesThroughSinceItAlreadyZooms() {
        var filter = filter()
        var looked = false
        #expect(filter.decide(.leftMouseDown([.option]), windowOwners: Self.noOwnWindow, element: { looked = true; return Self.fullScreenButton }) == .pass)
        #expect(!looked)
        #expect(filter.decide(.leftMouseUp, windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
    }

    @Test func theAppsOwnWindowsAreLeftAlone() {
        var filter = filter()
        var own = Self.fullScreenButton
        own.processID = Self.ownPID
        #expect(filter.decide(.leftMouseDown([]), windowOwners: Self.noOwnWindow, element: { own }) == .pass)
    }

    @Test func aClickOnTheAppsOwnWindowPassesWithoutALookup() {
        var filter = filter()
        var looked = false
        let decision = filter.decide(
            .leftMouseDown([]), windowOwners: { [Self.otherPID, Self.ownPID] },
            element: { looked = true; return Self.fullScreenButton })
        #expect(decision == .pass)
        #expect(!looked)
        #expect(filter.decide(.leftMouseUp, windowOwners: { [Self.ownPID] }, element: { nil }) == .pass)
    }

    @Test func theWindowListIsReadOnlyForAMouseDown() {
        var filter = filter()
        var read = false
        let owners: () -> Set<pid_t> = { read = true; return [] }
        _ = filter.decide(.leftMouseDown([.option]), windowOwners: owners, element: { nil })
        _ = filter.decide(.leftMouseUp, windowOwners: owners, element: { nil })
        _ = filter.decide(.keyDown(keyCode: Self.f, modifiers: [.control, .command]), windowOwners: owners, element: { nil })
        _ = filter.decide(.keyUp(keyCode: Self.f), windowOwners: owners, element: { nil })
        #expect(!read)
    }

    @Test func aWindowIsUnderThePointerAnywhereOnItIncludingItsEdge() {
        let windows = [
            ScreenWindow(processID: Self.otherPID, bounds: CGRect(x: 0, y: 0, width: 2560, height: 1440)),
            ScreenWindow(processID: Self.ownPID, bounds: CGRect(x: 2000, y: 0, width: 300, height: 400)),
        ]
        #expect(ScreenWindow.owners(at: CGPoint(x: 2100, y: 200), in: windows) == [Self.otherPID, Self.ownPID])
        #expect(ScreenWindow.owners(at: CGPoint(x: 2300, y: 400), in: windows) == [Self.otherPID, Self.ownPID])
        #expect(ScreenWindow.owners(at: CGPoint(x: 1000, y: 200), in: windows) == [Self.otherPID])
        #expect(ScreenWindow.owners(at: CGPoint(x: 3000, y: 200), in: windows).isEmpty)
    }

    @Test func aNewPressForgetsAnUnfinishedClick() {
        var filter = filter()
        #expect(filter.decide(.leftMouseDown([]), windowOwners: Self.noOwnWindow, element: { Self.fullScreenButton }) == .swallowAndZoom)
        // The release was never seen, say the tap was off for a moment. The next press starts over.
        #expect(filter.decide(.leftMouseDown([]), windowOwners: Self.noOwnWindow, element: { Self.textArea }) == .pass)
        #expect(filter.decide(.leftMouseUp, windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
    }

    @Test func keysNeverLookUnderThePointer() {
        var filter = filter()
        var looked = false
        _ = filter.decide(.keyDown(keyCode: Self.f, modifiers: [.control, .command]), windowOwners: Self.noOwnWindow, element: { looked = true; return nil })
        _ = filter.decide(.keyUp(keyCode: Self.f), windowOwners: Self.noOwnWindow, element: { looked = true; return nil })
        #expect(!looked)
    }

    @Test(arguments: [
        Modifiers([.control, .command]),
        Modifiers([.control, .command, .globe]),
        Modifiers([.globe]),
    ])
    func theFullScreenShortcutsAreDroppedWithTheirRelease(modifiers: Modifiers) {
        var filter = filter()
        #expect(filter.decide(.keyDown(keyCode: Self.f, modifiers: modifiers), windowOwners: Self.noOwnWindow, element: { nil }) == .swallow)
        // A held key repeats.
        #expect(filter.decide(.keyDown(keyCode: Self.f, modifiers: modifiers), windowOwners: Self.noOwnWindow, element: { nil }) == .swallow)
        #expect(filter.decide(.keyUp(keyCode: Self.f), windowOwners: Self.noOwnWindow, element: { nil }) == .swallow)
        #expect(filter.decide(.keyUp(keyCode: Self.f), windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
    }

    @Test(arguments: [
        Modifiers([]),
        Modifiers([.command]),
        Modifiers([.shift]),
        Modifiers([.control]),
        // Globe-Control-F tiles the window to fill the screen, which is not full screen.
        Modifiers([.globe, .control]),
        Modifiers([.control, .command, .shift]),
        Modifiers([.control, .command, .option]),
        Modifiers([.globe, .shift]),
        Modifiers([.globe, .command]),
    ])
    func otherFKeysGoThrough(modifiers: Modifiers) {
        var filter = filter()
        #expect(filter.decide(.keyDown(keyCode: Self.f, modifiers: modifiers), windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
        #expect(filter.decide(.keyUp(keyCode: Self.f), windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
    }

    @Test func otherKeysWithTheShortcutsModifiersGoThrough() {
        var filter = filter()
        let q: Int64 = 12 // kVK_ANSI_Q: Control-Command-Q locks the screen.
        #expect(filter.decide(.keyDown(keyCode: q, modifiers: [.control, .command]), windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
        #expect(filter.decide(.keyDown(keyCode: q, modifiers: [.globe]), windowOwners: Self.noOwnWindow, element: { nil }) == .pass)
    }

    @Test func modifiersAreReadFromQuartzFlags() {
        let flags: CGEventFlags = [.maskControl, .maskCommand, .maskSecondaryFn, .maskAlphaShift]
        #expect(Modifiers(flags) == [.control, .command, .globe])
        #expect(Modifiers(CGEventFlags.maskAlternate) == [.option])
        #expect(Modifiers(CGEventFlags.maskShift) == [.shift])
        #expect(Modifiers(CGEventFlags()) == [])
    }

    @Test func theFullScreenButtonIsKnownByRoleAndSubrole() {
        #expect(Self.fullScreenButton.isFullScreenButton)
        #expect(Self.fullScreenButton.canZoom)
        #expect(!Self.zoomButton.isFullScreenButton)
        #expect(!Self.zoomButton.canZoom)
        #expect(!ElementUnderPointer(role: "AXImage", subrole: "AXFullScreenButton", processID: 1).isFullScreenButton)
    }

    @Test func aButtonThatZoomsIsLeftToZoomEvenWhenTheAnswerIsLate() {
        // AppKit answers a zoom only after its slide, which can outlast this app's wait. The
        // window is zooming, perhaps back to its earlier size, so filling the screen would undo it.
        for listed in [true, false] {
            #expect(!FullscreenEventFilter.fillsScreenAfterZoom(answer: .zoomed, buttonListedZoom: listed))
            #expect(!FullscreenEventFilter.fillsScreenAfterZoom(answer: .noAnswer, buttonListedZoom: listed))
        }
        // A button that offered the zoom and then failed some other way is left alone too.
        #expect(!FullscreenEventFilter.fillsScreenAfterZoom(answer: .failed, buttonListedZoom: true))
    }

    @Test func theScreenIsFilledOnlyWhenTheAppHasNoZoom() {
        #expect(FullscreenEventFilter.fillsScreenAfterZoom(answer: .cannotZoom, buttonListedZoom: true))
        #expect(FullscreenEventFilter.fillsScreenAfterZoom(answer: .cannotZoom, buttonListedZoom: false))
        #expect(FullscreenEventFilter.fillsScreenAfterZoom(answer: .failed, buttonListedZoom: false))
    }
}

@Suite struct FullscreenRestorePolicyTests {
    @Test func onlyAWindowInFullScreenThatCanLeaveIsRestored() {
        #expect(FullscreenRestorePolicy.decide(.init(isFullScreen: true, canSetFullScreen: true)) == .restore)
        #expect(FullscreenRestorePolicy.decide(.init(isFullScreen: true, canSetFullScreen: false)) == .leave)
        #expect(FullscreenRestorePolicy.decide(.init(isFullScreen: false, canSetFullScreen: true)) == .leave)
        #expect(FullscreenRestorePolicy.decide(.init(isFullScreen: nil, canSetFullScreen: false)) == .leave)
    }

    @Test func aWindowThatStaysIsAskedAgainUntilTheWaitsRunOut() {
        let delays = FullscreenRestorePolicy.checkDelays
        #expect(delays.count == 3)
        #expect(FullscreenRestorePolicy.next(afterAttempt: 0, stillFullScreen: false) == .done)
        #expect(FullscreenRestorePolicy.next(afterAttempt: 0, stillFullScreen: true) == .retry(after: delays[1]))
        #expect(FullscreenRestorePolicy.next(afterAttempt: 1, stillFullScreen: true) == .retry(after: delays[2]))
        #expect(FullscreenRestorePolicy.next(afterAttempt: 2, stillFullScreen: true) == .giveUp)
        #expect(FullscreenRestorePolicy.next(afterAttempt: 2, stillFullScreen: false) == .done)
    }

    @Test func theWaitsGrowSoASlowTransitionHasTimeToFinish() {
        let delays = FullscreenRestorePolicy.checkDelays
        #expect(zip(delays, delays.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func withNoSignTheFocusedWindowIsLookedAtOnceASecond() {
        #expect(FullscreenRestorePolicy.restingInterval == .seconds(1))
        #expect(FullscreenRestorePolicy.lookInterval(sinceSign: nil) == FullscreenRestorePolicy.restingInterval)
    }

    @Test func aFreshSignMeansLookingOftenUntilTheCloseWatchEnds() {
        let close = FullscreenRestorePolicy.closeInterval
        let resting = FullscreenRestorePolicy.restingInterval
        let length = FullscreenRestorePolicy.closeWatchLength
        #expect(close < resting)
        #expect(FullscreenRestorePolicy.lookInterval(sinceSign: .zero) == close)
        #expect(FullscreenRestorePolicy.lookInterval(sinceSign: .milliseconds(1500)) == close)
        #expect(FullscreenRestorePolicy.lookInterval(sinceSign: length - .milliseconds(1)) == close)
        #expect(FullscreenRestorePolicy.lookInterval(sinceSign: length) == resting)
        #expect(FullscreenRestorePolicy.lookInterval(sinceSign: .seconds(60)) == resting)
        // A clock that seems to run backwards is treated as no sign at all.
        #expect(FullscreenRestorePolicy.lookInterval(sinceSign: .milliseconds(-5)) == resting)
    }

    @Test func theCloseWatchOutlastsTheSlideIntoFullScreen() {
        // The slide into a full screen Space is an animation of about a second. The watch
        // covers it with several looks to spare.
        #expect(FullscreenRestorePolicy.closeWatchLength >= .seconds(2))
        #expect(FullscreenRestorePolicy.closeWatchLength / FullscreenRestorePolicy.closeInterval >= 4)
    }

    @Test func onlyASignDuringARestingWaitWakesTheWatch() {
        #expect(FullscreenRestorePolicy.signWakesWatch(sincePreviousSign: nil))
        #expect(FullscreenRestorePolicy.signWakesWatch(sincePreviousSign: .seconds(10)))
        // Notices a few milliseconds apart, as while a window is dragged to a new size, leave
        // the close watch's next look where it is.
        #expect(!FullscreenRestorePolicy.signWakesWatch(sincePreviousSign: .milliseconds(16)))
        #expect(!FullscreenRestorePolicy.signWakesWatch(sincePreviousSign: .seconds(2)))
    }

    @Test func anAppGivenUpOnIsLeftAloneForAWhile() {
        let pause = FullscreenRestorePolicy.pauseAfterGivingUp
        #expect(FullscreenRestorePolicy.mayTryAgain(sinceGivingUp: nil))
        #expect(!FullscreenRestorePolicy.mayTryAgain(sinceGivingUp: .zero))
        #expect(!FullscreenRestorePolicy.mayTryAgain(sinceGivingUp: pause - .milliseconds(1)))
        #expect(FullscreenRestorePolicy.mayTryAgain(sinceGivingUp: pause))
        // The pause is much longer than the resting look, so a window that will not leave is
        // not asked again every second.
        #expect(pause > FullscreenRestorePolicy.restingInterval * 10)
    }
}

@Suite struct ZoomGeometryTests {
    /// A 1440 by 900 main screen with a 24 pt menu bar and a 70 pt Dock at the bottom.
    static let mainVisible = CGRect(x: 0, y: 70, width: 1440, height: 806)
    static let mainFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
    /// A 1920 by 1080 screen to the right of it, bottoms aligned, no Dock.
    static let rightFrame = CGRect(x: 1440, y: 0, width: 1920, height: 1080)

    @Test func theVisibleFrameFlipsIntoAccessibilityCoordinates() {
        let frame = ZoomGeometry.accessibilityFrame(visibleFrame: Self.mainVisible, mainScreenHeight: 900)
        #expect(frame == CGRect(x: 0, y: 24, width: 1440, height: 806))
    }

    @Test func aScreenAboveTheMainOneHasANegativeY() {
        let above = CGRect(x: 0, y: 900, width: 1440, height: 900)
        #expect(ZoomGeometry.accessibilityFrame(visibleFrame: above, mainScreenHeight: 900).minY == -900)
    }

    @Test func theScreenHoldingMostOfTheWindowIsChosen() {
        let screens = [Self.mainFrame, Self.rightFrame]
        // In Accessibility coordinates the right screen spans y -180 to 900.
        let mostlyRight = CGRect(x: 1300, y: 100, width: 800, height: 600)
        #expect(ZoomGeometry.screenIndex(holding: mostlyRight, screenFrames: screens, mainScreenHeight: 900) == 1)
        let mostlyMain = CGRect(x: 100, y: 100, width: 800, height: 600)
        #expect(ZoomGeometry.screenIndex(holding: mostlyMain, screenFrames: screens, mainScreenHeight: 900) == 0)
        let offscreen = CGRect(x: -5000, y: -5000, width: 100, height: 100)
        #expect(ZoomGeometry.screenIndex(holding: offscreen, screenFrames: screens, mainScreenHeight: 900) == nil)
    }
}
