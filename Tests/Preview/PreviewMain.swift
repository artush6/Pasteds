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
        else { panel?.show() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if CommandLine.arguments.contains("--settings") { SettingsController.shared.show() }
        else { panel?.show() }
        return false
    }
}

@main
struct PastelPreview {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.applicationIconImage = NSImage(contentsOfFile: Bundle.main.resourcePath! + "/AppIcon.png")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PastelPreview-" + UUID().uuidString)
        let store = ClipStore(baseURL: directory)
        if !CommandLine.arguments.contains("--empty") {
            func text(_ content: String, kind: ClipKind = .text, app: String, bundleID: String) -> Clip {
                Clip(kind: kind, text: content, hash: ClipStore.digest(content), date: Date(), appName: app, bundleID: bundleID)
            }
            store.add(text("Less searching.\nMore making.\n\nA small collection of things worth keeping close.", app: "Notes", bundleID: "com.apple.Notes"))
            store.add(text("https://developer.apple.com/design/", kind: .link, app: "Safari", bundleID: "com.apple.Safari"))
            store.add(text("Meeting notes\n\n• Keep the first version simple\n• Make the details feel considered\n• Leave room for what comes next", app: "Notes", bundleID: "com.apple.Notes"))
            store.add(text("git checkout -b something-good\nswift build\n\n// A little less friction.", app: "Terminal", bundleID: "com.apple.Terminal"))
            let group = store.createGroup(name: "Everyday", color: .violet)!
            store.add(store.clips[2], to: group)
            _ = store.createGroup(name: "Work", color: .blue)
            _ = store.createGroup(name: "Inspiration", color: .rose)
        }
        let watcher = PasteboardWatcher(store: store)
        let panel = PanelController(store: store, watcher: watcher)
        let delegate = PreviewDelegate()
        delegate.panel = panel
        app.delegate = delegate
        withExtendedLifetime((store, watcher, panel, delegate)) { app.run() }
    }
}
