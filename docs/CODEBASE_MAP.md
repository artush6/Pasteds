# Codebase map

Where each piece of Pasteds lives. Start from the question you have ("where is the right-click menu?") in the first table; the second part lists every file; the last part walks through common changes step by step.

All paths are under `Sources/` unless they start with `Tests/`, `scripts/` or `Resources/`.

## "Where is…?"

| I want to change… | Look in |
|---|---|
| What gets saved when something is copied, and what's skipped | `Platform/PasteboardWatcher.swift` |
| How clips are stored, deduplicated, deleted, grouped | `Core/History/ClipStore.swift` |
| What a clip holds | `Core/History/Clip.swift`, kinds in `Core/History/ClipKind.swift` |
| What search matches | `Clip.matches` in `Core/History/Clip.swift` |
| How a clip is put back on the clipboard (formatting, several clips, images, files) | `Platform/Paster.swift` |
| The ⌘V that Pasteds sends into the other app | `Paster.sendPasteKeystroke` in `Platform/Paster.swift`, timing in `PanelController.paste` |
| Opening and closing the shelf, its position, animation | `Shelf/PanelController.swift` |
| The shelf's sizes: margins, corners, height, cards | `Shelf/ShelfMetrics.swift` |
| Any keyboard shortcut inside the shelf (arrows, Return, Esc, ⌘1–9, Tab, Space…) | `Shelf/PanelController+Input.swift` |
| The shelf's overall layout, clip row, empty state | `Shelf/BarView.swift` |
| The header: name, "Paused" and update chips | `Shelf/Header/ShelfHeader.swift` |
| The header's icons and the search field | `Shelf/Header/ShelfControls.swift`, look in `IconControl.swift` |
| The content type popover | `Shelf/Header/TypeSelector.swift` |
| Which groups fit on the header, "N more" | `Shelf/Header/GroupBar.swift`, the rule in `GroupBarFit.swift` |
| The list of every group, dragging them into order | `Shelf/Header/GroupList.swift`, `GroupRow.swift` |
| One clip card (header color, app icon, text/image/file body) | `Shelf/ClipCard.swift` |
| The right-click menu on a clip | `Shelf/ClipMenu.swift` |
| The row under the clips while picking several ("Paste N", "One by One") or after an error | `Shelf/ShelfFooter.swift` |
| Selection, search text, content types, open group, open popovers | `Shelf/UIState.swift` |
| Group tabs, the group name/color popover | `Shelf/Header/GroupTab.swift`, `Shelf/Header/GroupEditor.swift`, colors in `Shelf/GroupColor+Tint.swift` |
| Dragging clips out to other apps | `Shelf/PanelController+Drag.swift`, `Shelf/ClipDragItem.swift` |
| Dropping clips onto a group or **+** | `Shelf/ClipDrop.swift`, used by `GroupTab`, `GroupRow` and `GroupBar` |
| The Space preview window | `Shelf/Preview/` |
| The text editor popover | `Shelf/ClipEditor.swift` |
| Trim / case / JSON / link-cleaning transforms | `Core/Transforms/TextTransform.swift` |
| Paste One by One | `PasteStack/PasteStack.swift`, ⌘V detection in `Platform/PasteKeyMonitor.swift` |
| Reading text in images | `ImageText/ImageTextIndexer.swift` (when), `Platform/TextRecognizer.swift` (how) |
| History limit and lifetime | Options in `Core/Preferences/HistoryLimit.swift`, `HistoryLifetime.swift`; applied by `Core/Retention/HistoryRetention.swift` |
| Any preference and its stored key | `Core/Preferences/AppSettings.swift`, keys in `Core/Preferences/PreferenceKeys.swift` |
| The global shortcut | `Platform/HotKey.swift` (registering), `Core/Preferences/Shortcut.swift` (the value), `Settings/Controls/ShortcutRecorder.swift` (recording it) |
| The menu-bar icon and its menu, the app menu, launch order | `App/AppDelegate.swift` |
| The Settings window | `Settings/SettingsController.swift` (window, actions), `Settings/SettingsView.swift` (sections 01, 02, 05, 06), `HistorySettings.swift` (03), `PrivacySettings.swift` (04), `UpdateRow.swift` |
| Settings controls (switch, segments, rows, buttons) | `Settings/Controls/` |
| The orange accent, app mark, wordmark | `Brand/` |
| App icons and card header colors | `Platform/AppMeta.swift` |
| Image thumbnails | `Core/History/ThumbnailCache.swift` |
| Update checks | `Core/Updates/UpdateChecker.swift`, UI in `Settings/UpdateRow.swift` |
| Anonymous usage and crash reports | `Core/Usage/`, the question in `App/UsagePrompt.swift`, the switch in `Settings/PrivacySettings.swift` |
| Version number, bundle ID, minimum macOS | `Resources/Info.plist` |
| Build, install, release | `build.sh`, `scripts/release.sh` |
| App icon artwork, DMG background | `scripts/Icon.swift`, `scripts/make_icon.sh`, `scripts/DMGBackground.swift` |

## Every file

### App/ — start-up and wiring

| File | What it does |
|---|---|
| `main.swift` | Starts the app as a menu-bar-only (accessory) app with `AppDelegate`. |
| `AppDelegate.swift` | Creates every long-lived part at launch, registers the shortcut, builds the app menu and the menu-bar menu, handles Clear History, Open at Login, Pause Capture, and clearing on quit. |

### Core/ — data and rules (no SwiftUI)

| File | What it does |
|---|---|
| `History/Clip.swift` | One saved copy and its search matching. |
| `History/ClipKind.swift` | Text, link, image, file; decides whether text is a link. |
| `History/ClipGroup.swift` | A group: name, color, ordered clip IDs. |
| `History/GroupColor.swift` | The list of group colors (the actual tints are in `Shelf/GroupColor+Tint.swift`). |
| `History/ClipStore.swift` | The single source of truth for clips and groups. Adds, bumps duplicates to the top, deletes files, trims, saves `history.json`, migrates the old `Pastel` folder. |
| `History/ThumbnailCache.swift` | Small cached previews of image clips so scrolling stays smooth. |
| `Preferences/AppSettings.swift` | Every preference as a published property, saved to UserDefaults on change. |
| `Preferences/PreferenceKeys.swift` | Every UserDefaults key, plus the migration from old `pastel.*` keys. |
| `Preferences/AppTheme.swift`, `PasteSeparator.swift`, `HistoryLimit.swift`, `HistoryLifetime.swift` | The choices offered in Settings. |
| `Preferences/Shortcut.swift` | A key combination (key code + modifiers), its display, and the ⇧⌘V / ⌥⌘V defaults. |
| `Retention/HistoryRetention.swift` | Applies the limit and lifetime at launch, when they change, and hourly. |
| `Transforms/TextTransform.swift` | Pure text-in, text-out fixes offered in the clip menu. |
| `Updates/UpdateChecker.swift` | Reads the latest version from GitHub once a day and compares versions. Never downloads. |
| `Usage/UsageReporter.swift` | Anonymous reports, off until the person agrees: when to send, what is in an event, and forgetting it all. |
| `Usage/UsageFeature.swift` | The features that are counted. Add a case here, then call `UsageReporter.shared.used(…)` where the feature starts. |
| `Usage/CrashReport.swift` | Takes the kind of crash and the function names out of a macOS crash report, and nothing else. |

### Platform/ — wrappers around macOS

| File | Wraps |
|---|---|
| `PasteboardWatcher.swift` | Polling the clipboard and turning a new copy into a clip. |
| `Paster.swift` | Writing clips to a pasteboard, posting ⌘V, checking/asking for Accessibility. |
| `PasteKeyMonitor.swift` | A global key monitor that notices ⌘V in other apps. |
| `HotKey.swift` | Carbon global hotkey registration. |
| `TextRecognizer.swift` | Vision OCR on an image file. |
| `AppMeta.swift` | App icons, app names, and a header color computed from each icon. |

### Features

| File | What it does |
|---|---|
| `Shelf/PanelController.swift` | Runs the shelf: show/hide, remembering the destination app, paste, copy, delete, preview. |
| `Shelf/PanelController+Input.swift` | Every key and click while the shelf is open. |
| `Shelf/PanelController+Drag.swift` | Fades the shelf out of the way while a clip is dragged out. |
| `Shelf/ShelfPanel.swift` | The `NSPanel` subclass: can become key, overlaps the Dock, never beeps. |
| `Shelf/UIState.swift` | Search text, selection (single, ⌘-click, ⇧-range, Select), content types, open group, popover/preview flags, paste error, and which clips are visible. |
| `Shelf/ShelfMetrics.swift` | Every size of the shelf, shared by its window and its views. |
| `Shelf/ShelfActions.swift` | The closures views call to paste, copy, delete, drag, preview, edit. |
| `Shelf/BarView.swift` | The shelf's shape, the clip row and the empty state; puts the header and footer around them. |
| `Shelf/ClipCard.swift`, `ClipMenu.swift`, `ClipEditor.swift`, `ShelfFooter.swift`, `KeyHint.swift` | Parts of the shelf. |
| `Shelf/Header/ShelfHeader.swift`, `HeaderLayout.swift` | The header row, and the layout that keeps the groups centred. |
| `Shelf/Header/ShelfControls.swift`, `IconControl.swift`, `TypeSelector.swift` | Search, content types, Select and close; one icon button; the type popover. |
| `Shelf/Header/GroupBar.swift`, `GroupTab.swift`, `GroupBarFit.swift` | History and the groups that fit, dragging them into order, **N more** and **+**. |
| `Shelf/Header/GroupList.swift`, `GroupRow.swift`, `GroupEditor.swift` | The list of every group; the name and color editor. |
| `Shelf/ClipDragItem.swift`, `ClipDrop.swift` | What a dragged clip carries; reading clips dropped on a group. |
| `Shelf/Preview/PreviewController.swift` | The floating preview window above the shelf. |
| `Shelf/Preview/ClipPreviewView.swift`, `RichTextView.swift`, `FilePreview.swift` | What the preview shows: formatted text, full image, or Quick Look. |
| `PasteStack/PasteStack.swift` | Paste One by One. |
| `ImageText/ImageTextIndexer.swift` | Reads text in image clips one at a time in the background. |
| `Settings/SettingsController.swift` | The Settings window and its actions (login item, Accessibility, ignored apps, clear history, shortcut). |
| `Settings/SettingsView.swift`, `HistorySettings.swift`, `PrivacySettings.swift`, `UpdateRow.swift` | The Settings sections. |
| `Settings/Controls/*` | Controls used only by Settings. |
| `Brand/Accent.swift`, `Mark.swift`, `Wordmark.swift` | Shared look. |

### Outside Sources/

| Path | What it is |
|---|---|
| `Tests/<Area>/*Tests.swift` | One test program per file, mirroring `Sources/`. |
| `Tests/Preview/PreviewMain.swift` | The preview app with sample clips (not a test). |
| `scripts/test_*.sh` | Build and run one test program each. |
| `scripts/preview.sh` | Build and open the preview app. |
| `scripts/release.sh` | Build the DMG, optionally publish a GitHub release. |
| `scripts/make_icon.sh`, `Icon.swift`, `DMGBackground.swift` | Generate the icon and DMG artwork from code. |
| `Resources/` | `Info.plist` (version, bundle ID), icons. |
| `build/` | Build output. Not in git. |

## Recipes

Each recipe ends the same way: `./build.sh` with zero warnings, run the matching `scripts/test_*.sh`, try it with `./scripts/preview.sh` or `./build.sh install`, and update the docs (AGENTS.md, "Keeping the docs true").

### Add a new preference

1. Add the key to `Core/Preferences/PreferenceKeys.swift` with the `pasteds.` prefix.
2. If it's a choice of options, add an enum next to the others in `Core/Preferences/`.
3. Add a `@Published` property to `AppSettings` with a `didSet` that saves it, and read it in `init` with a default.
4. Add a row in the right section of `Settings/SettingsView.swift` (or `HistorySettings`/`PrivacySettings`), using `SettingRow` and the controls in `Settings/Controls/`.
5. Read `AppSettings.shared.<name>` where the behavior lives.
6. Add a check to `Tests/Preferences/AppSettingsTests.swift` that the value survives a reload.

### Add a shelf keyboard shortcut

1. Add a branch in `handle(_:)` in `Shelf/PanelController+Input.swift`. Return `nil` when the key is used, `event` to let it through to the search field.
2. Mind the order: ⌘ shortcuts are checked first, then plain keys, then typing-to-search.
3. Add it to the shortcut table in `README.md`, and to the `hint` of its icon in `Shelf/Header/ShelfControls.swift` if it has one.
4. Add a case to `Tests/Shelf/KeyboardTests.swift`, or to `ShelfTests.swift` if it needs the shelf's real view.

### Add an item to the clip's right-click menu

1. Add a `Button` in `Shelf/ClipMenu.swift`. `clips` there is the whole selection when the clicked clip is part of it.
2. If it pastes, copies, deletes, previews or edits, call the matching `ShelfActions` closure. If it needs something new from the controller, add a closure to `ShelfActions` and fill it in `PanelController.buildPanel`.
3. If it changes stored clips, add a method to `ClipStore` rather than editing clips from the view.

### Add a text transform

1. Add a case to `Core/Transforms/TextTransform.swift`, with its title and its branch in `apply`. Return `nil` when it changes nothing, so the menu hides it.
2. Add a check to `Tests/Transforms/TextTransformTests.swift`. The menu picks it up automatically.

### Add a new kind of thing to remember per clip

1. Add an **optional** property to `Clip`. Optional means old `history.json` files still load (see DECISIONS.md, "history.json is a compatibility contract").
2. Fill it where the clip is made (`PasteboardWatcher.capture`) or later through a `ClipStore` method.
3. If it points to a file, delete that file in `ClipStore.deleteFiles`.
4. Add a load-old-history case to `Tests/History/ClipStoreTests.swift`.

### Add a new window or feature

1. Make a folder under `Sources/` named after the feature, next to `Shelf/` and `Settings/`.
2. Put its controller, views and view state there. Use `Platform/` types for anything macOS, `ClipStore` for history.
3. Create it in `AppDelegate` if it lives for the whole app.
4. Add it to the Layout in `AGENTS.md`, this map, and ARCHITECTURE.md.

### Add a test

1. Create `Tests/<Area>/<Thing>Tests.swift` with a `@main struct` that runs `precondition`s and prints `PASS: …`.
2. Create `scripts/test_<area>.sh` by copying a similar script and listing only the source folders the test needs.
3. Add the command to the table in `AGENTS.md`.

### Ship a new version

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Commit and push `main`.
3. `./scripts/release.sh --publish`. It refuses to run if `main` isn't pushed or the version already exists.

Pushing `main` with a higher version is what tells installed copies an update exists, so push the version bump only when the release is ready to go out.
