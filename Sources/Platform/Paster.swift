import AppKit
import Carbon.HIToolbox

// MARK: - Writing clips back and pasting into the frontmost app

@MainActor
enum Paster {
    @discardableResult
    static func write(_ clip: Clip, store: ClipStore) -> Bool {
        write([clip], store: store)
    }

    /// Prepare all representations before touching the destination pasteboard.
    /// A named pasteboard can be supplied for tests without changing the real clipboard.
    /// `plainText` drops the formatting a text clip was copied with.
    @discardableResult
    static func write(_ clips: [Clip], store: ClipStore, pasteboard: NSPasteboard = .general,
                      separator: String = "\n", plainText: Bool = false) -> Bool {
        guard !clips.isEmpty else { return false }
        var contents: [PasteContent] = []
        for clip in clips {
            switch clip.kind {
            case .text, .link:
                guard let text = clip.text else { return false }
                let rich = plainText ? nil : store.richTextURL(for: clip).flatMap(RichText.init(url:))
                contents.append(.text(text, rich))
            case .file:
                guard let paths = clip.paths, !paths.isEmpty,
                      paths.allSatisfy({ FileManager.default.fileExists(atPath: $0) }) else { return false }
                contents.append(.files(paths.map { URL(fileURLWithPath: $0) }))
            case .image:
                guard let url = store.imageURL(for: clip),
                      let data = try? Data(contentsOf: url),
                      let image = NSImage(data: data), image.isValid else { return false }
                contents.append(.image(data, image))
            }
        }

        let plain = contents.map(\.plainText).joined(separator: separator)
        let objects: [NSPasteboardWriting]
        if contents.allSatisfy(\.isText) {
            let item = NSPasteboardItem()
            guard item.setString(plain, forType: .string) else { return false }
            let riches = contents.map(\.richText)
            if contents.count == 1, let rich = riches[0] {
                // One clip goes back exactly as the source app wrote it.
                item.setData(rich.data, forType: rich.type)
            } else if riches.contains(where: { $0 != nil }) {
                let joined = NSMutableAttributedString()
                for (index, content) in contents.enumerated() {
                    if index > 0 { joined.append(NSAttributedString(string: separator)) }
                    joined.append(content.attributed)
                }
                if let rtf = joined.rtf(from: NSRange(location: 0, length: joined.length)) {
                    item.setData(rtf, forType: .rtf)
                }
            }
            objects = [item]
        } else if contents.allSatisfy(\.isFiles) {
            // File URLs remain separate native pasteboard items so Finder can paste all of them.
            var seen = Set<URL>()
            objects = contents.flatMap(\.fileURLs).filter { seen.insert($0).inserted }.map { $0 as NSURL }
        } else if contents.allSatisfy(\.isImage) {
            // One item per image, each with PNG and TIFF, the way Photos copies several pictures.
            // Browsers, chat apps and Finder only take images from items like these (see DECISIONS.md).
            var items: [NSPasteboardItem] = []
            for case let .image(data, image) in contents {
                let item = NSPasteboardItem()
                guard item.setData(data, forType: .png), let tiff = image.tiffRepresentation,
                      item.setData(tiff, forType: .tiff) else { return false }
                items.append(item)
            }
            objects = items
        } else {
            // A single rich document keeps images interleaved with text in the selected order.
            // Plain text destinations receive text, file paths, and explicit image placeholders.
            let rich = NSMutableAttributedString(string: "")
            for (index, content) in contents.enumerated() {
                if index > 0 { rich.append(NSAttributedString(string: separator)) }
                switch content {
                case .text:
                    rich.append(content.attributed)
                case let .files(urls):
                    for (fileIndex, url) in urls.enumerated() {
                        if fileIndex > 0 { rich.append(NSAttributedString(string: "\n")) }
                        rich.append(NSAttributedString(string: url.path, attributes: [.link: url]))
                    }
                case let .image(data, _):
                    let attachment = NSTextAttachment(data: data, ofType: "public.png")
                    attachment.fileWrapper?.preferredFilename = "Image-\(index + 1).png"
                    rich.append(NSAttributedString(attachment: attachment))
                }
            }
            guard let rtfd = try? rich.data(from: NSRange(location: 0, length: rich.length),
                                            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd]) else { return false }
            let item = NSPasteboardItem()
            guard item.setData(rtfd, forType: .rtfd),
                  item.setString(plain, forType: .string) else { return false }
            objects = [item]
        }
        guard !objects.isEmpty else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects(objects)
    }

    /// The formatted copy of a text clip, as it was read from the source app.
    private struct RichText {
        let data: Data
        let type: NSPasteboard.PasteboardType

        init?(url: URL) {
            guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
            self.data = data
            type = url.pathExtension == "html" ? .html : .rtf
        }

        var attributed: NSAttributedString? {
            type == .html
                ? NSAttributedString(html: data, documentAttributes: nil)
                : NSAttributedString(rtf: data, documentAttributes: nil)
        }
    }

    private enum PasteContent {
        case text(String, RichText?)
        case files([URL])
        case image(Data, NSImage)

        var isText: Bool { if case .text = self { return true }; return false }
        var isFiles: Bool { if case .files = self { return true }; return false }
        var isImage: Bool { if case .image = self { return true }; return false }
        var fileURLs: [URL] { if case let .files(urls) = self { return urls }; return [] }
        var richText: RichText? { if case let .text(_, rich) = self { return rich }; return nil }
        /// Formatted when a formatted copy exists, plain otherwise.
        var attributed: NSAttributedString {
            richText?.attributed ?? NSAttributedString(string: plainText)
        }
        var plainText: String {
            switch self {
            case let .text(text, _): text
            case let .files(urls): urls.map(\.path).joined(separator: "\n")
            case .image: "[Image]"
            }
        }
    }

    /// Simulates ⌘V. Needs Accessibility permission.
    static func sendPasteKeystroke() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let key = CGKeyCode(kVK_ANSI_V)
        let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    static var hasAccessibility: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}
