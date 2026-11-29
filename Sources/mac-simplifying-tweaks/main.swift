import AppKit
import MacSimplifyingTweaksCore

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

MacSimplifyingTweaksApp.main()
