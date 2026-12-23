import AppKit

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

@main
struct ClipStoreTests {
    @MainActor
    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PastedsStoreTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try migrationAndGroups(at: root.appendingPathComponent("migration"))
        try groupOrder(at: root.appendingPathComponent("group-order"))
        try retention(at: root.appendingPathComponent("retention"))
        try retentionSettings(at: root.appendingPathComponent("retention-settings"))
        try renamedFolder(at: root.appendingPathComponent("rename"))
        print("PASS: Pastel→Pasteds folder move, migration, group CRUD and order, membership persistence, pin retention, clear history, image and formatted-text cleanup, history limit and lifetime, editing")
    }

    /// History kept under the old name moves to "Pasteds" once, and an existing "Pasteds" folder wins.
    static func renamedFolder(at support: URL) throws {
        let files = FileManager.default
        let old = support.appendingPathComponent("Pastel/history.json")
        try files.createDirectory(at: old.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("old".utf8).write(to: old)
        let moved = ClipStore.historyDirectory(in: support)
        try check(moved.lastPathComponent == "Pasteds", "history directory is named Pasteds")
        try check(files.fileExists(atPath: moved.appendingPathComponent("history.json").path), "old history moved")
        try check(!files.fileExists(atPath: old.path), "old folder no longer holds history")
        try files.createDirectory(at: old.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("stale".utf8).write(to: old)
        _ = ClipStore.historyDirectory(in: support)
        let kept = try Data(contentsOf: moved.appendingPathComponent("history.json"))
        try check(String(decoding: kept, as: UTF8.self) == "old", "an existing Pasteds folder is never replaced")
    }

    static func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        if !condition() { throw CheckFailure(description: message) }
    }

    static func textClip(_ text: String) -> Clip {
        Clip(kind: .text, text: text, hash: "t:\(text)", date: Date(), appName: "Test")
    }

    @MainActor
    static func migrationAndGroups(at root: URL) throws {
        let imageDirectory = root.appendingPathComponent("Images")
        try FileManager.default.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
        let first = textClip("keep my legacy history")
        let ordinary = textClip("ordinary history")
        let image = Clip(kind: .image, imageName: "saved.png", hash: "image", date: Date())
        let imageURL = imageDirectory.appendingPathComponent("saved.png")
        try Data([1, 2, 3]).write(to: imageURL)
        try JSONEncoder().encode([first, ordinary, image]).write(to: root.appendingPathComponent("history.json"))

        let store = ClipStore(baseURL: root)
        try check(store.clips.map(\.id) == [first.id, ordinary.id, image.id], "Legacy IDs or ordering changed")
        try check(store.groups.isEmpty, "Legacy history should start without groups")
        guard let work = store.createGroup(name: "  Work \n", color: .violet),
              let design = store.createGroup(name: "Design", color: .mint) else {
            throw CheckFailure(description: "Valid groups could not be created")
        }
        try check(work.name == "Work", "Group names must be trimmed")
        try check(store.createGroup(name: "work", color: .blue) == nil, "Case-insensitive duplicates were accepted")
        try check(store.createGroup(name: " \n", color: .blue) == nil, "Blank group was accepted")
        store.add(first, to: work)
        store.add(first, to: work)
        store.add(image, to: work)
        store.add(first, to: design)
        store.updateGroup(design, name: "Research", color: .blue)
        store.updateGroup(design, name: "WORK", color: .rose)
        try check(store.groups.last?.name == "Research", "Duplicate rename should leave the group unchanged")
        try check(store.groupCount(work) == 2, "Duplicate membership created duplicate clips")
        try check(store.groups(for: first).count == 2, "A clip should be reusable in multiple groups")
        store.flushPendingWrites()

        let restored = ClipStore(baseURL: root)
        try check(restored.clips.map(\.id) == store.clips.map(\.id), "History did not round-trip")
        try check(restored.groups == store.groups, "Group metadata or memberships did not round-trip")
        restored.add(textClip("keep my legacy history"))
        try check(restored.clips.count == 3, "Recopy duplicated a saved clip")
        try check(restored.groups(for: first).count == 2, "Recopy lost group membership")
        try check(restored.clips(in: work.id).map(\.id) == [first.id, image.id], "Group item order changed on recopy")
        restored.clear()
        try check(Set(restored.clips.map(\.id)) == Set([first.id, image.id]), "Clear history removed saved clips")
        try check(FileManager.default.fileExists(atPath: imageURL.path), "Clear history deleted a saved image")
        restored.remove(first, from: work)
        try check(restored.groups(for: first).count == 1, "Removing membership affected other groups")
        restored.deleteGroup(design)
        try check(restored.clips.contains(where: { $0.id == first.id }), "Deleting a group deleted its contents")
        restored.remove(image)
        try check(restored.groupCount(work) == 0, "Deleting a clip left a dangling group membership")
        try check(!FileManager.default.fileExists(atPath: imageURL.path), "Deleting an image did not remove its file")
        restored.flushPendingWrites()
        let final = ClipStore(baseURL: root)
        try check(final.groups == restored.groups && final.clips == restored.clips, "Removal changes were not persisted")
    }

    /// The user's own group order survives a relaunch, and out-of-range moves stop at the ends.
    @MainActor
    static func groupOrder(at root: URL) throws {
        let store = ClipStore(baseURL: root)
        for name in ["A", "B", "C", "D"] { store.createGroup(name: name, color: .blue) }
        store.moveGroup(store.groups[3], to: 0)
        try check(store.groups.map(\.name) == ["D", "A", "B", "C"], "A group could not be moved to the front")
        store.moveGroup(store.groups[0], to: 2)
        try check(store.groups.map(\.name) == ["A", "B", "D", "C"], "A group could not be moved later")
        store.moveGroup(store.groups[0], to: 99)
        store.moveGroup(store.groups[0], to: -5)
        try check(store.groups.map(\.name) == ["B", "D", "C", "A"], "Moves must stop at the ends")
        store.flushPendingWrites()
        try check(ClipStore(baseURL: root).groups.map(\.name) == ["B", "D", "C", "A"], "Group order was not saved")
    }

    @MainActor
    static func retention(at root: URL) throws {
        let store = ClipStore(baseURL: root)
        let pinned = textClip("old but saved")
        store.add(pinned)
        guard let group = store.createGroup(name: "Keep", color: .amber) else {
            throw CheckFailure(description: "Retention group could not be created")
        }
        store.add(pinned, to: group)
        for number in 0..<505 { store.add(textClip("history \(number)")) }
        try check(store.clips.count == store.maxItems + 1, "Rolling history limit counted saved clips")
        try check(store.ungroupedCount == store.maxItems, "Ungrouped history exceeded its limit")
        try check(store.clips(in: group.id).first?.id == pinned.id, "An old saved clip was evicted")
        try check(!store.clips.contains(where: { $0.text == "history 0" }), "The oldest ordinary item was not evicted")
        store.clear()
        try check(store.clips.map(\.id) == [pinned.id], "History cleanup did not retain only the saved clip")
        store.flushPendingWrites()
        let restored = ClipStore(baseURL: root)
        try check(restored.clips(in: group.id).map(\.id) == [pinned.id], "Retained clip did not survive relaunch")
    }

    /// The limit and lifetime chosen in Settings remove ordinary clips, never saved ones,
    /// and delete their files.
    @MainActor
    static func retentionSettings(at root: URL) throws {
        let store = ClipStore(baseURL: root)
        let now = Date()
        func clip(_ text: String, daysAgo: Double) -> Clip {
            Clip(kind: .text, text: text, hash: "t:\(text)", date: now.addingTimeInterval(-daysAgo * 86_400))
        }
        var formatted = clip("old formatted", daysAgo: 3)
        formatted.richName = "old.rtf"
        let richFile = store.richTextURL.appendingPathComponent("old.rtf")
        try Data("{\\rtf1 old}".utf8).write(to: richFile)
        let savedOld = clip("old but saved", daysAgo: 10)
        store.add(savedOld)
        store.add(formatted)
        store.add(clip("yesterday-ish", daysAgo: 0.5))
        store.add(clip("fresh", daysAgo: 0))
        guard let group = store.createGroup(name: "Saved", color: .blue) else {
            throw CheckFailure(description: "Group could not be created")
        }
        store.add(savedOld, to: group)

        store.applyRetention(maxItems: 500, maxAge: 86_400, now: now)
        try check(store.clips.map(\.text) == ["fresh", "yesterday-ish", "old but saved"],
                  "A one-day lifetime must remove older ordinary clips and keep saved ones")
        try check(!FileManager.default.fileExists(atPath: richFile.path), "Expired clips must delete their formatted copy")

        store.applyRetention(maxItems: 1, maxAge: nil, now: now)
        try check(store.clips.map(\.text) == ["fresh", "old but saved"], "Lowering the limit trims history at once")
        store.add(clip("newest", daysAgo: 0))
        try check(store.clips.map(\.text) == ["newest", "old but saved"], "New copies follow the chosen limit")
        store.flushPendingWrites()
        try check(ClipStore(baseURL: root).clips.count == 2, "Trimmed history was not saved")

        // Editing replaces the text, re-detects links, and drops formatting that no longer matches.
        var rich = clip("Formatted note", daysAgo: 0)
        rich.richName = "note.rtf"
        let noteFile = store.richTextURL.appendingPathComponent("note.rtf")
        try Data("{\\rtf1 note}".utf8).write(to: noteFile)
        store.add(rich)
        store.updateText(of: rich, to: "https://example.com/page")
        let edited = store.clips.first { $0.id == rich.id }
        try check(edited?.text == "https://example.com/page" && edited?.kind == .link, "Edited text becomes a link when it is one")
        try check(edited?.richName == nil && !FileManager.default.fileExists(atPath: noteFile.path), "Editing drops formatting")
        store.updateText(of: rich, to: "   ")
        try check(store.clips.first { $0.id == rich.id }?.text == "https://example.com/page", "Blank edits are ignored")
    }
}
