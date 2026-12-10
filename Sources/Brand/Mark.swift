import AppKit

/// The app tile without its dot, for places where the "Pasteds." wordmark sits right beside it.
enum Mark {
    @MainActor static let image: NSImage = Bundle.main.image(forResource: "AppMark") ?? NSApp.applicationIconImage
}
