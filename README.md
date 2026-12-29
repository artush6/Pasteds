<p align="center"><img src="Resources/AppIcon.png" width="96" alt="Pasteds icon"></p>

# Pasteds

A small, free, open-source clipboard shelf for macOS. Native Swift and SwiftUI, no third-party dependencies, no account, no subscription.

Copy something, and it stays close. Open the shelf from any app, find an earlier clip, and paste it back where you were working.

## Features

- **Clipboard history** for text, links, images, and files, stored locally on your Mac.
- **Keeps formatting.** Text copied with bold, links or styles pastes back the same way. ⌥↩ pastes it as plain text.
- **A floating shelf** along the bottom of the screen, above windows and the Dock, available even with empty history or no text field focused.
- **Groups** for clips you want to keep. Name them, choose colors, drag clips into them, or onto **+** to start a new one, and arrange them in your own order.
- **Multi-select paste.** ⌘-click individual clips, ⇧-click a range, or click the Select icon. Press Return to paste the selection together, or **Paste One by One** so each ⌘V pastes the next clip.
- **Preview** any clip with Space: full text, the whole image, or the file in Quick Look.
- **Drag clips into other apps.** While you drag, the shelf steps aside so you can reach fields it was covering.
- **Search text inside images**, read on your Mac with Apple's Vision framework.
- **Edit and transform text**: fix a clip in place, trim it, change its case, format JSON, or strip tracking from links.
- **Light, Dark, and System appearance**, with smooth motion that respects Reduce Motion.
- **Settings** for appearance, your own shortcut, apps to ignore, how long and how much history to keep, clearing on quit, text separators, pausing capture, and opening at login.
- **Keyboard shortcuts** for searching, navigation, pasting, and quick access to the first nine clips.

## Installation

Pasteds needs macOS 26 or later, on Apple silicon or Intel.

1. [Download Pasteds.dmg](https://github.com/artush6/Pasteds/releases/latest/download/Pasteds.dmg).
2. Open it and drag Pasteds into Applications.
3. Press ⇧⌘V from any app. You can choose a different shortcut in **Settings → System**.

Pasteds isn't notarized yet. The first time you open it, macOS may say it can't verify the app: open **System Settings → Privacy & Security** and choose **Open Anyway**. You only do this once.

### Updates

Pasteds looks for a new version once a day by reading the version number on this repository's `main` branch. It never downloads or installs anything by itself. When there is a new version, Settings and the menu bar offer a **Download** button: quit Pasteds, open the new disk image, and drag it into Applications. Turn off automatic checks, or check right away, in **Settings → Updates**.

### Building from source

With the Xcode command line tools installed:

```sh
git clone https://github.com/artush6/Pasteds.git
cd Pasteds
./build.sh install
```

This builds `/Applications/Pasteds.app` and launches it. Use `./build.sh` to build without installing; the result is `build/Pasteds.app`.

For automatic pasting, enable Pasteds in **System Settings → Privacy & Security → Accessibility**. If access is unavailable, you can still copy a clip from the shelf and paste with ⌘V. A locally rebuilt, ad-hoc-signed app may need its Accessibility permission toggled again.

## Using the shelf

| Shortcut | Action |
| --- | --- |
| ⇧⌘V | Open or close Pasteds (change it in Settings) |
| ⌥⌘V | Fallback if another app owns ⇧⌘V |
| ← / → | Move between clips |
| ⇧← / ⇧→ | Extend the selection |
| ⌘-click | Add or remove a clip from the selection |
| ⇧-click | Select a range |
| ⌘A | Select all clips when the search field is empty or unfocused |
| Return | Paste the selection |
| ⌥Return | Paste the selection as plain text |
| ⇧Return | Copy the selection |
| Space | Preview the selected clip (when the search is empty) |
| ⌘1–9 | Paste one of the first nine visible clips |
| ⌘F / typing | Search |
| Tab / ⇧Tab | Cycle content types (use the filter icon to show several types at once) |
| ⌘Delete | Delete selected clips everywhere |
| ⌘, | Open Settings |
| Esc | Close the preview, close the search, leave multi-selection, then close the shelf |

The menu bar shows the shortcut Pasteds successfully registered. Double-click a clip to paste it. The icons at the right of the shelf are search, content types, Select and close; point at one to see its name and shortcut. Select makes multi-selection available without modifier keys. While several clips are selected, a row with **Copy**, **One by One** and **Paste** appears under them. Right-click a clip for Quick Look, Paste as Plain Text, Edit Text…, Transform, Copy Text from Image, and Never Save from <app>.

### Pasting one by one

Select several clips and choose **One by One** in the footer, or **Paste One by One** in their menu. Pasteds pastes the first clip, then each time you press ⌘V in that app, the next clip is pasted. The menu bar shows how many are left and offers **Stop**; copying something else also ends it. This needs the same Accessibility access as automatic paste, and Pasteds only listens for ⌘V while one-by-one pasting is active.

### Dragging clips

Drag a clip, or a selection of text clips, into any app that accepts text, images, or files. As soon as the pointer leaves the shelf, the shelf fades and lets the mouse through, so fields it was covering can take the drop. It comes back when you let go. Drop clips onto a group to add them, or onto **+** to start a new group with them.

### Pasting several clips

Selected clips are pasted in their visible order. Text and links become one text block, joined with a new line, blank line, or space according to Settings. Files remain a native selection of file URLs, so Finder can paste them together.

Several images are pasted as separate pictures, the way Photos copies them, so chat apps, browsers, Mail, Notes and Finder receive every image. A few apps take only the first picture from such a paste; they do the same with images copied in Photos.

Mixed selections (text with images or files) become one rich-text document with image attachments. Apps that accept RTFD receive the mixed content; plain-text destinations receive text and file paths, with `[Image]` marking image positions. Rich-text support varies by destination app. Missing files or images produce an error without replacing your existing clipboard.

### Keeping clips in groups

Create a group with **+**. Drag clips onto it, or right-click a selection and choose **Save to Group**. A clip can belong to several groups.

Drag a group to put it where you want it; the order is yours and never changes by itself. When there are more groups than fit, the first ones stay on the shelf and the rest are behind **N more**, a list with a search field where you can drag groups up onto the shelf. A group opened from that list takes the last place on the shelf while it's open.

Right-click a group to rename it, change its color, move it, or delete it. Deleting a group leaves its clips in history. Saved clips survive history cleanup and are exempt from the rolling limit of 500 ungrouped clips.

## Privacy

History, images and formatted text live in `~/Library/Application Support/Pasteds`. Preferences are stored in macOS UserDefaults. Text in images is read on your Mac by Apple's Vision framework, and nothing is uploaded. Pasteds has no account, server or sync. It goes online for two things. The daily update check downloads one public file from GitHub and sends nothing about you or your clips; you can turn it off in Settings. And if you agree, Pasteds sends anonymous reports to PostHog in the EU: which features were used that day, the versions of Pasteds and macOS, and where in the code it crashed. Reports carry a random number that stays the same, not your name; it's deleted from your Mac when you turn them off. Reports are off until you agree; if you haven't chosen in Settings, Pasteds asks once, on the second launch. You can change your answer in **Settings → Privacy**. Reports never contain clips, file names, app names or anything you type. It ignores common pasteboard markers used by password managers for concealed, transient, or automatically generated content, and never saves copies from the apps listed in **Settings → Privacy** (common password managers are listed by default). In **Settings → History** you can keep clips for a day, a week, a month, or forever, cap how many are kept, and clear history when you quit. Clips saved to groups are kept until you remove them. Ordinary copied content is stored locally, so pause capture when you need to.

## Development

New to the code? Start with these. They explain the app for a person, not just for tools:

| Read | To learn |
| --- | --- |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | How the app is put together: its parts, what starts what, threads, permissions, build and release |
| [docs/CODEBASE_MAP.md](docs/CODEBASE_MAP.md) | Which file does what, and step-by-step recipes for common changes |
| [docs/DATA_FLOW.md](docs/DATA_FLOW.md) | What happens when you copy, open the shelf, paste, drag; what is stored on disk |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Why things are built this way, and what not to change lightly |
| [AGENTS.md](AGENTS.md) | The working rules: commands, folder layout, where new code goes, file rules |

```sh
./scripts/test_store.sh
./scripts/test_settings.sh
./scripts/test_pasteboard.sh
./scripts/test_keyboard.sh
./scripts/test_shelf.sh
./scripts/test_updates.sh
./scripts/test_transforms.sh
./scripts/test_ocr.sh
./scripts/preview.sh
./scripts/preview.sh --empty
```

Tests use disposable stores, preference suites, and named pasteboards. They cover history migration, group retention, settings persistence, batch paste formats, the shelf's window and header, and native keyboard/menu behavior. Keyboard and shelf tests and previews need access to the logged-in macOS display.

The preview is a separate app with sample history; it does not monitor the clipboard or use your real history. Regenerate the icon with `./scripts/make_icon.sh`. The artwork is defined by native paths in `scripts/Icon.swift`.

## Contributing

Issues and small, focused pull requests are welcome. Keep the app native, lightweight, and useful without an account. Run the relevant checks and describe any permission or destination-app limitations when changing paste behavior.

## License

[MIT](LICENSE). Free to use, modify, and share.

## Releasing

1. Raise `CFBundleShortVersionString` (and `CFBundleVersion`) in `Resources/Info.plist`.
2. Commit and push `main`.
3. Run `./scripts/release.sh --publish`.

The script builds a universal app, lays out the drag-to-install disk image (`build/Pasteds.dmg`), tags `v<version>`, and uploads the image as the latest GitHub release. The website and the in-app Download button always point to `releases/latest/download/Pasteds.dmg`. Run `./scripts/release.sh` without `--publish` to build the image only. The first run asks to let your terminal control Finder, which arranges the installer window.

To ship a download that opens without the Gatekeeper warning, set `PASTEL_SIGN_IDENTITY` to a Developer ID Application certificate and `PASTEL_NOTARY_PROFILE` to a `notarytool` keychain profile. The script then signs, notarizes, and staples the image.
