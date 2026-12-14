import AppKit
import SwiftUI

/// A floating window above the shelf that previews the selected clip. It never takes
/// keyboard focus, so the shelf keeps handling Space, arrows and Esc.
@MainActor
final class PreviewController {
    private let panel: NSPanel

    init(store: ClipStore, ui: UIState, selectedClip: @escaping () -> Clip?) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500),
                        styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                        backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        let host = NSHostingView(rootView: ClipPreviewView(store: store, ui: ui, selectedClip: selectedClip))
        host.sizingOptions = []
        panel.contentView = host
    }

    var isVisible: Bool { panel.isVisible }

    /// Centres the preview in the space above the shelf.
    func show(above shelf: NSRect) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(shelf) }) ?? NSScreen.main else { return }
        let room = screen.visibleFrame.maxY - shelf.maxY - 32
        let size = NSSize(width: min(860, screen.frame.width - 80), height: min(560, max(room, 200)))
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: shelf.maxY + 16,
                              width: size.width, height: size.height), display: true)
        panel.orderFront(nil)
    }

    func hide() {
        panel.orderOut(nil)
    }
}
