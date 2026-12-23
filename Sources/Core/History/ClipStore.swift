import Combine
import CryptoKit
import Foundation

@MainActor
final class ClipStore: ObservableObject {
    static let shared = ClipStore()

    @Published private(set) var clips: [Clip] = []
    @Published private(set) var groups: [ClipGroup] = []

    /// Saved group items do not count toward the rolling history limit.
    private(set) var maxItems = 500
    /// Ungrouped clips older than this many seconds are removed. Nil keeps them.
    private(set) var maxAge: TimeInterval?
    let baseURL: URL
    let imagesURL: URL
    let richTextURL: URL
    private let dbURL: URL
    private let ioQueue = DispatchQueue(label: "pasteds.io", qos: .utility)

    private struct Snapshot: Codable {
        var version = 2
        var clips: [Clip]
        var groups: [ClipGroup]
    }

    /// History lives in "Pasteds". Copies from before the rename kept it in "Pastel": move it over once.
    nonisolated static func historyDirectory(in support: URL) -> URL {
        let current = support.appendingPathComponent("Pasteds", isDirectory: true)
        let previous = support.appendingPathComponent("Pastel", isDirectory: true)
        let files = FileManager.default
        if !files.fileExists(atPath: current.path), files.fileExists(atPath: previous.path) {
            do { try files.moveItem(at: previous, to: current) }
            catch { NSLog("Pasteds: could not move history from the Pastel folder: \(error)"); return previous }
        }
        return current
    }

    init(baseURL: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.baseURL = baseURL ?? Self.historyDirectory(in: support)
        imagesURL = self.baseURL.appendingPathComponent("Images", isDirectory: true)
        richTextURL = self.baseURL.appendingPathComponent("RichText", isDirectory: true)
        dbURL = self.baseURL.appendingPathComponent("history.json")
        do {
            try FileManager.default.createDirectory(at: imagesURL, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: richTextURL, withIntermediateDirectories: true)
        } catch {
            NSLog("Pasteds: could not create history directory: \(error)")
        }

        guard let data = try? Data(contentsOf: dbURL) else { return }
        let decoder = JSONDecoder()
        if let snapshot = try? decoder.decode(Snapshot.self, from: data) {
            clips = snapshot.clips
            let validIDs = Set(clips.map(\.id))
            groups = snapshot.groups.map { group in
                var repaired = group
                var seen = Set<UUID>()
                repaired.clipIDs = group.clipIDs.filter { validIDs.contains($0) && seen.insert($0).inserted }
                return repaired
            }
        } else if let legacy = try? decoder.decode([Clip].self, from: data) {
            // Version 1 stored only the array. Existing history and image filenames survive.
            clips = legacy
        } else {
            NSLog("Pasteds: could not decode clipboard history at \(dbURL.path)")
        }
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    static func digest(_ string: String) -> String { digest(Data(string.utf8)) }

    /// Moves an existing clip with this hash to the top without changing group membership.
    @discardableResult
    func bump(hash: String, appName: String? = nil, bundleID: String? = nil) -> Bool {
        guard let idx = clips.firstIndex(where: { $0.hash == hash }) else { return false }
        var clip = clips.remove(at: idx)
        clip.date = Date()
        if let appName { clip.appName = appName }
        if let bundleID { clip.bundleID = bundleID }
        clips.insert(clip, at: 0)
        save()
        return true
    }

    func add(_ clip: Clip) {
        if bump(hash: clip.hash, appName: clip.appName, bundleID: clip.bundleID) { return }
        clips.insert(clip, at: 0)
        trimHistory()
        save()
    }

    func remove(_ clip: Clip) {
        guard let stored = clips.first(where: { $0.id == clip.id }) else { return }
        clips.removeAll { $0.id == clip.id }
        for index in groups.indices {
            groups[index].clipIDs.removeAll { $0 == clip.id }
        }
        deleteFiles(of: stored)
        save()
    }

    /// Replaces a text clip's content. Its formatting no longer matches, so the formatted copy is dropped.
    func updateText(of clip: Clip, to text: String) {
        guard let index = clips.firstIndex(where: { $0.id == clip.id }),
              clips[index].kind == .text || clips[index].kind == .link,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var edited = clips[index]
        if let url = richTextURL(for: edited) { try? FileManager.default.removeItem(at: url) }
        edited.richName = nil
        edited.kind = ClipKind.detect(trimmed)
        edited.text = edited.kind == .link ? trimmed : text
        edited.hash = "t:" + Self.digest(text)
        clips[index] = edited
        save()
    }

    func setRecognizedText(_ text: String, for id: UUID) {
        guard let index = clips.firstIndex(where: { $0.id == id }) else { return }
        clips[index].recognizedText = text
        save()
    }

    /// Clear rolling history while keeping anything explicitly saved to a group.
    func clear() {
        let savedIDs = savedClipIDs
        let removed = clips.filter { !savedIDs.contains($0.id) }
        clips.removeAll { !savedIDs.contains($0.id) }
        removed.forEach(deleteFiles)
        save()
    }

    /// Applies the history limit and lifetime now, and to every later copy.
    func applyRetention(maxItems: Int, maxAge: TimeInterval?, now: Date = Date()) {
        self.maxItems = maxItems
        self.maxAge = maxAge
        let before = clips.count
        trimHistory(now: now)
        if clips.count != before { save() }
    }

    // MARK: Groups

    @discardableResult
    func createGroup(name: String, color: GroupColor) -> ClipGroup? {
        guard let name = validatedGroupName(name) else { return nil }
        let group = ClipGroup(name: name, color: color)
        groups.append(group)
        save()
        return group
    }

    func updateGroup(_ group: ClipGroup, name: String, color: GroupColor) {
        guard let index = groups.firstIndex(where: { $0.id == group.id }),
              let name = validatedGroupName(name, excluding: group.id) else { return }
        groups[index].name = name
        groups[index].color = color
        save()
    }

    /// Moves a group to `index` in the user's own order, which is the order of the saved list.
    func moveGroup(_ group: ClipGroup, to index: Int) {
        guard let from = groups.firstIndex(where: { $0.id == group.id }) else { return }
        let target = min(max(index, 0), groups.count - 1)
        guard from != target else { return }
        groups.insert(groups.remove(at: from), at: target)
        save()
    }

    /// Removing a group leaves its contents in clipboard history.
    func deleteGroup(_ group: ClipGroup) {
        groups.removeAll { $0.id == group.id }
        save()
    }

    func add(_ clip: Clip, to group: ClipGroup) {
        guard clips.contains(where: { $0.id == clip.id }),
              let index = groups.firstIndex(where: { $0.id == group.id }),
              !groups[index].clipIDs.contains(clip.id) else { return }
        groups[index].clipIDs.append(clip.id)
        save()
    }

    /// Adds clips by ID, skipping any that have since been deleted.
    func add(ids: [UUID], to group: ClipGroup) {
        for id in ids {
            if let clip = clips.first(where: { $0.id == id }) { add(clip, to: group) }
        }
    }

    func remove(_ clip: Clip, from group: ClipGroup) {
        guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[index].clipIDs.removeAll { $0 == clip.id }
        save()
    }

    func groups(for clip: Clip) -> [ClipGroup] {
        groups.filter { $0.clipIDs.contains(clip.id) }
    }

    /// Group order is stable even when an item is copied or pasted again.
    func clips(in groupID: UUID?) -> [Clip] {
        guard let groupID else { return clips }
        guard let group = groups.first(where: { $0.id == groupID }) else { return [] }
        let lookup = Dictionary(clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return group.clipIDs.compactMap { lookup[$0] }
    }

    func groupCount(_ group: ClipGroup) -> Int {
        clips(in: group.id).count
    }

    var ungroupedCount: Int {
        let savedIDs = savedClipIDs
        return clips.filter { !savedIDs.contains($0.id) }.count
    }

    func imageURL(for clip: Clip) -> URL? {
        clip.imageName.map { imagesURL.appendingPathComponent($0) }
    }

    func richTextURL(for clip: Clip) -> URL? {
        clip.richName.map { richTextURL.appendingPathComponent($0) }
    }

    /// Drain the serial writer before termination or when verifying a saved snapshot.
    func flushPendingWrites() {
        ioQueue.sync {}
    }

    private var savedClipIDs: Set<UUID> {
        Set(groups.flatMap(\.clipIDs))
    }

    private func validatedGroupName(_ proposed: String, excluding id: UUID? = nil) -> String? {
        let name = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty,
              !groups.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            return nil
        }
        return name
    }

    private func trimHistory(now: Date = Date()) {
        let savedIDs = savedClipIDs
        let cutoff = maxAge.map { now.addingTimeInterval(-$0) }
        var ordinaryCount = 0
        clips = clips.filter { clip in
            if savedIDs.contains(clip.id) { return true }
            ordinaryCount += 1
            let expired = cutoff.map { clip.date < $0 } ?? false
            guard ordinaryCount > maxItems || expired else { return true }
            deleteFiles(of: clip)
            return false
        }
    }

    private func deleteFiles(of clip: Clip) {
        if let url = imageURL(for: clip) {
            ThumbnailCache.shared.forget(url)
            try? FileManager.default.removeItem(at: url)
        }
        if let url = richTextURL(for: clip) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func save() {
        let snapshot = Snapshot(clips: clips, groups: groups)
        let url = dbURL
        ioQueue.async {
            do {
                let data = try JSONEncoder().encode(snapshot)
                try data.write(to: url, options: .atomic)
            } catch {
                NSLog("Pasteds: could not save clipboard history: \(error)")
            }
        }
    }
}
