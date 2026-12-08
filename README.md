<p align="center"><img src="Resources/AppIcon.png" width="96" alt="Pastel icon"></p>

# pastel

A small, free, open-source clipboard shelf for macOS. Native Swift and SwiftUI, no third-party dependencies, no account, no subscription.

Copy something, and it stays close. Open the full-width shelf from any app, find an earlier clip, and paste it back where you were working.

## Features

- **Clipboard history** for text, links, images, and files, stored locally on your Mac.
- **A full-width overlay** above windows and the Dock, available even with empty history or no text field focused.
- **Groups** for clips you want to keep. Name them, choose colors, and drag clips into them.
- **Multi-select paste.** ⌘-click individual clips, ⇧-click a range, or use Select mode. Press Return to paste the selection together.
- **Light, Dark, and System appearance**, with smooth motion that respects Reduce Motion.
- **Settings** for appearance, text separators, pausing capture, and opening at login.
- **Keyboard shortcuts** for searching, navigation, pasting, and quick access to the first nine clips.

## Requirements and installation

macOS 26 or later and the Xcode command line tools. The repository currently ships source, not a signed/notarized download.

```sh
git clone https://github.com/artush6/Pastel.git
cd Pastel
./build.sh install
```

This builds `/Applications/Pastel.app` and launches it. Use `./build.sh` to build without installing; the result is `build/Pastel.app`.

For automatic pasting, enable Pastel in **System Settings → Privacy & Security → Accessibility**. If access is unavailable, you can still copy a clip from the shelf and paste with ⌘V. A locally rebuilt, ad-hoc-signed app may need its Accessibility permission toggled again.

## Using the shelf

| Shortcut | Action |
| --- | --- |
| ⇧⌘V | Open or close Pastel |
| ⌥⌘V | Fallback if another app owns ⇧⌘V |
| ← / → | Move between clips |
| ⇧← / ⇧→ | Extend the selection |
| ⌘-click | Add or remove a clip from the selection |
| ⇧-click | Select a range |
| ⌘A | Select all clips when the search field is empty or unfocused |
| Return | Paste the selection |
| ⇧Return | Copy the selection |
| ⌘1–9 | Paste one of the first nine visible clips |
| ⌘F / typing | Search |
| Tab / ⇧Tab | Cycle content types |
| ⌘Delete | Delete selected clips everywhere |
| ⌘, | Open Settings |
| Esc | Clear search, collapse multi-selection, then close |

The menu bar shows the shortcut Pastel successfully registered. Double-click a clip to paste it. The Select button makes multi-selection available without modifier keys.

### Pasting several clips

Selected clips are pasted in their visible order. Text and links become one text block, joined with a new line, blank line, or space according to Settings. Files remain a native selection of file URLs, so Finder can paste them together.

Images and mixed selections become one rich-text document with image attachments. Apps that accept RTFD receive the mixed content; plain-text destinations receive text and file paths, with `[Image]` marking image positions. Rich-text support varies by destination app. Missing files or images produce an error without replacing your existing clipboard.

### Keeping clips in groups

Create a group with **+**. Drag clips onto it, or right-click a selection and choose **Save to Group**. A clip can belong to several groups.

Right-click a group to rename it, change its color, or delete it. Deleting a group leaves its clips in history. Saved clips survive history cleanup and are exempt from the rolling limit of 500 ungrouped clips.

## Privacy

History and images live in `~/Library/Application Support/Pastel`. Preferences are stored in macOS UserDefaults. Pastel has no server, analytics, sync, or background network requests. It ignores common pasteboard markers used by password managers for concealed, transient, or automatically generated content. Ordinary copied content is stored locally, so pause capture when you need to.

## Development

```sh
./scripts/test_store.sh
./scripts/test_settings.sh
./scripts/test_pasteboard.sh
./scripts/test_keyboard.sh
./scripts/preview.sh
./scripts/preview.sh --empty
```

Tests use disposable stores, preference suites, and named pasteboards. They cover history migration, group retention, settings persistence, batch paste formats, and native keyboard/menu behavior. Keyboard tests and previews need access to the logged-in macOS display.

The preview is a separate app with sample history; it does not monitor the clipboard or use your real history. Regenerate the icon with `./scripts/make_icon.sh`. The artwork is defined by native paths in `scripts/Icon.swift`.

## Contributing

Issues and small, focused pull requests are welcome. Keep the app native, lightweight, and useful without an account. Run the relevant checks and describe any permission or destination-app limitations when changing paste behavior.

## License

[MIT](LICENSE). Free to use, modify, and share.
