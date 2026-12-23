import AppKit

// A separate, disposable app for visual checks. Never reads or writes real history.
@MainActor
final class PreviewDelegate: NSObject, NSApplicationDelegate {
    var panel: PanelController?
    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--dark") { AppSettings.shared.theme = .dark }
        else if CommandLine.arguments.contains("--light") { AppSettings.shared.theme = .light }
        AppSettings.shared.applyAppearance()
        NSApp.activate()
        if CommandLine.arguments.contains("--check-updates") { UpdateChecker.shared.checkNow() }
        if CommandLine.arguments.contains("--settings") { SettingsController.shared.show() }
        else { panel?.show(); applyStateArgument() }
    }

    /// `--state=group|multi|search|types|groups|preview` opens the shelf in that state, for screenshots.
    private func applyStateArgument() {
        guard let panel, let state = CommandLine.arguments.first(where: { $0.hasPrefix("--state=") })?.dropFirst(8) else { return }
        switch state {
        case "group":
            panel.ui.groupID = panel.store.groups.first?.id
            panel.ui.resetSelection(in: panel.visibleClips)
        case "multi":
            let items = panel.visibleClips
            panel.ui.select(0, in: items)
            panel.ui.select(2, in: items, modifiers: .command)
            panel.ui.select(3, in: items, modifiers: .command)
        case "preview":
            panel.ui.select(1, in: panel.visibleClips)
            panel.ui.isPreviewing = true
        case "types":
            panel.ui.kinds = [.link, .image]
            panel.ui.isChoosingKinds = true
        case "groups":
            panel.ui.isListingGroups = true
        case "search":
            panel.ui.openSearch()
            panel.ui.query = "notes"
            panel.ui.resetSelection(in: panel.visibleClips)
        default:
            break
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if CommandLine.arguments.contains("--settings") { SettingsController.shared.show() }
        else { panel?.show() }
        return false
    }
}

@main
struct PastedsPreview {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.applicationIconImage = NSImage(contentsOfFile: Bundle.main.resourcePath! + "/AppIcon.png")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PastedsPreview-" + UUID().uuidString)
        let store = ClipStore(baseURL: directory)
        if !CommandLine.arguments.contains("--empty") {
            addSampleHistory(to: store, in: directory)
        }
        if CommandLine.arguments.contains("--many-groups") {
            let names = ["Invoices", "Code snippets", "Email replies", "Recipes", "Addresses", "Client Aurora",
                         "Reading list", "Travel", "Receipts", "Meeting notes", "Shipping", "Passphrases to rotate"]
            // Enough to overflow the header on a wide display too.
            for (index, name) in (names + names.map { $0 + " 2" }).enumerated() {
                store.createGroup(name: name, color: GroupColor.allCases[index % GroupColor.allCases.count])
            }
        }
        let watcher = PasteboardWatcher(store: store)
        let panel = PanelController(store: store, watcher: watcher)
        let delegate = PreviewDelegate()
        delegate.panel = panel
        app.delegate = delegate
        withExtendedLifetime((store, watcher, panel, delegate)) { app.run() }
    }
}

/// Sample clips for screenshots and visual checks, oldest first, so the shelf
/// shows a realistic mix: notes, links, a command, an image and a file.
@MainActor
private func addSampleHistory(to store: ClipStore, in directory: URL) {
    func clip(_ kind: ClipKind, _ content: String, minutesAgo: Double, app: String, bundleID: String) -> Clip {
        Clip(kind: kind, text: content, hash: ClipStore.digest(content),
             date: Date().addingTimeInterval(-minutesAgo * 60 - 1), appName: app, bundleID: bundleID)
    }

    store.add(clip(.link, "https://github.com/artush6/Pasteds", minutesAgo: 52, app: "Safari", bundleID: "com.apple.Safari"))
    let notes = clip(.text, "Meeting notes\n\n• Keep the first version simple\n• Make the details feel considered\n• Leave room for what comes next",
                     minutesAgo: 38, app: "Notes", bundleID: "com.apple.Notes")
    store.add(notes)

    let pdf = directory.appendingPathComponent("Brand guidelines.pdf")
    try? Data("%PDF-1.4\n%%EOF\n".utf8).write(to: pdf)
    var file = Clip(kind: .file, hash: ClipStore.digest(pdf.path), date: Date().addingTimeInterval(-26 * 60 - 1),
                    appName: "Finder", bundleID: "com.apple.finder")
    file.paths = [pdf.path]
    store.add(file)

    store.add(clip(.text, "git clone https://github.com/artush6/Pasteds.git\ncd Pasteds\n./build.sh install",
                   minutesAgo: 14, app: "Terminal", bundleID: "com.apple.Terminal"))

    if let png = sampleImagePNG() {
        let name = "sample-gradient.png"
        try? png.write(to: store.imagesURL.appendingPathComponent(name))
        var image = Clip(kind: .image, hash: "i:" + ClipStore.digest(name), date: Date().addingTimeInterval(-9 * 60 - 1),
                         appName: "Preview", bundleID: "com.apple.Preview")
        image.imageName = name
        image.imageWidth = 2880
        image.imageHeight = 1800
        store.add(image)
    }

    store.add(clip(.link, "https://developer.apple.com/design/", minutesAgo: 4, app: "Safari", bundleID: "com.apple.Safari"))
    store.add(clip(.text, "Less searching.\nMore making.\n\nA small collection of things worth keeping close.",
                   minutesAgo: 1, app: "Notes", bundleID: "com.apple.Notes"))

    let everyday = store.createGroup(name: "Everyday", color: .violet)!
    if let saved = store.clips.first(where: { $0.id == notes.id }) { store.add(saved, to: everyday) }
    if let saved = store.clips.first(where: { $0.kind == .file }) { store.add(saved, to: everyday) }
    _ = store.createGroup(name: "Work", color: .blue)
    _ = store.createGroup(name: "Inspiration", color: .rose)
}

/// A soft pastel wash, drawn instead of shipped so the preview needs no assets.
private func sampleImagePNG() -> Data? {
    let size = NSSize(width: 1440, height: 900)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    NSColor(srgbRed: 0.96, green: 0.95, blue: 0.95, alpha: 1).setFill()
    NSRect(origin: .zero, size: size).fill()
    let blobs: [(NSColor, NSPoint, CGFloat)] = [
        (NSColor(srgbRed: 0.95, green: 0.78, blue: 0.85, alpha: 0.9), NSPoint(x: 300, y: 650), 620),
        (NSColor(srgbRed: 0.80, green: 0.92, blue: 0.86, alpha: 0.9), NSPoint(x: 1050, y: 700), 600),
        (NSColor(srgbRed: 0.99, green: 0.90, blue: 0.76, alpha: 0.9), NSPoint(x: 350, y: 150), 560),
        (NSColor(srgbRed: 0.80, green: 0.87, blue: 0.97, alpha: 0.9), NSPoint(x: 1150, y: 200), 640),
    ]
    for (color, center, radius) in blobs {
        NSGradient(starting: color, ending: color.withAlphaComponent(0))?
            .draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}
