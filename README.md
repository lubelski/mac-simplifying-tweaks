<p align="center"><img src="docs/icon.png" width="128" alt="Simpler Mac icon: a switch turned on"></p>

# Simpler Mac

A menu bar app that switches off the confusing parts of macOS, for someone who wants the Mac
to stay put. Each change it makes is a **tweak**: one switch with one plain sentence that
says what it does. Every tweak is on once you allow the app to work, and you can turn any of
them off from the menu bar.

The first tweak is **Block full screen**: it stops windows from filling the whole screen by
accident. macOS has no setting for that, so the tweak works in three layers:

1. A click on a window's green button zooms the window to fill the screen's free area instead
   of taking it into full screen.
2. The full screen shortcuts, Control-Command-F and Globe-F, do nothing.
3. A window that goes full screen another way, such as from the View menu or a video's full
   screen button, is brought straight back out.

More tweaks will follow, each one a switch in the same list.

## What it needs

- macOS 27.
- Accessibility access, in System Settings, Privacy & Security, Accessibility. The app asks
  for it only when you click **Allow…** in its menu, never at launch. Until then each tweak
  that needs it shows as waiting.

## Build

```sh
swift build && swift test
scripts/bundle.sh            # builds "build/Simpler Mac.app", launches nothing
scripts/render-previews.sh   # draws the panel and Settings to build/renders, no window
scripts/render-icon.sh       # redraws the app icon from Sources/SimplerMacCore/AppIconDrawing.swift
```

Run the built bundle, not `swift run`. The bundle carries the Info.plist that keeps the app out
of the Dock and the SDK stamp that gives it the current look.

Releases are signed with a Developer ID, notarized, and published as GitHub Releases that the
app updates from with Sparkle. `scripts/release.sh --check` says whether a Mac can release.

## The rename

Up to version 0.1.1 the app was `mac-simplifying-tweaks`, with the bundle ID
`dev.lubelski.mac-simplifying-tweaks`. It is now `simpler-mac`, with the bundle ID
`dev.lubelski.simpler-mac`. macOS sees a new bundle ID as a new app, so a copy that updates
across the rename:

- keeps its settings: the first launch copies them from the old preferences, once
  (`SettingsCarryOver`);
- asks for Accessibility access again, since macOS keys that grant on the bundle ID;
- registers its own login item if the old app was set to open at login;
- keeps its old file name, `mac-simplifying-tweaks.app`, because Sparkle installs an update
  where the old copy was. Renaming it to `Simpler Mac.app` in Finder is safe.

## How it is built

- `Sources/SimplerMacCore`: the `Tweak` protocol, the `TweakController` that starts
  and stops tweaks from their switches and the Accessibility state, and the rules each tweak
  follows, such as which clicks and keys Block full screen drops. No UI and no system calls,
  so it is all tested.
- `Sources/simpler-mac`: the app. The menu bar panel, Settings, the updater, and
  each tweak's system side: event taps and Accessibility calls.

To add a tweak, write one type that conforms to `Tweak` in a file of its own, and add one line
to `TweakRegistry`.
