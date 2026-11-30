import AppKit
import ServiceManagement
import SimplerMacCore

// `--render-previews <folder>` draws the panel and Settings to PNG files and exits, without
// starting the app: no windows, no menu bar item, no focus, no event taps, and none of the
// real preferences.
let arguments = CommandLine.arguments
if let index = arguments.firstIndex(of: PreviewRenderer.argument) {
    guard index + 1 < arguments.count else {
        print("\(PreviewRenderer.argument) needs an output folder.")
        exit(2)
    }
    let folder = URL(filePath: (arguments[index + 1] as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    MainActor.assumeIsolated { PreviewRenderer.render(to: folder) }
    exit(0)
}

// Settings from before the rename, when the bundle ID was dev.lubelski.mac-simplifying-tweaks.
// This runs before anything reads or writes the preferences, and only once.
let carriedOver = SettingsCarryOver.run(
    old: UserDefaults.standard.persistentDomain(forName: SettingsCarryOver.oldDomain), into: .standard)
if carriedOver.registersLoginItem {
    // The old login item belongs to the old bundle ID, and this app can't remove it. Register
    // this one so the Open at login switch, which came across on, tells the truth.
    try? SMAppService.mainApp.register()
}

SimplerMacApp.main()
