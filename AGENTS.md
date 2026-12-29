# Pasteds: rules for coding agents

A native macOS menu-bar clipboard manager. ⇧⌘V opens a floating shelf of clipboard history at the bottom of the screen, where clips can be searched, grouped and pasted back into the frontmost app. It is written in Swift with SwiftUI and AppKit and targets macOS 26. There is no Xcode project and no Swift package: plain `swiftc` scripts build everything.

This file holds the rules for anyone, human or agent, changing the code. `CLAUDE.md` only imports it, so Claude Code and Codex read the same rules. The explanations live in `docs/`:

| Read | When you need to know |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | How the app is put together: the parts, who owns what, threads, build, permissions |
| [docs/CODEBASE_MAP.md](docs/CODEBASE_MAP.md) | Which file does what, and step-by-step recipes for common changes |
| [docs/DATA_FLOW.md](docs/DATA_FLOW.md) | What happens on copy, open, paste, drag, OCR, cleanup, update check; what is on disk |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Why things are the way they are, and what must not be changed lightly |

Read the doc that covers the area before changing it, and update it in the same change (see "Keeping the docs true" below).

## Commands

Run from the repository root.

| What | Command |
|---|---|
| Build `build/Pasteds.app` | `./build.sh` |
| Build universal (arm64 + x86_64) | `ARCHS="arm64 x86_64" ./build.sh` |
| Build, install to /Applications and launch | `./build.sh install` (quits and replaces the installed copy) |
| Run a disposable preview app with sample history | `./scripts/preview.sh` (`--empty`, `--dark`, `--light`, `--settings`, `--state=group\|multi\|search\|types\|groups\|preview`, `--many-groups`) |
| Test history storage | `./scripts/test_store.sh` |
| Test preferences and capture pausing | `./scripts/test_settings.sh` |
| Test writing clips to the pasteboard | `./scripts/test_pasteboard.sh` |
| Test shelf keyboard and selection | `./scripts/test_keyboard.sh` (needs the logged-in display) |
| Test the shelf's window, search, Select and header | `./scripts/test_shelf.sh` (needs the logged-in display) |
| Test update checks | `./scripts/test_updates.sh` |
| Test anonymous usage and crash reports | `./scripts/test_usage.sh` |
| Test text transforms | `./scripts/test_transforms.sh` |
| Test reading text in images | `./scripts/test_ocr.sh` |
| Type-check everything (fast) | `swiftc -typecheck -swift-version 5 -target "$(uname -m)-apple-macos26.0" $(find Sources -name '*.swift')` |
| Release disk image | `./scripts/release.sh` (`--publish` tags and uploads; see README) |
| Regenerate icons | `./scripts/make_icon.sh` |

There is no linter. The bar is that the build produces **zero warnings**. Each test is a small executable compiled with only the sources it needs. It uses `precondition` and prints `PASS: …` on success, with a disposable store, preference suite and named pasteboard, so it never touches real history.

## Layout

```
Sources/
  App/                 Entry point (main.swift) and AppDelegate: menus, status item, launch wiring
  Core/                Logic and data. No SwiftUI. Compiled alone by the tests
    History/           Clip model, ClipStore (history.json, Images/ and RichText/ on disk), ThumbnailCache
    Preferences/       AppSettings (UserDefaults), PreferenceKeys (every stored key + the pastel.* migration),
                       Shortcut, option enums (HistoryLimit, HistoryLifetime, …)
    Retention/         HistoryRetention: applies the history limit and lifetime from Settings
    Transforms/        TextTransform: trim, case, JSON, link-tracking removal (pure functions)
    Updates/           UpdateChecker: reads the latest version from GitHub, never installs
    Usage/             UsageReporter: anonymous usage and crash reports, off until the person agrees
  Platform/            macOS integrations behind small types: HotKey (Carbon), Paster (pasteboard
                       writes incl. formatting, ⌘V keystroke, Accessibility), PasteboardWatcher,
                       PasteKeyMonitor (notices ⌘V in other apps), TextRecognizer (Vision OCR), AppMeta
  Brand/               Accent colors, app Mark, Wordmark: shared by Shelf and Settings
  Shelf/               The clipboard panel feature: PanelController (+Input for keys and clicks, +Drag for
                       dragging clips out), ShelfPanel window, ShelfMetrics (every size), UIState,
                       ShelfActions, BarView and its subviews (ClipCard, ClipMenu, ShelfFooter,
                       ClipEditor), ClipDragItem, ClipDrop
    Header/            The one header row: ShelfHeader, the icon controls, search and type selector, the
                       group bar, the full group list and the group editor
    Preview/           The Space preview: PreviewController (floating panel) and its views
  PasteStack/          Paste One by One: each ⌘V in another app pastes the next selected clip
  ImageText/           ImageTextIndexer: reads text in image clips in the background, for search
  Settings/            Settings window: SettingsController, SettingsView, History/Privacy sections, UpdateRow
    Controls/          Settings-only controls (section, rows, switch, button style, segments, keycaps,
                       ShortcutRecorder)
Tests/                 Mirrors Sources/ by feature; one executable per *Tests.swift
  Preview/             PreviewMain.swift: the preview app used by scripts/preview.sh (not a test)
Resources/             Info.plist, icons. Copied into the bundle by build.sh
scripts/               Build, test, preview, release and icon scripts (+ Swift artwork generators)
docs/                  The project docs (ARCHITECTURE, CODEBASE_MAP, DATA_FLOW, DECISIONS) and README screenshots
```

## Where new code goes

- **A new feature** (a new window, panel or flow) gets its own folder under `Sources/`, next to `Shelf/` and `Settings/`. Its views, controller and view state live there.
- **Subviews used by one feature** stay in that feature's folder (`Shelf/ClipCard.swift`, `Settings/Controls/…`). Move one to a shared folder only once a second feature uses it.
- **Look and branding used by several features** (colors, marks, shared styles) go in `Brand/`.
- **Models, storage, preferences and other rules that don't draw anything** go in `Core/<area>/`. Core must not import SwiftUI. AppKit there is for system types (`NSImage`, `NSAppearance`, `NSWorkspace`), not views.
- **Anything that talks to macOS or an outside service** (pasteboard, hotkeys, Accessibility, Launch Services, Vision, network) goes behind a small type in `Platform/`. Features call that type and never the raw API. The exceptions are `UpdateChecker`'s one GitHub request, `UsageReporter`'s request to PostHog and `SMAppService` login-item calls, which already live in their features.
- **Core code that needs two Core areas** (like `HistoryRetention`, which reads Preferences and changes History) gets its own `Core/<area>/` folder, because each test script compiles one area alone: History can't import Preferences, and Preferences can't import History.
- **Tests** go in `Tests/<same folder as the code>/`, with a script `scripts/test_<area>.sh` that compiles only the folders the test needs.
- `build.sh`, `test_keyboard.sh`, `test_shelf.sh` and `preview.sh` find sources by folder, so new files need no script edits. The last three compile everything except `Sources/App/`.

## File rules

- One main type per file, named after it (`ClipStore.swift`). Extensions that split a big type by concern are `Type+Concern.swift` (`PanelController+Input.swift`), and stored properties stay in the main file.
- Aim for under ~300 lines. Past ~400, split by responsibility. `Shelf/PanelController.swift` (~305 lines) is the largest. Its next split should move the window's size and show/hide into `PanelController+Window.swift`, as keys (`+Input`) and dragging (`+Drag`) already were.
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
- Reports (`UsageReporter`) never contain clips, file names, app names or typed text. Count a feature with a case in `UsageFeature`; don't add free text to an event.
- Every UserDefaults key lives in `PreferenceKeys` with the `pasteds.` prefix. Renaming a key means adding a migration, because stored keys hold people's preferences.
- Formatted text is stored as the original RTF or HTML file in `RichText/`, named by `Clip.richName`. Deleting or editing a clip must remove that file (`ClipStore.deleteFiles`).
- `Resources/Info.plist` must stay at that path. Installed copies check for updates by reading `…/main/Resources/Info.plist` on GitHub (`UpdateChecker.manifestURL`).
- Code is compiled in Swift 5 language mode (`-swift-version 5`) by the Swift 6 compiler.

`Sources/` is this project's source folder (the `src/` of other projects). Swift tooling expects `Sources/`, so it keeps that name; see DECISIONS.md.

## Keeping the docs true

Docs that drift are worse than none. Update them in the same change as the code:

| You changed | Update |
|---|---|
| A folder, feature, script or command, or where something belongs | This file (Layout, Commands, Where new code goes) and docs/CODEBASE_MAP.md |
| Which object owns or starts another, threading, build, permissions | docs/ARCHITECTURE.md |
| What happens on copy, paste, drag, cleanup or update; anything written to disk or UserDefaults | docs/DATA_FLOW.md |
| A choice someone could reasonably undo by mistake (a format, a trade-off, a rejected option) | Add an entry to docs/DECISIONS.md. Never rewrite an old entry: mark it superseded and add a new one |
| What a user sees or does | README.md |

Write for a person who doesn't know the code: say what something does and why, in plain words, and name the file. Don't paste code into the docs; point to it.
