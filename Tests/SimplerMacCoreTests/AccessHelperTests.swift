import CoreGraphics
import Foundation
import Testing
@testable import SimplerMacCore

@Suite struct AccessHelperPlacementTests {
    static let screen = CGRect(x: 0, y: 0, width: 1512, height: 944)
    static let panel = CGSize(width: 420, height: 160)

    @Test func goesBelowTheWindowCenteredUnderTheList() {
        let window = CGRect(x: 300, y: 400, width: 715, height: 500)
        let (frame, side) = AccessHelperPlacement.place(panel: Self.panel, besides: window, on: Self.screen)
        #expect(side == .below)
        #expect(frame.maxY == window.minY - AccessHelperPlacement.gap)
        let listMidX = (window.minX + AccessHelperPlacement.sidebarWidth + window.maxX) / 2
        #expect(frame.midX == listMidX)
        #expect(Self.screen.contains(frame))
    }

    @Test func belowStaysOnScreenWhenTheWindowHangsOffTheSide() {
        let window = CGRect(x: 1100, y: 400, width: 715, height: 500)
        let (frame, side) = AccessHelperPlacement.place(panel: Self.panel, besides: window, on: Self.screen)
        #expect(side == .below)
        #expect(frame.maxX <= Self.screen.maxX - AccessHelperPlacement.gap)
    }

    @Test func goesToTheRightWhenThereIsNoRoomBelow() {
        let window = CGRect(x: 100, y: 60, width: 715, height: 800)
        let (frame, side) = AccessHelperPlacement.place(panel: Self.panel, besides: window, on: Self.screen)
        #expect(side == .right)
        #expect(frame.minX == window.maxX + AccessHelperPlacement.gap)
        #expect(Self.screen.contains(frame))
        #expect(!frame.intersects(window))
    }

    @Test func goesToTheLeftWhenThereIsNoRoomBelowOrRight() {
        let window = CGRect(x: 700, y: 60, width: 715, height: 800)
        let (frame, side) = AccessHelperPlacement.place(panel: Self.panel, besides: window, on: Self.screen)
        #expect(side == .left)
        #expect(frame.maxX == window.minX - AccessHelperPlacement.gap)
        #expect(Self.screen.contains(frame))
    }

    @Test func sitsOverTheBottomOfAWindowThatFillsTheScreen() {
        let window = Self.screen
        let (frame, side) = AccessHelperPlacement.place(panel: Self.panel, besides: window, on: Self.screen)
        #expect(side == .over)
        #expect(Self.screen.contains(frame))
        #expect(frame.minY == Self.screen.minY + AccessHelperPlacement.gap)
    }

    @Test func worksOnASecondScreen() {
        let second = CGRect(x: 1512, y: -200, width: 1920, height: 1055)
        let window = CGRect(x: 1800, y: 300, width: 715, height: 500)
        let (frame, side) = AccessHelperPlacement.place(panel: Self.panel, besides: window, on: second)
        #expect(side == .below)
        #expect(second.contains(frame))
    }
}

@Suite struct ScreenGeometryTests {
    @Test func flipsWindowServerCoordinates() {
        // A window 100 points below the top of a 944-point main display, 500 tall.
        let rect = CGRect(x: 40, y: 100, width: 700, height: 500)
        let frame = ScreenGeometry.appKitFrame(fromWindowServer: rect, mainDisplayHeight: 944)
        #expect(frame == CGRect(x: 40, y: 344, width: 700, height: 500))
    }

    @Test func picksTheScreenThatHoldsMostOfTheWindow() {
        let main = CGRect(x: 0, y: 0, width: 1512, height: 944)
        let second = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let window = CGRect(x: 1400, y: 100, width: 700, height: 500)
        #expect(ScreenGeometry.screen(holding: window, among: [main, second]) == second)
        let lost = CGRect(x: 9000, y: 9000, width: 700, height: 500)
        #expect(ScreenGeometry.screen(holding: lost, among: [main, second]) == main)
    }
}

@Suite struct SettingsWindowFinderTests {
    @Test func picksTheLargestOrdinaryWindowOfSystemSettings() {
        let windows = [
            WindowServerWindow(ownerPID: 7, layer: 0, alpha: 1, bounds: CGRect(x: 0, y: 0, width: 400, height: 300)),
            WindowServerWindow(ownerPID: 7, layer: 0, alpha: 1, bounds: CGRect(x: 10, y: 10, width: 715, height: 600)),
            // Another app's bigger window.
            WindowServerWindow(ownerPID: 8, layer: 0, alpha: 1, bounds: CGRect(x: 0, y: 0, width: 1500, height: 900)),
            // A floating layer, a hidden window, and a small sheet.
            WindowServerWindow(ownerPID: 7, layer: 3, alpha: 1, bounds: CGRect(x: 0, y: 0, width: 1000, height: 900)),
            WindowServerWindow(ownerPID: 7, layer: 0, alpha: 0, bounds: CGRect(x: 0, y: 0, width: 1000, height: 900)),
            WindowServerWindow(ownerPID: 7, layer: 0, alpha: 1, bounds: CGRect(x: 0, y: 0, width: 300, height: 200)),
        ]
        #expect(SettingsWindowFinder.mainWindow(of: 7, in: windows) == CGRect(x: 10, y: 10, width: 715, height: 600))
        #expect(SettingsWindowFinder.mainWindow(of: 9, in: windows) == nil)
    }
}

@Suite struct AccessHelperFlowTests {
    static let start = Date(timeIntervalSinceReferenceDate: 1000)
    static func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    @Test func showsThePanelOnceSystemSettingsOpens() {
        var flow = AccessHelperFlow()
        #expect(!flow.isActive)
        flow.start(at: Self.start)
        #expect(flow.isActive)
        #expect(!flow.showsPanel)
        #expect(flow.step(isTrusted: false, settingsWindowVisible: false, at: Self.at(0.5)) == .none)
        #expect(!flow.showsPanel)
        #expect(flow.step(isTrusted: false, settingsWindowVisible: true, at: Self.at(1)) == .none)
        #expect(flow.showsPanel)
        #expect(!flow.showsSuccess)
    }

    @Test func showsSuccessThenFinishes() {
        var flow = AccessHelperFlow()
        flow.start(at: Self.start)
        _ = flow.step(isTrusted: false, settingsWindowVisible: true, at: Self.at(1))
        #expect(flow.step(isTrusted: true, settingsWindowVisible: true, at: Self.at(5)) == .showSuccess)
        #expect(flow.showsPanel)
        #expect(flow.showsSuccess)
        // The success state stays up for its time, even if System Settings closes meanwhile.
        #expect(flow.step(isTrusted: true, settingsWindowVisible: false, at: Self.at(5.5)) == .none)
        #expect(flow.showsSuccess)
        #expect(flow.step(isTrusted: true, settingsWindowVisible: false,
                          at: Self.at(5.05 + AccessHelperFlow.successDuration)) == .finish)
        #expect(!flow.isActive)
        #expect(flow.step(isTrusted: true, settingsWindowVisible: false, at: Self.at(9)) == .none)
    }

    @Test func accessGivenBeforeTheWindowShowsStillShowsSuccess() {
        var flow = AccessHelperFlow()
        flow.start(at: Self.start)
        #expect(flow.step(isTrusted: true, settingsWindowVisible: false, at: Self.at(1)) == .showSuccess)
        #expect(flow.showsSuccess)
    }

    @Test func closesWhenSystemSettingsCloses() {
        var flow = AccessHelperFlow()
        flow.start(at: Self.start)
        _ = flow.step(isTrusted: false, settingsWindowVisible: true, at: Self.at(1))
        for look in 1..<AccessHelperFlow.missesBeforeClose {
            #expect(flow.step(isTrusted: false, settingsWindowVisible: false, at: Self.at(1 + Double(look) / 10)) == .none)
            #expect(flow.showsPanel)
        }
        #expect(flow.step(isTrusted: false, settingsWindowVisible: false, at: Self.at(3)) == .close)
        #expect(!flow.isActive)
    }

    @Test func aMomentWithoutTheWindowDoesNotClose() {
        var flow = AccessHelperFlow()
        flow.start(at: Self.start)
        _ = flow.step(isTrusted: false, settingsWindowVisible: true, at: Self.at(1))
        for round in 0..<3 {
            for look in 1..<AccessHelperFlow.missesBeforeClose {
                #expect(flow.step(isTrusted: false, settingsWindowVisible: false,
                                  at: Self.at(Double(round) + Double(look) / 10)) == .none)
            }
            #expect(flow.step(isTrusted: false, settingsWindowVisible: true, at: Self.at(Double(round) + 0.95)) == .none)
        }
        #expect(flow.showsPanel)
    }

    @Test func givesUpIfSystemSettingsNeverOpens() {
        var flow = AccessHelperFlow()
        flow.start(at: Self.start)
        #expect(flow.step(isTrusted: false, settingsWindowVisible: false, at: Self.at(AccessHelperFlow.openingLimit - 1)) == .none)
        #expect(flow.step(isTrusted: false, settingsWindowVisible: false, at: Self.at(AccessHelperFlow.openingLimit)) == .close)
        #expect(!flow.isActive)
    }

    @Test func pressingTheButtonAgainStartsOver() {
        var flow = AccessHelperFlow()
        flow.start(at: Self.start)
        _ = flow.step(isTrusted: false, settingsWindowVisible: true, at: Self.at(1))
        flow.start(at: Self.at(2))
        #expect(flow.phase == .openingSettings(since: Self.at(2)))
        flow.cancel()
        #expect(flow.phase == .idle)
    }
}
