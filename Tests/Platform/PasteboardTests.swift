import AppKit

/// Every write uses a unique named pasteboard; the user's clipboard is never touched.
@main
struct PasteboardTests {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PastedsPasteTests-" + UUID().uuidString)
        let store = ClipStore(baseURL: directory)
        let board = NSPasteboard.withUniqueName()
        defer {
            board.releaseGlobally()
            store.flushPendingWrites()
            try? FileManager.default.removeItem(at: directory)
        }
        func text(_ value: String, kind: ClipKind = .text) -> Clip {
            Clip(kind: kind, text: value, hash: value, date: Date())
        }
        func write(_ clips: [Clip], separator: String = "\n") -> Bool {
            Paster.write(clips, store: store, pasteboard: board, separator: separator)
        }
        guard write([text("Third"), text("https://example.com", kind: .link), text("First")], separator: "\n\n") else {
            fputs("Pasteboard tests require access to the logged-in macOS pasteboard service.\n", stderr)
            exit(78)
        }
        precondition(board.string(forType: .string) == "Third\n\nhttps://example.com\n\nFirst")
        precondition(board.pasteboardItems?.count == 1, "Text batches must be one paste operation, not separate items that many apps ignore")
        precondition(write([text("a"), text("b")], separator: " "))
        precondition(board.string(forType: .string) == "a b")

        let first = directory.appendingPathComponent("one.txt")
        let second = directory.appendingPathComponent("two.txt")
        try Data("one".utf8).write(to: first)
        try Data("two".utf8).write(to: second)
        let files = Clip(kind: .file, paths: [first.path, second.path], hash: "files", date: Date())
        let repeatedFile = Clip(kind: .file, paths: [first.path], hash: "file", date: Date())
        precondition(write([files, repeatedFile]))
        let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as! [URL]
        precondition(urls == [first, second], "Native file batches must retain every URL, in order, without duplicates")

        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 8, bitsPerPixel: 32)!
        for x in 0..<2 { for y in 0..<2 { bitmap.setColor(.red, atX: x, y: y) } }
        let png = bitmap.representation(using: .png, properties: [:])!
        try png.write(to: store.imagesURL.appendingPathComponent("sample.png"))
        let image = Clip(kind: .image, imageName: "sample.png", imageWidth: 2, imageHeight: 2, hash: "image", date: Date())
        precondition(write([image]))
        precondition(board.data(forType: .png) == png)
        precondition(board.data(forType: .tiff).flatMap { NSImage(data: $0) } != nil)

        precondition(write([text("before"), image, files, text("after")], separator: "\n"))
        precondition(board.string(forType: .string) == "before\n[Image]\n\(first.path)\n\(second.path)\nafter")
        let rich = try NSAttributedString(data: board.data(forType: .rtfd)!,
            options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil)
        var attachments = 0
        var linkedURLs: [URL] = []
        rich.enumerateAttributes(in: NSRange(location: 0, length: rich.length)) { attributes, _, _ in
            if attributes[.attachment] is NSTextAttachment { attachments += 1 }
            if let url = attributes[.link] as? URL { linkedURLs.append(url) }
        }
        precondition(attachments == 1, "A rich batch must preserve the image attachment")
        precondition(rich.string.hasPrefix("before\n") && rich.string.hasSuffix("\nafter"))
        precondition(linkedURLs == [first, second], "Files in mixed rich batches must remain actual file links")
        let destination = NSTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 300))
        destination.isRichText = true
        destination.importsGraphics = true
        precondition(destination.readSelection(from: board), "A native rich-text editor must accept the prepared batch")
        var insertedImages = 0
        destination.textStorage!.enumerateAttribute(.attachment,
            in: NSRange(location: 0, length: destination.textStorage!.length)) { value, _, _ in
            if value is NSTextAttachment { insertedImages += 1 }
        }
        precondition(insertedImages == 1 && destination.string.hasPrefix("before\n") && destination.string.hasSuffix("\nafter"),
                     "Native paste must insert all text and the actual image, not just decode our own archive")
        let plainDestination = NSTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 300))
        plainDestination.isRichText = false
        plainDestination.importsGraphics = false
        precondition(plainDestination.readSelection(from: board))
        precondition(plainDestination.string == board.string(forType: .string),
                     "Plain-text editors must receive the explicit fallback for every selected clip")
        // Several images go on the clipboard the way Photos copies them: one item per image, each with
        // PNG and TIFF. Browsers, chat apps and Finder read images only from items like these; an RTFD
        // document reached them as the text "[Image]" (or nothing) instead of pictures.
        for x in 0..<2 { for y in 0..<2 { bitmap.setColor(.blue, atX: x, y: y) } }
        let bluePNG = bitmap.representation(using: .png, properties: [:])!
        try bluePNG.write(to: store.imagesURL.appendingPathComponent("blue.png"))
        let blue = Clip(kind: .image, imageName: "blue.png", imageWidth: 2, imageHeight: 2, hash: "blue", date: Date())
        precondition(write([image, blue]))
        let imageItems = board.pasteboardItems ?? []
        precondition(imageItems.count == 2, "Every selected image must be its own pasteboard item")
        precondition(imageItems.map { $0.data(forType: .png) } == [png, bluePNG], "Images must keep their order and exact PNG data")
        precondition(imageItems.allSatisfy { $0.data(forType: .tiff).flatMap(NSImage.init(data:)) != nil },
                     "Every image item needs TIFF too, for apps that only read TIFF")
        precondition(board.data(forType: .rtfd) == nil && board.string(forType: .string) == nil,
                     "An image batch must not offer an \"[Image]\" text fallback that apps paste instead of the pictures")
        destination.string = ""
        precondition(destination.readSelection(from: board))
        insertedImages = 0
        destination.textStorage!.enumerateAttribute(.attachment,
            in: NSRange(location: 0, length: destination.textStorage!.length)) { value, _, _ in
            if value is NSTextAttachment { insertedImages += 1 }
        }
        precondition(insertedImages == 2, "A native rich-text editor must insert both images")

        precondition(write([text("Keep this clipboard")]))
        let count = board.changeCount
        let unavailable = Clip(kind: .image, imageName: "missing.png", hash: "missing", date: Date())
        precondition(!write([text("Do not partially paste"), unavailable]))
        precondition(board.changeCount == count && board.string(forType: .string) == "Keep this clipboard")
        let missingFile = Clip(kind: .file, paths: [directory.appendingPathComponent("missing.txt").path], hash: "missing-file", date: Date())
        precondition(!write([missingFile]))
        precondition(!write([]))
        precondition(board.changeCount == count, "Invalid or empty batches must leave the clipboard untouched")

        // Formatting: a clip copied with RTF pastes back with it, unless plain text is asked for.
        let bold = NSAttributedString(string: "Bold words", attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
        let rtf = bold.rtf(from: NSRange(location: 0, length: bold.length))!
        try rtf.write(to: store.richTextURL.appendingPathComponent("bold.rtf"))
        var formatted = text("Bold words")
        formatted.richName = "bold.rtf"
        precondition(write([formatted]))
        precondition(board.data(forType: .rtf) == rtf, "A single formatted clip must paste its original RTF")
        precondition(board.string(forType: .string) == "Bold words")
        precondition(Paster.write([formatted], store: store, pasteboard: board, plainText: true))
        precondition(board.data(forType: .rtf) == nil && board.string(forType: .string) == "Bold words",
                     "Plain-text paste must drop formatting")
        precondition(write([formatted, text("plain")], separator: " "))
        let joined = board.data(forType: .rtf).flatMap { NSAttributedString(rtf: $0, documentAttributes: nil) }
        precondition(joined?.string == "Bold words plain", "Mixed formatted and plain clips join into one RTF")
        precondition(board.string(forType: .string) == "Bold words plain")
        precondition(write([text("only plain")]) && board.data(forType: .rtf) == nil,
                     "Plain clips must not gain an RTF representation")
        print("PASS: ordered text/separators, native file batches, single images, mixed RTFD roundtrip, multiple images, invalid payload preservation, formatted and plain-text paste")
    }
}
