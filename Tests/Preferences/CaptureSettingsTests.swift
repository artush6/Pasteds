import AppKit

@main
struct CaptureSettingsTests {
    @MainActor static func main() {
        let suite = "PastedsCaptureSettingsTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let settings = AppSettings(defaults: defaults, appliesAppearance: false)
        settings.pauseCapture = true
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let store = ClipStore(baseURL: directory)
        let pasteboard = NSPasteboard.withUniqueName()
        defer {
            store.flushPendingWrites()
            pasteboard.releaseGlobally()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let watcher = PasteboardWatcher(store: store, settings: settings, pasteboard: pasteboard)
        watcher.start()
        func copy(_ text: String) {
            pasteboard.clearContents()
            precondition(pasteboard.setString(text, forType: .string), "Requires access to the macOS pasteboard service")
        }
        func poll() { RunLoop.main.run(until: Date().addingTimeInterval(0.55)) }

        copy("A paused copy between polling ticks")
        settings.pauseCapture = false
        poll()
        precondition(store.clips.isEmpty, "Resuming must never capture content copied while paused")
        copy("A new copy after resuming")
        poll()
        precondition(store.clips.map(\.text) == ["A new copy after resuming"])
        settings.pauseCapture = true
        copy("Another paused copy")
        poll()
        settings.pauseCapture = false
        poll()
        precondition(store.clips.count == 1, "Paused polling must advance the observed change count")
        copy("Capture works again")
        poll()
        precondition(store.clips.count == 2 && store.clips.first?.text == "Capture works again")
        print("PASS: pause excludes copies before and between polling ticks; resume records only fresh copies")
    }
}
