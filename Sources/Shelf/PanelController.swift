import AppKit
import Combine
import SwiftUI

/// A nonactivating shelf: it can take keyboard input without replacing the paste destination.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    let store: ClipStore
    private let watcher: PasteboardWatcher
    let ui = UIState()
    let stack: PasteStack
    private(set) var panel: ShelfPanel!
    var keyMonitor: Any?
    var localClickMonitor: Any?
    var globalClickMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var menuObservers: [NSObjectProtocol] = []
    private var menuTrackingDepth = 0
    var isTrackingMenu: Bool { menuTrackingDepth > 0 }
    private var isHiding = false
    private var transition = 0
    private var destination: NSRunningApplication?
    private var displayID: CGDirectDisplayID?
    private var preview: PreviewController!
    private var previewObserver: AnyCancellable?
    private var footerObserver: AnyCancellable?
    /// Polls the mouse while a clip is dragged out (see PanelController+Drag).
    var dragWatch: Timer?
    /// The shelf is faded out of the way of a drag.
    var isSteppedAside = false

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init(store: ClipStore, watcher: PasteboardWatcher) {
        self.store = store
        self.watcher = watcher
        stack = PasteStack(store: store, watcher: watcher)
        super.init()
        buildPanel()
        preview = PreviewController(store: store, ui: ui) { [weak self] in self?.selectedClip }
        previewObserver = ui.$isPreviewing.removeDuplicates().sink { [weak self] showing in
            guard let self else { return }
            if showing && self.selectedClip != nil { self.preview.show(above: self.panel.frame) } else { self.preview.hide() }
        }
        // The view reports the footer while SwiftUI is updating, so the window resizes just after.
        footerObserver = ui.$showsFooter.removeDuplicates().dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.resizeForFooter() }
        }
        let notifications = NotificationCenter.default
        menuObservers = [
            notifications.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuTrackingDepth += 1 }
            },
            notifications.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.menuTrackingDepth = max(0, self.menuTrackingDepth - 1)
                }
            }
        ]
        screenObserver = notifications.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.repositionForScreenChange() }
        }
    }

    var visibleClips: [Clip] { ui.visibleClips(in: store) }

    /// The clip the keyboard cursor is on.
    var selectedClip: Clip? {
        let items = visibleClips
        return items.indices.contains(ui.selection) ? items[ui.selection] : nil
    }

    private func buildPanel() {
        let panel = ShelfPanel(contentRect: NSRect(x: 0, y: 0, width: 1200, height: ShelfMetrics.height),
                                styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                                backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.delegate = self
        // The shelf never activates Pasteds, and its icons need their tooltips.
        panel.allowsToolTipsWhenApplicationIsInactive = true
        panel.isReleasedWhenClosed = false

        let actions = ShelfActions(
            paste: { [weak self] clips, plain in self?.paste(clips, plainText: plain) },
            copy: { [weak self] clips, plain in
                UsageReporter.shared.used(.copy)
                self?.copyOnly(clips, plainText: plain)
            },
            delete: { [weak self] clips in clips.forEach { self?.delete($0) } },
            close: { [weak self] in self?.hide() },
            drag: { [weak self] clips in
                UsageReporter.shared.used(.drag)
                return self?.beginDrag(clips) ?? NSItemProvider()
            },
            preview: { [weak self] clip in self?.showPreview(of: clip) },
            edit: { [weak self] clip in
                UsageReporter.shared.used(.edit)
                self?.ui.editingClipID = clip.id
            },
            copyText: { [weak self] text in self?.copyText(text) },
            pasteOneByOne: { [weak self] clips in self?.pasteOneByOne(clips) }
        )
        let root = BarView(store: store, ui: ui, actions: actions)
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        panel.contentView = host
        self.panel = panel
    }

    // MARK: Show / hide

    func toggle() {
        panel.isVisible && !isHiding ? hide() : show()
    }

    func show() {
        if panel.isVisible && !isHiding {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
                ?? NSScreen.main else { return }
        displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        let frontmost = NSWorkspace.shared.frontmostApplication
        destination = frontmost?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : frontmost
        ui.closeSearch()
        ui.kinds = []
        ui.isMultiSelecting = false
        ui.showsFooter = false
        ui.resetSelection(in: visibleClips)
        ui.scrollToStartRequest = UUID()
        ui.closePopovers()
        ui.isPreviewing = false
        if let id = ui.groupID, !store.groups.contains(where: { $0.id == id }) { ui.groupID = nil }
        isHiding = false
        transition += 1

        let target = frame(for: screen)
        panel.setFrame(reduceMotion ? target : target.offsetBy(dx: 0, dy: -12), display: false)
        panel.alphaValue = reduceMotion ? 1 : 0
        panel.makeKeyAndOrderFront(nil)
        if !reduceMotion {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.36
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.61, 0.36, 1)
                panel.animator().setFrame(target, display: true)
                panel.animator().alphaValue = 1
            }
        }
        installMonitors()
        UsageReporter.shared.used(.openShelf)
    }

    func hide(animated: Bool = true) {
        guard panel.isVisible else { return }
        guard !isHiding || !animated else { return }
        transition += 1
        let currentTransition = transition
        removeMonitors()
        ui.closePopovers()
        ui.isPreviewing = false
        guard animated && !reduceMotion else {
            isHiding = false
            panel.orderOut(nil)
            panel.alphaValue = 1
            return
        }
        isHiding = true
        let originalFrame = panel.frame
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.24
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(originalFrame.offsetBy(dx: 0, dy: -8), display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.transition == currentTransition, self.isHiding else { return }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
                self.isHiding = false
            }
        })
    }

    /// Floats just inside the screen's left, right and bottom edges.
    private func frame(for screen: NSScreen) -> NSRect {
        let room = screen.frame.insetBy(dx: ShelfMetrics.margin, dy: ShelfMetrics.margin)
        let height = ShelfMetrics.height + (ui.showsFooter ? ShelfMetrics.footerHeight : 0)
        return NSRect(x: room.minX, y: room.minY, width: room.width, height: min(height, room.height))
    }

    private var currentScreen: NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == displayID
        } ?? NSScreen.main
    }

    private func repositionForScreenChange() {
        guard panel.isVisible, !isHiding, let screen = currentScreen else { return }
        panel.setFrame(frame(for: screen), display: true)
    }

    /// Grows upwards to show the footer, or shrinks back. The view keeps its content at the top.
    private func resizeForFooter() {
        guard panel.isVisible, !isHiding, let screen = currentScreen else { return }
        let target = frame(for: screen)
        if preview.isVisible { preview.show(above: target) }
        guard !reduceMotion else {
            panel.setFrame(target, display: true)
            panel.invalidateShadow()
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
        }, completionHandler: { [weak self] in
            // The window's shadow follows its rounded shape, which just changed.
            MainActor.assumeIsolated { self?.panel.invalidateShadow() }
        })
    }

    func windowDidResignKey(_ notification: Notification) {
        // Menus and popovers temporarily take key status. Give AppKit a turn to
        // announce menu tracking before deciding this was an outside interaction.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.panel.isKeyWindow, !self.isSteppedAside,
                  !self.ui.hasOpenPopover, !self.isTrackingMenu else { return }
            self.hide()
        }
    }

    // MARK: Actions

    func paste(_ clip: Clip) { paste([clip]) }

    /// Pastes the first clip now; each later ⌘V in that app pastes the next.
    func pasteOneByOne(_ clips: [Clip]) {
        guard let first = clips.first else { return }
        guard Paster.hasAccessibility else {
            ui.pasteError = "Pasting one by one needs Accessibility access, to notice each ⌘V."
            Paster.requestAccessibility()
            return
        }
        paste([first])
        stack.start(after: first, then: Array(clips.dropFirst()))
        UsageReporter.shared.used(.pasteOneByOne)
    }

    func paste(_ clips: [Clip], plainText: Bool = false) {
        stack.stop()
        let target = destination
        guard copyOnly(clips, plainText: plainText) else { return }
        UsageReporter.shared.used(plainText ? .pastePlain : clips.count > 1 ? .pasteSeveral : .paste)
        hide(animated: false)
        guard Paster.hasAccessibility else {
            Paster.requestAccessibility()
            return
        }
        guard let target, !target.isTerminated else { return }
        target.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            // Never send a paste into an unrelated app if focus changed in the meantime.
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier else { return }
            Paster.sendPasteKeystroke()
        }
    }

    @discardableResult
    func copyOnly(_ clip: Clip) -> Bool { copyOnly([clip]) }

    @discardableResult
    func copyOnly(_ clips: [Clip], plainText: Bool = false) -> Bool {
        guard !clips.isEmpty else { return false }
        guard Paster.write(clips, store: store, separator: AppSettings.shared.pasteSeparator.stringValue,
                           plainText: plainText) else {
            ui.pasteError = "One or more selected clips are no longer available. Your clipboard hasn’t been changed."
            return false
        }
        ui.pasteError = nil
        watcher.syncChangeCount()
        // Bumping in reverse preserves the selected visible order at the top of history.
        for clip in clips.reversed() { store.bump(hash: clip.hash) }
        return true
    }

    func copyText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        // Text taken from a clip that is already in history isn't a new copy.
        watcher.syncChangeCount()
    }

    func showPreview(of clip: Clip) {
        if let index = visibleClips.firstIndex(where: { $0.id == clip.id }) { ui.select(index, in: visibleClips) }
        ui.isPreviewing = true
        UsageReporter.shared.used(.preview)
    }

    func delete(_ clip: Clip) {
        store.remove(clip)
        ui.reconcileSelection(in: visibleClips)
    }
}
