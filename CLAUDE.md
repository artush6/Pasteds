# Pasteds

A native macOS menu-bar clipboard manager. ⇧⌘V opens a shelf of clipboard history along the bottom of the screen, where clips can be searched, grouped and pasted back into the frontmost app. It is written in Swift with SwiftUI and AppKit and targets macOS 26. There is no Xcode project and no Swift package: plain `swiftc` scripts build everything.

## Commands

Run from the repository root.

| What | Command |
|---|---|
| Build `build/Pasteds.app` | `./build.sh` |
| Build universal (arm64 + x86_64) | `ARCHS="arm64 x86_64" ./build.sh` |
| Build, install to /Applications and launch | `./build.sh install` (quits and replaces the installed copy) |
| Run a disposable preview app with sample history | `./scripts/preview.sh` (`--empty`, `--dark`, `--light`, `--settings`) |
| Test history storage | `./scripts/test_store.sh` |
| Test preferences and capture pausing | `./scripts/test_settings.sh` |
| Test writing clips to the pasteboard | `./scripts/test_pasteboard.sh` |
| Test shelf keyboard and selection | `./scripts/test_keyboard.sh` (needs the logged-in display) |
| Test update checks | `./scripts/test_updates.sh` |
| Type-check everything (fast) | `swiftc -typecheck -swift-version 5 -target "$(uname -m)-apple-macos26.0" $(find Sources -name '*.swift')` |
| Release disk image | `./scripts/release.sh` (`--publish` tags and uploads; see README) |
| Regenerate icons | `./scripts/make_icon.sh` |

There is no linter. The bar is that the build produces **zero warnings**. Each test is a small executable compiled with only the sources it needs. It uses `precondition` and prints `PASS: …` on success, with a disposable store, preference suite and named pasteboard, so it never touches real history.

## Layout

```
Sources/
  App/                 Entry point (main.swift) and AppDelegate: menus, status item, launch wiring
  Core/                Logic and data. No SwiftUI. Compiled alone by the tests
    History/           Clip model, ClipStore (history.json + images on disk), ThumbnailCache
    Preferences/       AppSettings (UserDefaults), PreferenceKeys (every stored key + the pastel.* migration), option enums
    Updates/           UpdateChecker: reads the latest version from GitHub, never installs
  Platform/            macOS integrations behind small types: HotKey (Carbon), Paster (pasteboard
                       writes, ⌘V keystroke, Accessibility), PasteboardWatcher, AppMeta (app icons)
  Brand/               Accent colors, app Mark, Wordmark: shared by Shelf and Settings
  Shelf/               The clipboard panel feature: PanelController (+Input for keys and clicks),
                       ShelfPanel window, UIState, BarView and its subviews
  Settings/            Settings window: SettingsController, SettingsView, UpdateRow
    Controls/          Settings-only controls (rows, switch, button style, segments, keycaps)
Tests/                 Mirrors Sources/ by feature; one executable per *Tests.swift
  Preview/             PreviewMain.swift: the preview app used by scripts/preview.sh (not a test)
Resources/             Info.plist, icons. Copied into the bundle by build.sh
scripts/               Build, test, preview, release and icon scripts (+ Swift artwork generators)
docs/                  Screenshots used by README
```

## Where new code goes

- **A new feature** (a new window, panel or flow) gets its own folder under `Sources/`, next to `Shelf/` and `Settings/`. Its views, controller and view state live there.
- **Subviews used by one feature** stay in that feature's folder (`Shelf/ClipCard.swift`, `Settings/Controls/…`). Move one to a shared folder only once a second feature uses it.
- **Look and branding used by several features** (colors, marks, shared styles) go in `Brand/`.
- **Models, storage, preferences and other rules that don't draw anything** go in `Core/<area>/`. Core must not import SwiftUI. AppKit there is for system types (`NSImage`, `NSAppearance`, `NSWorkspace`), not views.
- **Anything that talks to macOS or an outside service** (pasteboard, hotkeys, Accessibility, Launch Services, network) goes behind a small type in `Platform/`. Features call that type and never the raw API. The exceptions are `UpdateChecker`'s one GitHub request and `SMAppService` login-item calls, which already live in their features.
- **Tests** go in `Tests/<same folder as the code>/`, with a script `scripts/test_<area>.sh` that compiles only the folders the test needs.
- `build.sh`, `test_keyboard.sh` and `preview.sh` find sources by folder, so new files need no script edits. `preview.sh` and `test_keyboard.sh` compile everything except `Sources/App/`.

## File rules

- One main type per file, named after it (`ClipStore.swift`). Extensions that split a big type by concern are `Type+Concern.swift` (`PanelController+Input.swift`), and stored properties stay in the main file.
- Aim for under ~300 lines. Past ~400, split by responsibility. `Shelf/BarView.swift` (~360 lines) is the largest. Its next split should move a section (toolbar, navigation, footer) into its own view.
- Everything is one module. Keep things `private` by default and widen to internal only when another file needs it. `private(set)` is preferred when another file only reads.
- Conventions in the code:
  - 4-space indentation.
  - `@MainActor` on state and UI classes.
  - `final class`.
  - Shared singletons as `static let shared`.
  - `///` doc comments that explain *why*.
  - `// MARK:` sections inside larger types.
- Log with `NSLog("Pasteds: …")`. User-facing text says "Pasteds".
- The app used to be called Pastel. New code says Pasteds everywhere. What still says Pastel is deliberate:
  - The bundle identifier `app.pastel.Pastel`. Changing it would reset preferences, the Accessibility grant and the login item for everyone who updates.
  - The migrations that carry old installs over: the `Pastel` history folder (`ClipStore`), the `pastel.*` preference keys (`PreferenceKeys.migrate`), and quitting or removing `Pastel.app` in `build.sh`.
- Every UserDefaults key lives in `PreferenceKeys` with the `pasteds.` prefix. Renaming a key means adding a migration, because stored keys hold people's preferences.
- `Resources/Info.plist` must stay at that path. Installed copies check for updates by reading `…/main/Resources/Info.plist` on GitHub (`UpdateChecker.manifestURL`).
- Code is compiled in Swift 5 language mode (`-swift-version 5`) by the Swift 6 compiler.

## Keeping this file true

Update this file in the same change whenever you add, move or rename a folder, feature, script or command, or change where something belongs.
