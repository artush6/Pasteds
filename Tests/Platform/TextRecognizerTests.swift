import AppKit

/// Draws known words into an image and checks that on-device recognition reads them back.
@main
struct TextRecognizerTests {
    static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PastedsOCRTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let size = NSSize(width: 900, height: 200)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        NSAttributedString(string: "Invoice number 48213", attributes: [
            .font: NSFont.systemFont(ofSize: 64, weight: .semibold), .foregroundColor: NSColor.black,
        ]).draw(at: NSPoint(x: 40, y: 60))
        NSGraphicsContext.restoreGraphicsState()
        let image = directory.appendingPathComponent("words.png")
        try rep.representation(using: .png, properties: [:])!.write(to: image)

        let text = await TextRecognizer.text(in: image)
        precondition(text.contains("Invoice") && text.contains("48213"), "Recognized: \(text)")
        let missing = await TextRecognizer.text(in: directory.appendingPathComponent("missing.png"))
        precondition(missing.isEmpty, "An unreadable image gives empty text, not a crash")
        print("PASS: on-device text recognition reads drawn text and tolerates missing images")
    }
}
