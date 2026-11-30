import Foundation

/// The four simplifications that each change a macOS setting the person could find, if they
/// knew where to look. Each starts off, so nothing on the Mac changes until the person turns
/// it on, and each needs no Accessibility access.
extension PreferenceChangeSpec {
    /// The order Settings lists them in, after Block full screen.
    public static let all: [PreferenceChangeSpec] = [
        desktopClickKeepsWindows, keepStageManagerOff, keepDockAsItIs, turnOffScreenCorners,
    ]

    /// Since macOS 14, a click on the desktop picture moves every window off the screen to
    /// show the desktop. System Settings, Desktop & Dock calls it "Click wallpaper to reveal
    /// desktop", with "Always" or "Only in Stage Manager". False is "Only in Stage Manager".
    public static let desktopClickKeepsWindows = PreferenceChangeSpec(
        info: SimplificationInfo(
            id: "desktop-click-keeps-windows",
            name: "Keep windows put when you click the desktop",
            shortName: "Desktop clicks",
            symbolName: "cursorarrow.click",
            summary: "Stops a click on the desktop picture from sweeping every window off the screen.",
            explanation: """
                Before, a click on an empty part of the desktop pushed every open window to the \
                edges of the screen, so it looked as if they had all gone. Now a click on the \
                desktop leaves your windows where they are. To have the old way back, turn this \
                switch off. If you change it yourself in System Settings, this switch turns off \
                and leaves your choice.
                """,
            picture: .windowsStayOnDesktopClick,
            needsAccessibility: false,
            isOnByDefault: false),
        changes: [(PreferenceKey(windowManager, "EnableStandardClickToShowDesktop"), .bool(false))],
        restartsDock: false,
        changedElsewhere: .handBack,
        checkInterval: 5,
        putBackNote: "Kept windows put when the desktop is clicked.")

    /// Stage Manager: one click on its button in Control Center turns it on.
    public static let keepStageManagerOff = PreferenceChangeSpec(
        info: SimplificationInfo(
            id: "keep-stage-manager-off",
            name: "Keep Stage Manager off",
            shortName: "Stage Manager",
            symbolName: "squares.leading.rectangle",
            summary: "Stops Stage Manager from turning on and shrinking your windows into a strip at the side.",
            explanation: """
                Stage Manager shows one app in the middle of the screen and shrinks the others \
                into a strip at the left. One click in Control Center turns it on, and then your \
                windows seem to have moved or gone. While this switch is on, Simpler Mac turns \
                Stage Manager back off within a second, however it was turned on. To use Stage \
                Manager, turn this switch off.
                """,
            needsAccessibility: false,
            isOnByDefault: false),
        changes: [(PreferenceKey(windowManager, "GloballyEnabled"), .bool(false))],
        restartsDock: false,
        changedElsewhere: .putBack,
        // Cheap: one read of a preference. Once a second puts Stage Manager back before the
        // person has started to use it.
        checkInterval: 1,
        putBackNote: "Turned Stage Manager back off.")

    /// The Dock's three locks. System Settings has no switch for them.
    public static let keepDockAsItIs = PreferenceChangeSpec(
        info: SimplificationInfo(
            id: "keep-dock-as-it-is",
            name: "Keep the Dock as it is",
            shortName: "Dock",
            symbolName: "dock.rectangle",
            summary: "Stops apps from being dragged out of the Dock, and the Dock from being resized or moved.",
            explanation: """
                Before, an app dragged out of the Dock disappeared from it, and a drag on the \
                Dock could make it bigger or smaller or move it to another edge of the screen. \
                Now the Dock stays as it is, which also means no app can be added to it. The \
                Dock disappears for a moment when you turn this on or off. To change the Dock, \
                turn this switch off.
                """,
            needsAccessibility: false,
            isOnByDefault: false),
        changes: [
            (PreferenceKey(dock, "contents-immutable"), .bool(true)),
            (PreferenceKey(dock, "size-immutable"), .bool(true)),
            (PreferenceKey(dock, "position-immutable"), .bool(true)),
        ],
        restartsDock: true,
        changedElsewhere: .handBack,
        checkInterval: 5,
        putBackNote: "Kept the Dock as it is.")

    /// Hot Corners, in System Settings, Desktop & Dock. Each corner has an action and a
    /// modifier, the keys that must be held for it.
    public static let turnOffScreenCorners = PreferenceChangeSpec(
        info: SimplificationInfo(
            id: "turn-off-screen-corners",
            name: "Turn off screen corners",
            shortName: "Screen corners",
            symbolName: "rectangle.inset.topleft.filled",
            summary: "Stops the screen from changing when the pointer goes into a corner.",
            explanation: """
                macOS can do something when the pointer reaches a corner of the screen, such as \
                spread out every window or start the screen saver, and it is easy to do by \
                accident. Now the corners do nothing. When you turn this switch off, each corner \
                does what it did before. The Dock disappears for a moment either way. If you set \
                a corner yourself in System Settings, this switch turns off and leaves your \
                choice.
                """,
            picture: .cornersDoNothing,
            needsAccessibility: false,
            isOnByDefault: false),
        changes: ["tl", "tr", "bl", "br"].flatMap { corner in
            [
                (PreferenceKey(dock, "wvous-\(corner)-corner"), PreferenceValue.int(noCornerAction)),
                (PreferenceKey(dock, "wvous-\(corner)-modifier"), PreferenceValue.int(0)),
            ]
        },
        restartsDock: true,
        changedElsewhere: .handBack,
        checkInterval: 5,
        putBackNote: "Turned off screen corners.")

    public static let windowManager = "com.apple.WindowManager"
    public static let dock = "com.apple.dock"

    /// The action a corner has when System Settings shows "-". 0 also reads as no action, but
    /// 1 is what System Settings writes.
    public static let noCornerAction = 1
}
