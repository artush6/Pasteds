# How Pasteds is built

This explains how the app is put together, for someone opening the code for the first time. For "which file does X", see [CODEBASE_MAP.md](CODEBASE_MAP.md). For step-by-step flows (copy, paste, drag…), see [DATA_FLOW.md](DATA_FLOW.md). For the reasons behind the choices, see [DECISIONS.md](DECISIONS.md).

## The app in one paragraph

Pasteds runs in the menu bar with no Dock icon. Every 0.35 seconds it looks at the clipboard. When something new was copied, it saves it as a **clip** in a JSON file in Application Support. Pressing ⇧⌘V slides a floating **shelf** up from the bottom of the screen. The shelf shows the clips; you search, select and press Return, and Pasteds puts the clip back on the clipboard, switches to the app you were in, and presses ⌘V for you.

## Words used in the code

| Word | Meaning |
|---|---|
| **Clip** | One saved copy: text, link, image or files (`Clip`, `ClipKind`). |
| **History** | All clips, newest first. Ordinary clips are trimmed by the limit and lifetime chosen in Settings. |
| **Group** | A named, colored list of clips the user wants to keep (`ClipGroup`). Clips in a group are never trimmed. A clip can be in several groups. |
| **Shelf** / **panel** / **bar** | The window that slides up. `PanelController` runs it, `ShelfPanel` is the window, `BarView` is what's drawn inside. The three names grew over time; they mean the same thing. |
| **Destination** | The app that was in front when the shelf opened. Pasting goes there. |
| **Paste stack** | "Paste One by One": the first clip is pasted, then each ⌘V in the destination pastes the next (`PasteStack`). |
| **Rich text** | The formatted copy (RTF or HTML) saved next to a text clip's plain text. |
| **Recognized text** | Text read from an image clip by Vision, so search can find screenshots. |

## The big picture

```
                         ┌──────────────── App/ ────────────────┐
                         │ main.swift → AppDelegate             │
                         │ creates everything at launch, owns   │
                         │ the menu-bar item and the app menu   │
                         └───────────────┬──────────────────────┘
                                         │ creates
   ┌──────────────┬──────────────┬───────┴───────┬───────────────┬──────────────┐
   ▼              ▼              ▼               ▼               ▼              ▼
PasteboardWatcher HistoryRetention ImageTextIndexer PanelController  HotKey   SettingsController
 (Platform/)     (Core/Retention)  (ImageText/)     (Shelf/)        (Platform/)  (Settings/)
   │                 │               │             │  owns UIState, PasteStack,
   │ adds clips      │ trims         │ adds OCR    │  PreviewController, ShelfPanel
   ▼                 ▼               ▼             ▼
 ┌────────────────────────── ClipStore (Core/History) ──────────────────────────┐
 │ the one list of clips and groups; saves history.json, Images/, RichText/     │
 └──────────────────────────────────────────────────────────────────────────────┘
                 AppSettings (Core/Preferences) is read by most of the above.
```

There is exactly one `ClipStore` (`ClipStore.shared`), one `AppSettings`, one `UpdateChecker` and one `SettingsController`. Everything that changes history goes through `ClipStore`; nothing else writes `history.json`.

## The layers

The code is split by **what it does**, and each layer may only use the ones below it.

| Layer | Folders | May use | Rule |
|---|---|---|---|
| App | `App/` | everything | Starts the app and wires parts together. No feature logic. |
| Features | `Shelf/`, `Settings/`, `PasteStack/`, `ImageText/` | Brand, Platform, Core | One folder per thing the user sees or does. |
| Look | `Brand/` | SwiftUI | Colors and marks shared by the shelf and Settings. |
| Platform | `Platform/` | Core, macOS APIs | Small wrappers around macOS: pasteboard, hotkey, Accessibility, Vision, app icons. Features call these, never the raw macOS API. |
| Core | `Core/` | Foundation, a little AppKit | Data and rules: clips, storage, preferences, retention, text transforms, update version checks. No SwiftUI, no windows. |

Why bother: Core can be compiled and tested without the UI, and when macOS changes an API, only one small Platform file changes. Two known exceptions are listed in AGENTS.md (the update request and the login-item calls).

Inside Core, each area is a folder (`History`, `Preferences`, `Retention`, `Transforms`, `Updates`), and the test scripts compile one area alone. So `History` must not use `Preferences` and vice versa. Code that needs both (like `HistoryRetention`) gets its own area.

## What happens at launch

`Sources/App/main.swift` starts `NSApplication` as an *accessory* app (menu bar only, no Dock icon; `LSUIElement` in Info.plist says the same) and hands control to `AppDelegate.applicationDidFinishLaunching`, which runs in this order:

1. Sets the app icon and applies the Light/Dark/System appearance from Settings.
2. Builds the app menu (needed so ⌘C/⌘V/⌘A work in text fields).
3. Starts `HistoryRetention` (trims old clips now, then on every change and every hour).
4. Starts `ImageTextIndexer` (reads text in any image clip that hasn't been read yet).
5. Starts `PasteboardWatcher` (the 0.35 s clipboard check).
6. Creates `PanelController` (builds the shelf window, hidden).
7. Creates `HotKey` and registers the saved shortcut (⇧⌘V, or ⌥⌘V if another app owns ⇧⌘V).
8. Connects Settings to the hotkey, so recording a new shortcut can try it live.
9. Creates the menu-bar item, and watches the paste stack to show "3" next to the icon while pasting one by one.
10. On the very first run only, turns on Open at Login.
11. Starts `UpdateChecker` (first check 8 s after launch, at most once a day).
12. Asks for Accessibility access if it isn't granted. Passing `--show` opens the shelf right away.

On quit, `applicationWillTerminate` clears history if "Clear on quit" is on, then waits for the last save to finish.

## Who owns what

- `AppDelegate` owns the watcher, retention, indexer, panel controller, hotkey and status item. They live as long as the app.
- `PanelController` owns the shelf window, its `UIState` (search text, selection, content types, open group, which popover is open…), the `PasteStack` and the `PreviewController`. It is split into three files by concern: the main file (show/hide, paste, copy), `+Input` (keyboard and click handling) and `+Drag` (dragging clips out).
- SwiftUI views never call macOS or the store's writers directly for paste/copy/delete. They get a `ShelfActions` value of closures from `PanelController` and call those. This keeps all the "do something" code in one place.
- `SettingsController` owns the Settings window. It doesn't know about `HotKey`; `AppDelegate` gives it two closures (`changeShortcut`, `pauseShortcut`) instead.

## The shelf window

The shelf is an `NSPanel` with `.nonactivatingPanel`. That one flag is the trick behind the whole app: the shelf can take keyboard input **without** becoming the active app, so the app you were typing in stays "the destination" and Pasteds can paste back into it. Other details:

- It floats 12 pt inside the screen's left, right and bottom edges, with rounded corners. Every size is in `ShelfMetrics`, because the window and the view must agree on them.
- It sits at `.statusBar` level, joins every Space and full-screen apps, and overlaps the Dock (`ShelfPanel.constrainFrameRect` returns the frame unchanged).
- Its content is SwiftUI (`BarView`) inside an `NSHostingView`. The window itself is clear; `BarView` draws the solid rounded shape and the window's shadow follows it.
- It has two heights. While several clips are being picked, or a paste failed, `BarView` sets `UIState.showsFooter` and `PanelController.resizeForFooter` grows the window upwards by the footer's height. The footer is always laid out under the clips and simply uncovered, so nothing else moves. This makes the content taller than the window most of the time, which is why `BarView` pins it to the top.
- The header (`Header/`) is one row. `HeaderLayout` centres the groups between the name and the icons, and `GroupBarFit` works out how many groups fit from their text widths, before anything is drawn.
- Keys are handled by an `NSEvent` local monitor in `PanelController+Input`, not by SwiftUI, because the panel must decide per key whether the search field or the shelf gets it.
- It hides when you click outside it or it loses key focus, except while a menu, a popover (`UIState.hasOpenPopover`) or a drag is in progress.
- Show and hide animate (slide 12 pt and fade), and skip the animation when Reduce Motion is on.

## Threads

Almost everything is `@MainActor`: the store, settings, controllers and views all run on the main thread. That keeps the code simple, and the work is small. The few things that run elsewhere:

- `ClipStore.save()` encodes and writes `history.json` on a private serial queue (`pasteds.io`), so typing in the shelf never waits on the disk. `flushPendingWrites()` waits for it at quit and in tests.
- `TextRecognizer` runs Vision OCR in an async task; the result comes back to the main actor.
- `UpdateChecker` makes its network request with `async/await`.
- `UsageReporter` sends with `async/await` too, and reads crash reports in a background task.
- `ThumbnailCache` is an `NSCache` that is safe to touch from any thread.

Timers that must keep running during menus and drags are added in `.common` run-loop mode.

## Permissions

| Permission | Needed for | Without it |
|---|---|---|
| Accessibility | Sending ⌘V into the destination app (`Paster.sendPasteKeystroke`) and noticing ⌘V during Paste One by One (`PasteKeyMonitor`) | The clip is still put on the clipboard; the user presses ⌘V themselves. One by one doesn't start. |
| Login item | Open at Login (`SMAppService.mainApp`) | The app opens only when launched. |
| Finder automation (release only) | `scripts/release.sh` arranging the DMG window | The release script stops with a message. |

The global hotkey uses Carbon's `RegisterEventHotKey`, which needs **no** permission. The app is not sandboxed and has no entitlements file.

## Building, testing, releasing

- **No Xcode project, no Swift package.** `build.sh` passes every `.swift` file under `Sources/` to `swiftc` in one call, producing one module. It then assembles `build/Pasteds.app` by hand (Info.plist, icons, license) and signs it ad hoc. `./build.sh install` replaces `/Applications/Pasteds.app` and launches it.
- **Tests are small programs.** Each `scripts/test_*.sh` compiles only the source folders its test needs plus one file from `Tests/`, runs it, and prints `PASS: …`. Failures stop at a `precondition`. They use throwaway folders, preference suites and named pasteboards, so they never touch your real history or clipboard. `test_keyboard.sh`, `test_shelf.sh` and `preview.sh` compile everything except `App/` and need a logged-in screen.
- **Preview app.** `scripts/preview.sh` builds a separate "Pasteds Preview" app with sample clips (`Tests/Preview/PreviewMain.swift`), for looking at the UI and taking screenshots without touching real data.
- **Release.** `scripts/release.sh` builds a universal (Apple silicon + Intel) app, makes the drag-to-install DMG, and with `--publish` tags `v<version>` and uploads it to GitHub Releases. Installed copies learn about the new version by reading `Resources/Info.plist` on GitHub's `main` branch.

The quality bar is **zero compiler warnings**; there's no linter.

## Where to go next

- To find the file for a feature: [CODEBASE_MAP.md](CODEBASE_MAP.md)
- To follow a copy or a paste through the code: [DATA_FLOW.md](DATA_FLOW.md)
- Before changing a stored format, a name, or the build: [DECISIONS.md](DECISIONS.md)
