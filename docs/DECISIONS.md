# Decisions

Why Pasteds is built the way it is. Each entry says what was chosen, why, what it costs, and when to reconsider it. Read the relevant entry before "fixing" something that looks odd: most odd-looking things here are on purpose.

Add new entries at the bottom with the next number. Don't rewrite an old entry when a decision changes: mark it **Superseded by #N** and add a new one, so the history of the reasoning stays readable.

Dates come from the git history. Where the original reason wasn't written down, the entry says the reason is **inferred** from the code.

---

## 1. Native Swift, SwiftUI and AppKit, with no third-party dependencies

*2026-12-08 · d0d10d4*

**Chosen:** Plain Swift, with SwiftUI for views and AppKit for windows, menus and the pasteboard. No packages.

**Why:** A clipboard manager lives in the menu bar all day and touches sensitive data. Native code keeps it small and fast, follows macOS behavior (appearance, Reduce Motion, Quick Look, Vision), and there's no outside code that could change under it.

**Cost:** Everything (hotkey, update check, DMG layout) is written by hand.

**Reconsider if:** a feature would need a large, well-maintained library (for example sync).

## 2. No Xcode project and no Swift package: `swiftc` scripts build everything

*2026-12-08 · d0d10d4*

**Chosen:** `build.sh` passes every file in `Sources/` to one `swiftc` call and assembles the `.app` by hand.

**Why:** The whole build fits in one short, readable script. There is no project file to break or merge, and nothing hidden in Xcode settings.

**Cost:** Every build compiles everything (a few seconds today). No Xcode debugger or previews out of the box. New source files are picked up automatically, but new resources must be copied in `build.sh`.

**Reconsider if:** builds get slow, or a debugger is needed often. A Swift package with an executable target is the natural next step; it would keep the folders as they are.

## 3. Tests are small programs, not XCTest

*2026-12-08 · d0d10d4*

**Chosen:** Each `Tests/**/…Tests.swift` is a `@main` program that checks with `precondition` and prints `PASS: …`. Its `scripts/test_*.sh` compiles it with only the source folders it needs.

**Why:** Without Xcode or a package there is no XCTest runner. Compiling only the needed folders also **enforces the layers**: if Core code starts using SwiftUI or another Core area, its test stops compiling.

**Cost:** A failing test stops at the first failure. No test report. Adding a test means adding a script.

## 4. Swift 5 language mode under the Swift 6 compiler

*2026-12-08*

**Chosen:** `-swift-version 5` everywhere.

**Why (inferred):** Almost everything runs on the main actor, and AppKit callbacks are bridged with `MainActor.assumeIsolated`. Swift 6 mode turns concurrency warnings into errors, which would need many changes for little gain in an app this size.

**Reconsider when:** a macOS or Swift release makes Swift 6 mode the practical default, or background work grows.

## 5. Watching the clipboard by polling every 0.35 seconds

*2026-12-08*

**Chosen:** A timer compares `NSPasteboard.changeCount` (`PasteboardWatcher`).

**Why:** macOS offers no notification when the clipboard changes. Reading one integer is cheap, and 0.35 s feels instant while keeping the app idle. The timer has a 0.1 s tolerance so macOS can group wake-ups.

**Cost:** A copy replaced within 0.35 s by another copy is missed.

## 6. A non-activating panel, so the destination app stays in front

*2026-12-08*

**Chosen:** The shelf is an `NSPanel` with `.nonactivatingPanel` that can still become key.

**Why:** Pasting back needs to know which app you were in, and that app must stay "in front" from macOS's point of view. A normal window would activate Pasteds and lose the destination.

**Cost:** Keyboard handling is done with an `NSEvent` monitor instead of the usual SwiftUI focus system (`PanelController+Input`), and the Edit menu must exist for ⌘A/⌘C/⌘V to work in text fields.

## 7. A Carbon hotkey for the shortcut

*2026-12-08*

**Chosen:** `RegisterEventHotKey` (`Platform/HotKey.swift`).

**Why:** It's the only public API for a system-wide shortcut that needs **no** permission. ⇧⌘V falls back to ⌥⌘V when another app owns it, so the app is never unreachable.

**Cost:** Carbon is old. If Apple removes it, only `HotKey.swift` changes.

## 8. Pasting by sending ⌘V, which needs Accessibility

*2026-12-08*

**Chosen:** Put the clip on the clipboard, re-activate the destination, wait 0.1 s, check it's still in front, then post ⌘V (`Paster.sendPasteKeystroke`).

**Why:** There's no API to insert content into another app. A synthetic ⌘V works everywhere the user could paste.

**Cost:** It needs Accessibility permission, and ad-hoc-signed local builds may need that permission toggled again after rebuilding. Without it the app still works as "copy back to clipboard".

**Never:** skip the "is it still in front?" check. It's what stops a paste landing in the wrong app.

## 9. History is one JSON file plus side files, not a database

*2026-12-08*

**Chosen:** `history.json` holds clips and groups; images and formatted text are separate files in `Images/` and `RichText/`.

**Why:** History is small (500 ordinary clips by default) and simple. A JSON file is easy to read, back up and debug, and needs no schema migrations. Big data (images, RTF) stays out of the JSON so it remains small.

**Cost:** Every change rewrites the whole file. That's done on a background queue with an atomic write, which is plenty at this size.

**Reconsider if:** history limits grow into the tens of thousands, or sync is added.

## 10. `history.json` is a compatibility contract

*Since the first release*

**Rule:** People's history must survive every update.

- New fields on `Clip` or `ClipGroup` must be **optional** (or have a default), so files written by older versions still load.
- Never rename or remove a stored field without a migration.
- The file has a `version` (now 2). Version 1 (a bare array of clips) is still read.
- Loading repairs groups that point to missing clips rather than failing.

Breaking this silently empties someone's history.

## 11. Formatted text is kept as the original RTF or HTML, next to plain text

*2026-12-14 · 3265910*

**Chosen:** When a text copy also offers RTF (preferred) or HTML, the original bytes are saved to `RichText/`. The plain text is always kept in the clip too.

**Why:** Pasting the exact original bytes back gives the best fidelity; converting would lose details. Plain text stays for search, ⌥Return (paste as plain text) and apps that don't accept formatting.

**Cost:** One more file per formatted clip, which must be deleted with the clip (`ClipStore.deleteFiles`) and dropped when the text is edited (it would no longer match).

## 12. Groups hold clip IDs, and grouped clips are never trimmed

*2026-12-08*

**Chosen:** A group is a list of clip IDs, so one clip can be in several groups without copies. Any clip in at least one group is exempt from the history limit, the lifetime and Clear History.

**Why:** Groups are what people deliberately keep. Deleting a group keeps its clips in history, because deleting a folder shouldn't silently delete content.

## 13. Renamed from Pastel to Pasteds, but the bundle ID stays `app.pastel.Pastel`

*2026-12-08 · c095d83, finished 2026-12-10 · 53a2923*

**Chosen:** Every name a person sees says Pasteds. The bundle identifier, and the migrations from the old name, stay.

**Why:** macOS ties preferences, the Accessibility grant and the login item to the bundle ID. Changing it would make every updating user grant Accessibility again and lose their settings.

**Kept on purpose:** the bundle ID; moving the `Pastel` history folder (`ClipStore.historyDirectory`); moving `pastel.*` preference keys (`PreferenceKeys.migrate`); quitting and removing `Pastel.app` in `build.sh`; the `PASTEL_SIGN_IDENTITY` and `PASTEL_NOTARY_PROFILE` variables in `scripts/release.sh`.

**Never:** change the bundle ID.

## 14. Updates are checked, never installed

*2026-12-08 · c095d83*

**Chosen:** Once a day, read `Resources/Info.plist` from the `main` branch on GitHub and compare versions. If newer, offer a Download button that opens the DMG link. The user drags the new app in, like the first install.

**Why:** No update server, no framework (such as Sparkle), no signing keys to manage, and nothing runs code from the internet. One public file is read; nothing about the user is sent.

**Consequences:**
- `Resources/Info.plist` must stay at that path on `main`, or installed copies stop seeing updates.
- **Pushing a higher version number to `main` is what announces an update.** Bump the version only together with publishing the release.
- The DMG is published under the stable name `releases/latest/download/Pasteds.dmg`.

**Reconsider when:** the app is notarized and automatic installs are wanted.

## 15. Not notarized yet; ad-hoc signing by default

*2026-12-08*

**Chosen:** `build.sh` signs ad hoc. `release.sh` signs and notarizes only when a Developer ID identity and notary profile are set in the environment.

**Why:** Notarization needs a paid Apple Developer account. The README explains the one-time "Open Anyway" step.

## 16. Code organized by feature, with Core and Platform layers

*2026-12-10 · 9832b59*

**Chosen:** Feature folders (`Shelf/`, `Settings/`, `PasteStack/`, `ImageText/`), shared `Core/` (no SwiftUI), `Platform/` (macOS wrappers) and `Brand/`. One main type per file, about 300 lines at most; big types split into `Type+Concern.swift` extensions.

**Why:** The code had grown into one flat folder with very large files and was hard to find your way in. Splitting by feature means one folder holds everything about one thing the user sees.

**Rules:** see AGENTS.md, "Where new code goes" and "File rules".

## 17. The website lives in its own repository

*2026-12-08 · 7ffea29*

**Chosen:** The marketing site moved out to a separate repository (`pasteds-web`).

**Why:** It has its own stack (Next.js) and deploys separately. This repository is only the app.

## 18. Text in images is read on the Mac, in the background, one at a time

*2026-12-14 · d4fc28e*

**Chosen:** Apple's Vision framework, run by `ImageTextIndexer` one image at a time after each change to history. "Nothing found" is stored as an empty string.

**Why:** Search can find screenshots by their words without sending anything anywhere. One at a time keeps the app light. Storing empty results stops the same image being read again forever.

## 19. Paste One by One listens for ⌘V only while it's running

*2026-12-14 · cde1a16*

**Chosen:** `PasteKeyMonitor` is a global key monitor started only for an active paste stack and stopped as soon as it ends. Copying anything else ends the stack.

**Why:** A clipboard app watching keys all the time would be a privacy problem. Letting a new copy win means the user's own clipboard is never overwritten by surprise.

## 20. The source folder stays `Sources/`, not `src/`

*2026-12-19*

**Chosen:** The project follows the shared layout (README, AGENTS.md, `docs/` with four files, a source folder), but the source folder keeps the Swift name `Sources/`.

**Why:** `Sources/` is what Swift tooling expects (a Swift package would find it with no settings). Renaming it would touch every script and the whole git history for no gain in readability.

## 21. AGENTS.md holds the rules; CLAUDE.md imports it

*2026-12-19*

**Chosen:** The working rules (commands, layout, where code goes, file rules) live in `AGENTS.md`. `CLAUDE.md` contains just `@AGENTS.md`, which Claude Code reads as "include that file". Explanations for people live in `docs/`.

**Why:** Claude Code reads `CLAUDE.md`; Codex and other tools read `AGENTS.md`. One file means the rules can't drift apart. Splitting rules (short, for every session) from explanations (long, read when needed) keeps agent context small and gives people a real manual.

## 22. Several images paste as separate image items, not one RTFD document

*2026-12-20*

**Chosen:** When every selected clip is an image, `Paster.write` puts one pasteboard item per image on the clipboard, each with PNG and TIFF data and no text. Mixed selections still become one RTFD document (unchanged).

**Why:** Before, several images became one RTFD document plus the plain text `[Image]` for each. Only rich-text editors such as TextEdit read RTFD. Browsers, chat apps and plain fields fell back to the text, so people pasted `[Image]\n[Image]` instead of their pictures. Tested in WebKit: with RTFD a page's paste event received no files; with one PNG/TIFF item per image it received every image. TextEdit's text view still inserts all of them. This is also how Photos copies several pictures, so apps already expect it.

**Cost:** Apps that read only the first pasteboard item paste only the first image. WebKit's built-in handling of a plain editable area does this; pages that handle paste themselves (most chat and upload pages) get all of them. A clipboard of only images has no text version, so a plain-text field pastes nothing rather than `[Image]`.

**Rejected:** File URLs to the stored PNGs (WebKit exposed only the first file, and Finder would paste files named by UUID). Adding the RTFD document to the first item as well (pages then also received an HTML version next to the files, and could insert that instead of uploading the images).

**Reconsider if:** an important app turns out to read only RTFD for images, or to take only the first item where it used to take all images from the RTFD document.

## 23. The shelf floats, is solid, and has no glow or gradient

*2026-12-23*

**Chosen:** The shelf sits 12 pt inside the screen's edges with 22 pt corners and a solid background, instead of a square, full-width glass strip. The selected clip has only an orange outline, and orange fills are one flat color (`Accent.flat`). Settings keeps the gradient `Accent.fill`.

**Why:** The full-width strip felt heavy and square, and took 424 pt of the screen; the floating one takes 314. The clips sit 20 pt from the shelf's sides and bottom alike. Glows and gradients were tried and turned down as decoration. A solid background keeps text readable over any wallpaper.

**Cost:** The Dock and wallpaper show in the gap around the shelf.

## 24. One header row of icons; the footer only when it has something to say

*2026-12-23*

**Chosen:** Name, groups and four icons (search, content types, Select, close) share one row. Search opens from its icon, ⌘F or typing. Content types are a small popover where several can be ticked. The footer appears only while several clips are picked or after a failed paste, and the window grows for it.

**Why:** Two rows of labelled buttons plus a permanent row of key hints took more space than the clips needed. Names and shortcuts moved to tooltips.

**Cost:** The clip count and the always-visible key hints are gone, so shortcuts are learned from tooltips and the README.

## 25. Groups stay in the user's own order, with the overflow in a list

*2026-12-23*

**Chosen:** Groups keep the order the user drags them into. The first ones that fit are on the header, the rest are behind **N more**.

**Why:** Sorting by most used or most recent makes tabs move by themselves, so nobody can learn where a group is. A fixed order stays predictable however many groups there are.

**Consequence:** The order is simply the order of `groups` in `history.json`, so the file format didn't change (see #10).

## 26. Anonymous usage and crash reports, only for people who agree

*2026-12-29*

**Chosen:** Pasteds asks once whether it may send anonymous reports to PostHog. Changes the "no analytics" promise in the README; #1 (no dependencies) stays.

**Why:** The owner had no way of knowing which features are used, or that Pasteds had crashed on someone's Mac. The code and the README promised no analytics, so it had to be the person's choice.

**What it means:** The question comes on the second launch, when someone has decided to keep the app. Each feature counts once a day, which answers "how many use it" with as little data as possible. The error message of a crash is left out, because it can quote someone's data.

**When it counts:** The answer counts from the moment it's given. `UsageReporter` checks it again right before sending, and a crash is dated by when it happened, so nothing from before a yes or after a no is sent. Library names from other makers are left out, because they can say something about the person.

**No PostHog SDK:** It would be a dependency that also records screens and collects more than this. Sending one event is a small web request.

**The key in the code is public.** It can send events, not read them.

**Cost:** Only people who agree are counted, so the numbers are too low and not a fair sample. Crashes arrive one launch late, and names of functions are missing where the build strips them.

**Reconsider if:** almost nobody agrees, or PostHog stops being free at this size.
