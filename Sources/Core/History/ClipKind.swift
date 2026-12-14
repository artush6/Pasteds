import Foundation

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

    /// A single http(s) URL is a link; anything else is text.
    static func detect(_ text: String) -> ClipKind {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isLink = !trimmed.contains(where: \.isWhitespace)
            && (URL(string: trimmed)?.scheme.map { ["http", "https"].contains($0.lowercased()) } ?? false)
        return isLink ? .link : .text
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
