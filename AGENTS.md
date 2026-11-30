# simpler-mac

Read `README.md` first for what the app is and how to build it.

## Product rules

- The app's name is **Simpler Mac**. The repo, package and executable are `simpler-mac`, and
  the bundle ID is `dev.lubelski.simpler-mac`. Until 2026-11-29 all of them were
  `mac-simplifying-tweaks` (owner's direction to rename, 2026-11-29).
- The built app is `Simpler Mac.app`, its `CFBundleName` plus `.app`. Keep it that way. An
  installed copy from before the rename finds its update in the zip by that name, so a
  different file name breaks updates for those copies.
- `SettingsCarryOver` copies settings from the old bundle ID once, on first launch. Keep it
  until no copy from before the rename (0.1.x) is left.
- Its user is not technical, and the app should be easy to understand, informative, helpful
  and graceful (owner's direction, 2026-11-30). Every word on screen is plain: no
  "Accessibility API", no "event tap", no "AX". On screen and in code, the things the app
  does are **simplifications**, not tweaks.
- A simplification is one kind of thing. Each is a type that conforms to `Simplification`,
  with a `SimplificationInfo`: a name, one sentence that says what the person will notice, an
  explanation (what macOS did before, what happens now, how to get the old way back), an
  optional picture drawn in SwiftUI, a short name and an icon for the Settings sidebar,
  whether it needs Accessibility access, and its default.
  It has `start()`, `stop()` (also runs on quit) and `switchedOff()` (only when the person
  turns it off). The list holds only simplifications, and every row works the same way.
- To add a simplification: one file with the type, and one line in `SimplificationRegistry`.
  Its rules go in `SimplerMacCore` with tests, and its system calls stay in the app target.
- Each simplification sets its own default, used until the person flips its switch. Block
  full screen starts on. One that changes a macOS setting starts off and changes nothing until
  switched on. The owner's words: "we don't need to do anything automatically, we just need to
  explain what the features are and make it easy to turn them off" (2026-11-30). Switches
  persist in `UserDefaults` as `TweakEnabled.<id>`, a key kept from before the rename. Never
  change that key or a shipped simplification's `id`.
- A simplification that changes a macOS setting saves the old values in Simpler Mac's own
  preferences and puts them back exactly when switched off, deleting a key that was not set
  before. The rules are in `PreferenceChanger`, tested against a fake store. Quitting leaves
  the setting in place.
- Show, don't tell (owner's direction, 2026-11-30: a wall of text "isn't what's going to
  help"). Accessibility access is asked for only when the person presses a button, never at
  launch: **Show Me Where** in Settings > System Access, or a **Show Me How…** that leads
  there. It opens System Settings at the right pane and floats a helper beside its window
  that pictures the switch to turn on and offers the app icon to drag into the list. When
  access is given the helper says so and closes. The page itself is the status, one sentence
  and that button, with the details behind a disclosure.
- No screen text names a System Settings pane, button or label. macOS renames them (macOS 27
  calls the pane "Device Control and Data Access"). Show the thing instead.
- While access is missing, each simplification that needs it shows as waiting, not broken.
  The app reads the access state every two seconds, since macOS sends no notice, and much
  faster while the helper is up.
- The menu bar icon is the app icon's switch, as a template image: knob right while at least
  one simplification is working, hollow knob left while none is.
- Block full screen has three layers: the event tap turns a click on the green button
  (`AXFullScreenButton`) into a zoom, the same tap drops Control-Command-F and Globe-F, and the
  backstop sets `AXFullScreen` back to false on any window that gets there anyway. Every
  decision is in `FullscreenEventFilter` and `FullscreenRestorePolicy`, tested.
- The event tap runs on its own thread, because finding what is under the pointer waits on
  the app there. Keep slow work out of the tap's callback: the system turns off a tap that
  answers slowly (the callback turns it back on).
- Never send an Accessibility request that can reach this app's own process from the tap's
  thread. macOS answers it inside this process on that thread, which runs SwiftUI views off
  the main thread and crashes the app (0.1.0 did). The tap checks the window server's list
  first and passes a click on this app's own windows untouched.
- Native full screen is what Block full screen avoids, for two reasons: it moves the window to a
  Space of its own, and it takes over the whole display with no visible way back. No
  exceptions for video yet. When video gets one, it should fill the display on the current
  Space, not open a new Space.
- The app is not sandboxed and has no entitlements: a sandboxed app cannot use the
  Accessibility API on other apps, and the hardened runtime needs no entitlement for it.
- Settings is a resizable window whose sidebar has headings: General (General, System
  Access), Simplifications (one page per simplification, from `SimplificationRegistry`) and
  Other (Debugging), last. Keep font weight constant across hover and selection. The headings
  and the missing Experiments section depart from the shared Mac app scheme (owner's
  direction, 2026-11-30).
- Debugging lists recent activity: each time a simplification stepped in or changed a
  setting. It lives in memory only. It stays as the last section for now. How to package it
  for a non-technical user is undecided (owner, 2026-11-30).
- Target the current macOS only. SwiftUI first, AppKit only where needed. No third-party
  dependencies beyond Sparkle.
- Use placeholder names in fixtures, samples, and renders. No real names or emails.

## Working here

- Someone may be using this Mac. Do not launch the app, open a window, take focus, or change
  system settings. Use `scripts/render-previews.sh` for evidence, and look at the PNGs in
  `build/renders`. It runs the bundle's binary with `--render-previews`, which sets the
  activation policy to prohibited, draws offscreen, and starts no simplification.
- In renders the switches draw without the accent color, since an app that is never active
  draws its switches that way. The knob's side shows on or off.
- `scripts/bundle.sh` builds `build/Simpler Mac.app` and installs nothing. It
  signs with `SIMPLER_MAC_SIGNING_IDENTITY`, else a Developer ID, else a
  `simpler-mac development` certificate, else ad hoc. An ad hoc build loses its
  Accessibility grant on every rebuild, which a development certificate would fix. Do not
  create certificates unless the owner asks.
- Run `swift build` and `swift test` before committing.
- Never change a macOS setting on this Mac to test a simplification: no `defaults write`, no
  `killall Dock`. The owner uses it. Test against the fake preference store.
- The Accessibility calls, the event tap and the setting changes can only be tried on a real
  screen. A pull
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

- `Sources/simpler-mac/AppUpdater.swift` is the only file that imports Sparkle.
  Views ask `AppUpdater.isAvailable` and show no update UI when it is false.
- Only a build from `scripts/release.sh` has a feed URL and public key, so only it updates.
  An update installs and relaunches as soon as it is downloaded, since the simplifications keep
  nothing in memory that matters.
- `scripts/release.sh --check` and `--dry-run` change nothing. Run a real release only when
  the owner asks. Do not generate Sparkle keys or touch the Keychain.
- Never push to `main`. A push to `main` may ship a release.
