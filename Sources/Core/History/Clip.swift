import Foundation

struct Clip: Codable, Identifiable, Hashable {
    var id = UUID()
    var kind: ClipKind
    var text: String?
    var paths: [String]?
    var imageName: String?
    var imageWidth: Int?
    var imageHeight: Int?
    /// File name of the formatted copy (RTF or HTML) in the store's RichText folder.
    /// The plain `text` is always kept too, for searching and plain-text pasting.
    var richName: String?
    /// Text read from an image clip. Empty once read with nothing found; nil until then.
    var recognizedText: String?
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
        if let recognizedText, recognizedText.lowercased().contains(q) { return true }
        return false
    }
}
