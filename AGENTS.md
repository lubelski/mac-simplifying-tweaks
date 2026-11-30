# mac-simplifying-tweaks

Read `README.md` first for what the app is and how to build it.

## Product rules

- The app's display name is **Simpler Mac**. The repo, package, executable, `.app` folder,
  and bundle ID (`dev.lubelski.mac-simplifying-tweaks`) use the repo name.
- Its user is not technical. Every word on screen is plain: no "Accessibility API", no "event
  tap", no "AX". A tweak's sentence says what the person will notice.
- A tweak is one kind of thing. Every tweak is a type that conforms to `Tweak`, has a name,
  one sentence, an on and off switch, and `start()` and `stop()`. The list holds only tweaks,
  and every row works the same way. Do not add a second kind of row.
- To add a tweak: one file with the type, and one line in `TweakRegistry`. Its rules go in
  `MacSimplifyingTweaksCore` with tests, and its system calls stay in the app target.
- A tweak's switch is on unless the person turned it off, so a tweak starts working as soon
  as the access it needs is allowed. Switches persist in `UserDefaults` as
  `TweakEnabled.<id>`. Never change a shipped tweak's `id`.
- Accessibility access is asked for only from the **Allow…** button, never at launch. While it
  is missing, the menu says so plainly, and each tweak that needs it shows as waiting, not
  broken. The app reads the access state every two seconds, since macOS sends no notice.
- Block full screen has three layers: the event tap turns a click on the green button
  (`AXFullScreenButton`) into a zoom, the same tap drops Control-Command-F and Globe-F, and the
  backstop sets `AXFullScreen` back to false on any window that gets there anyway. Every
  decision is in `FullscreenEventFilter` and `FullscreenRestorePolicy`, tested.
- The event tap runs on its own thread, because finding what is under the pointer waits on
  the app there. Keep slow work out of the tap's callback: the system turns off a tap that
  answers slowly (the callback turns it back on).
- Native full screen is what this tweak avoids, for two reasons: it moves the window to a
  Space of its own, and it takes over the whole display with no visible way back. No
  exceptions for video yet. When video gets one, it should fill the display on the current
  Space, not open a new Space.
- The app is not sandboxed and has no entitlements: a sandboxed app cannot use the
  Accessibility API on other apps, and the hardened runtime needs no entitlement for it.
- Settings has General, Tweaks, Experiments, and Debugging. A new section goes above
  Experiments. Debugging is always last. Keep font weight constant across hover and
  selection.
- Experiments are switches in Settings, off by default, backed by the `Experiment` enum.
  There are none yet.
- Debugging lists recent activity: each time a tweak stepped in. It lives in memory only.
- Target the current macOS only. SwiftUI first, AppKit only where needed. No third-party
  dependencies beyond Sparkle.
- Use placeholder names in fixtures, samples, and renders. No real names or emails.

## Working here

- Someone may be using this Mac. Do not launch the app, open a window, take focus, or change
  system settings. Use `scripts/render-previews.sh` for evidence, and look at the PNGs in
  `build/renders`. It runs the bundle's binary with `--render-previews`, which sets the
  activation policy to prohibited, draws offscreen, and starts no tweak.
- In renders the switches draw without the accent color, since an app that is never active
  draws its switches that way. The knob's side shows on or off.
- `scripts/bundle.sh` builds `build/mac-simplifying-tweaks.app` and installs nothing. It
  signs with `MAC_SIMPLIFYING_TWEAKS_SIGNING_IDENTITY`, else a Developer ID, else a
  `mac-simplifying-tweaks development` certificate, else ad hoc. An ad hoc build loses its
  Accessibility grant on every rebuild, which a development certificate would fix. Do not
  create certificates unless the owner asks.
- Run `swift build` and `swift test` before committing.
- The Accessibility calls and the event tap can only be tried on a real screen. A pull
  request lists what is left to try there.

## Branches, checks and merging

Agents may merge their own pull requests autonomously in this project (owner's direction,
2026-11-29). This includes implementation subagents.

- Work on task branches in worktrees. Never push to `main` directly.
- Review the diff and run `swift build` and `swift test` before merging. The pull request
  says what passed, what was not run, and what is left to try on screen.
- Squash-merge by default. The permission to merge is not a duty to merge a change with
  unresolved risks or failing checks.
- A pull request that changes this file is not covered. The owner approves it, and a session
  that changes agent rules deploys it (owner's direction, 2026-11-29).

## Updates and releases

- `Sources/mac-simplifying-tweaks/AppUpdater.swift` is the only file that imports Sparkle.
  Views ask `AppUpdater.isAvailable` and show no update UI when it is false.
- Only a build from `scripts/release.sh` has a feed URL and public key, so only it updates.
  An update installs and relaunches as soon as it is downloaded, since the tweaks keep
  nothing in memory that matters.
- `scripts/release.sh --check` and `--dry-run` change nothing. Run a real release only when
  the owner asks. Do not generate Sparkle keys or touch the Keychain.
- Never push to `main`. A push to `main` may ship a release.
