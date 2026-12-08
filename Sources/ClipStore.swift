import AppKit
import CryptoKit
import ImageIO

enum ClipKind: String, Codable, CaseIterable {
    case text, link, image, file

    var title: String {
        switch self {
        case .text: "Text"
        case .link: "Link"
        case .image: "Image"
        case .file: "File"
        }
    }

    var pluralTitle: String {
        switch self {
        case .text: "Text"
        case .link: "Links"
        case .image: "Images"
        case .file: "Files"
        }
    }

    var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .link: "link"
        case .image: "photo"
        case .file: "doc"
        }
    }
}

struct Clip: Codable, Identifiable, Hashable {
    var id = UUID()
    var kind: ClipKind
    var text: String?
    var paths: [String]?
    var imageName: String?
    var imageWidth: Int?
    var imageHeight: Int?
    var hash: String
    var date: Date
    var appName: String?
    var bundleID: String?

    func matches(_ query: String) -> Bool {
        if query.isEmpty { return true }
        let q = query.lowercased()
        if let text, text.lowercased().contains(q) { return true }
        if let paths, paths.contains(where: { $0.lowercased().contains(q) }) { return true }
        if let appName, appName.lowercased().contains(q) { return true }
        return false
    }
}

enum GroupColor: String, Codable, CaseIterable {
    case violet, blue, mint, amber, rose
}

struct ClipGroup: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var color: GroupColor
    var clipIDs: [UUID] = []
}

@MainActor
final class ClipStore: ObservableObject {
    static let shared = ClipStore()

    @Published private(set) var clips: [Clip] = []
    @Published private(set) var groups: [ClipGroup] = []

    /// Saved group items do not count toward the rolling history limit.
    let maxItems = 500
    let baseURL: URL
    let imagesURL: URL
    private let dbURL: URL
    private let ioQueue = DispatchQueue(label: "pastel.io", qos: .utility)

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
        dbURL = self.baseURL.appendingPathComponent("history.json")
        do {
            try FileManager.default.createDirectory(at: imagesURL, withIntermediateDirectories: true)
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

    /// Clear rolling history while keeping anything explicitly saved to a group.
    func clear() {
        let savedIDs = savedClipIDs
        let removed = clips.filter { !savedIDs.contains($0.id) }
        clips.removeAll { !savedIDs.contains($0.id) }
        removed.forEach(deleteFiles)
        save()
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

    private func trimHistory() {
        let savedIDs = savedClipIDs
        var ordinaryCount = 0
        clips = clips.filter { clip in
            if savedIDs.contains(clip.id) { return true }
            ordinaryCount += 1
            guard ordinaryCount > maxItems else { return true }
            deleteFiles(of: clip)
            return false
        }
    }

    private func deleteFiles(of clip: Clip) {
        if let url = imageURL(for: clip) {
            ThumbnailCache.shared.forget(url)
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

/// Retina-sized previews keep scrolling lightweight without decoding full-size originals.
/// Pasting still reads the untouched image file through Paster.
final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSURL, NSImage>()

    private init() {
        cache.countLimit = 80
        cache.totalCostLimit = 32 * 1024 * 1024
    }

    func image(at url: URL) -> NSImage? {
        if let hit = cache.object(forKey: url as NSURL) { return hit }
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 512,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = NSImage(cgImage: thumbnail,
                            size: NSSize(width: thumbnail.width, height: thumbnail.height))
        cache.setObject(image, forKey: url as NSURL, cost: thumbnail.bytesPerRow * thumbnail.height)
        return image
    }

    func forget(_ url: URL) { cache.removeObject(forKey: url as NSURL) }
}
