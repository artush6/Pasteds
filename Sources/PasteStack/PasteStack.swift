import AppKit
import Combine

/// Pastes several clips one at a time: after the first, each ⌘V in another app pastes the next.
/// Handy for filling in forms. Copying something else, or Stop in the menu bar, ends it.
@MainActor
final class PasteStack: ObservableObject {
    /// Clips still waiting their turn, after the one on the clipboard now.
    @Published private(set) var waiting: [Clip] = []
    /// True from the first paste until the last clip has been pasted.
    @Published private(set) var isActive = false

    private let store: ClipStore
    private let watcher: PasteboardWatcher
    private let keys = PasteKeyMonitor()
    private var expectedChangeCount = 0

    init(store: ClipStore, watcher: PasteboardWatcher) {
        self.store = store
        self.watcher = watcher
    }

    /// Call right after the first clip was pasted. The next one goes on the clipboard once that paste lands.
    func start(after first: Clip, then rest: [Clip]) {
        stop()
        guard !rest.isEmpty else { return }
        waiting = rest
        isActive = true
        expectedChangeCount = NSPasteboard.general.changeCount
        // Wait for Pasteds' own ⌘V to reach the other app before listening for the user's.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.isActive else { return }
            self.advance()
            self.keys.start { [weak self] in self?.userPasted() }
        }
    }

    func stop() {
        keys.stop()
        waiting = []
        isActive = false
    }

    private func userPasted() {
        // Someone copied something else: their clipboard wins.
        guard NSPasteboard.general.changeCount == expectedChangeCount else { return stop() }
        guard !waiting.isEmpty else { return stop() }
        // Let the app read the current clip before replacing it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.advance() }
    }

    private func advance() {
        guard isActive, let next = waiting.first else { return }
        guard Paster.write([next], store: store) else { return stop() }
        watcher.syncChangeCount()
        expectedChangeCount = NSPasteboard.general.changeCount
        waiting.removeFirst()
    }
}
