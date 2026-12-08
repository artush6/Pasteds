import AppKit
import SwiftUI

final class PastelPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        // Navigation is consumed by the monitor; native fields handle their own edits.
        // Anything reaching the window is unassigned. NSResponder's default beeps here.
    }

    // A clipboard shelf overlays the Dock instead of reserving workspace beside it.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

@MainActor
final class UIState: ObservableObject {
    @Published var query = ""
    @Published var selection = 0
    @Published var filter: ClipKind?
    @Published var groupID: UUID?
    @Published var isEditingGroup = false
    @Published var searchFocusRequest = UUID()
    @Published var selectedIDs: Set<UUID> = []
    @Published var hasExplicitSelection = false
    @Published var selectionAnchorID: UUID?
    @Published var pasteError: String?

    /// Visible order is also the order in which clips are combined on the clipboard.
    func selectedClips(in items: [Clip]) -> [Clip] {
        if hasExplicitSelection { return items.filter { selectedIDs.contains($0.id) } }
        return items.indices.contains(selection) ? [items[selection]] : []
    }

    func isSelected(_ clip: Clip, index: Int) -> Bool {
        hasExplicitSelection ? selectedIDs.contains(clip.id) : index == selection
    }

    func select(_ index: Int, in items: [Clip], modifiers: NSEvent.ModifierFlags = []) {
        guard items.indices.contains(index) else { return }
        if modifiers.contains(.shift) {
            let anchor = selectionAnchorID.flatMap { id in items.firstIndex { $0.id == id } }
                ?? min(max(selection, 0), items.count - 1)
            if selectionAnchorID == nil { selectionAnchorID = items[anchor].id }
            let range = Set(items[min(anchor, index)...max(anchor, index)].map(\.id))
            selectedIDs = modifiers.contains(.command) ? selectedIDs.union(range) : range
        } else if modifiers.contains(.command) {
            var ids = Set(selectedClips(in: items).map(\.id))
            if !ids.insert(items[index].id).inserted { ids.remove(items[index].id) }
            selectedIDs = ids
            selectionAnchorID = items[index].id
        } else {
            selectedIDs = [items[index].id]
            selectionAnchorID = items[index].id
        }
        hasExplicitSelection = true
        selection = index
    }

    func selectAll(in items: [Clip]) {
        selectedIDs = Set(items.map(\.id))
        hasExplicitSelection = true
        if let first = items.first { selectionAnchorID = first.id }
        selection = min(selection, max(0, items.count - 1))
    }

    func resetSelection(in items: [Clip]) {
        selection = 0
        selectedIDs.removeAll()
        hasExplicitSelection = false
        selectionAnchorID = items.first?.id
        pasteError = nil
    }

    func reconcileSelection(in items: [Clip]) {
        let visibleIDs = Set(items.map(\.id))
        let previouslyHadItems = !selectedIDs.isEmpty
        selectedIDs.formIntersection(visibleIDs)
        if previouslyHadItems && selectedIDs.isEmpty { hasExplicitSelection = false }
        selection = min(max(selection, 0), max(0, items.count - 1))
        if let selectionAnchorID, !visibleIDs.contains(selectionAnchorID) {
            self.selectionAnchorID = items.indices.contains(selection) ? items[selection].id : nil
        }
    }

    static let filters: [ClipKind?] = [nil, .text, .link, .image, .file]
}

/// A nonactivating shelf: it can take keyboard input without replacing the paste destination.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private let store: ClipStore
    private let watcher: PasteboardWatcher
    let ui = UIState()
    private var panel: PastelPanel!
    private var keyMonitor: Any?
    private var localClickMonitor: Any?
    private var globalClickMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var menuObservers: [NSObjectProtocol] = []
    private var menuTrackingDepth = 0
    private var isTrackingMenu: Bool { menuTrackingDepth > 0 }
    private var isHiding = false
    private var transition = 0
    private var destination: NSRunningApplication?
    private var displayID: CGDirectDisplayID?

    private let barHeight: CGFloat = 424
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init(store: ClipStore, watcher: PasteboardWatcher) {
        self.store = store
        self.watcher = watcher
        super.init()
        buildPanel()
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

    var visibleClips: [Clip] {
        store.clips(in: ui.groupID).filter { clip in
            (ui.filter == nil || clip.kind == ui.filter) && clip.matches(ui.query)
        }
    }

    private func buildPanel() {
        let panel = PastelPanel(contentRect: NSRect(x: 0, y: 0, width: 1200, height: barHeight),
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
        panel.isReleasedWhenClosed = false

        let root = BarView(
            store: store, ui: ui,
            onPaste: { [weak self] in self?.paste($0) },
            onDelete: { [weak self] in self?.delete($0) },
            onClose: { [weak self] in self?.hide() },
            onPasteSelection: { [weak self] in self?.paste($0) },
            onCopySelection: { [weak self] in self?.copyOnly($0) }
        )
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        let glass = NSGlassEffectView()
        glass.cornerRadius = 0
        glass.contentView = host
        panel.contentView = glass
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
        let target = frame(for: screen)

        let frontmost = NSWorkspace.shared.frontmostApplication
        destination = frontmost?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : frontmost
        ui.query = ""
        ui.filter = nil
        ui.resetSelection(in: visibleClips)
        ui.isEditingGroup = false
        if let id = ui.groupID, !store.groups.contains(where: { $0.id == id }) { ui.groupID = nil }
        isHiding = false
        transition += 1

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
    }

    func hide(animated: Bool = true) {
        guard panel.isVisible else { return }
        guard !isHiding || !animated else { return }
        transition += 1
        let currentTransition = transition
        removeMonitors()
        ui.isEditingGroup = false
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

    private func frame(for screen: NSScreen) -> NSRect {
        NSRect(x: screen.frame.minX, y: screen.frame.minY,
               width: screen.frame.width, height: min(barHeight, screen.frame.height))
    }

    private func repositionForScreenChange() {
        guard panel.isVisible, !isHiding else { return }
        let screen = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == displayID
        } ?? NSScreen.main
        if let screen { panel.setFrame(frame(for: screen), display: true) }
    }

    func windowDidResignKey(_ notification: Notification) {
        // Menus and popovers temporarily take key status. Give AppKit a turn to
        // announce menu tracking before deciding this was an outside interaction.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.panel.isKeyWindow,
                  !self.ui.isEditingGroup, !self.isTrackingMenu else { return }
            self.hide()
        }
    }

    // MARK: Actions

    func paste(_ clip: Clip) { paste([clip]) }

    func paste(_ clips: [Clip]) {
        let target = destination
        guard copyOnly(clips) else { return }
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
    func copyOnly(_ clips: [Clip]) -> Bool {
        guard !clips.isEmpty else { return false }
        guard Paster.write(clips, store: store, separator: AppSettings.shared.pasteSeparator.stringValue) else {
            ui.pasteError = "One or more selected clips are no longer available. Your clipboard hasn’t been changed."
            return false
        }
        ui.pasteError = nil
        watcher.syncChangeCount()
        // Bumping in reverse preserves the selected visible order at the top of history.
        for clip in clips.reversed() { store.bump(hash: clip.hash) }
        return true
    }

    func delete(_ clip: Clip) {
        store.remove(clip)
        ui.reconcileSelection(in: visibleClips)
    }

    // MARK: Input

    private func installMonitors() {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            nonisolated(unsafe) let event = event
            nonisolated(unsafe) var forwardedEvent: NSEvent? = event
            MainActor.assumeIsolated {
                if let self { forwardedEvent = self.handle(event) }
            }
            return forwardedEvent
        }
        let clickEvents: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: clickEvents) { [weak self] event in
            nonisolated(unsafe) let event = event
            MainActor.assumeIsolated {
                guard let self else { return }
                if event.window !== self.panel && !self.ui.isEditingGroup && !self.isTrackingMenu { self.hide() }
            }
            return event
        }
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: clickEvents) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isTrackingMenu else { return }
                self.hide()
            }
        }
    }

    private func removeMonitors() {
        for monitor in [keyMonitor, localClickMonitor, globalClickMonitor] {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
        keyMonitor = nil
        localClickMonitor = nil
        globalClickMonitor = nil
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        // Naming groups must retain all native editing keys, including Return, Tab and shortcuts.
        guard !ui.isEditingGroup, !isTrackingMenu, event.window === panel else { return event }
        let items = visibleClips
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let isTextEditing = event.window?.firstResponder is NSTextView

        if mods.contains(.command), event.charactersIgnoringModifiers == "," {
            hide(animated: false)
            SettingsController.shared.show()
            return nil
        }
        if mods.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "a" {
            if !ui.query.isEmpty, let editor = event.window?.firstResponder as? NSTextView {
                // Accessory apps have no Edit main-menu to dispatch this standard action.
                editor.selectAll(nil)
            } else {
                ui.selectAll(in: items)
            }
            return nil
        }
        if mods.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "f" {
            ui.searchFocusRequest = UUID()
            return nil
        }
        if mods.contains(.command),
           let n = Int(event.charactersIgnoringModifiers ?? ""), (1...9).contains(n) {
            if items.indices.contains(n - 1) { paste(items[n - 1]) }
            return nil
        }
        if mods.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "w" {
            hide()
            return nil
        }
        if mods.contains(.command), event.keyCode == 51 {
            let selected = ui.selectedClips(in: items)
            for clip in selected { store.remove(clip) }
            ui.reconcileSelection(in: visibleClips)
            return nil
        }

        switch Int(event.keyCode) {
        case 53: // Escape clears search, then dismisses the shelf.
            if !ui.query.isEmpty {
                ui.query = ""
                ui.resetSelection(in: visibleClips)
            } else if ui.selectedClips(in: items).count > 1 {
                ui.select(ui.selection, in: items)
            } else { hide() }
            return nil
        case 36, 76: // Return / keypad Enter
            let selected = ui.selectedClips(in: items)
            if mods.contains(.shift) {
                if copyOnly(selected) { hide() }
            } else {
                paste(selected)
            }
            return nil
        case 48: // Tab cycles content kinds; Shift-Tab goes backwards.
            let all = UIState.filters
            let index = all.firstIndex(where: { $0 == ui.filter }) ?? 0
            let step = mods.contains(.shift) ? all.count - 1 : 1
            ui.filter = all[(index + step) % all.count]
            ui.resetSelection(in: visibleClips)
            return nil
        case 123, 124:
            if isTextEditing && !ui.query.isEmpty { return event }
            let index = min(max(items.count - 1, 0), max(0, ui.selection + (event.keyCode == 123 ? -1 : 1)))
            ui.select(index, in: items, modifiers: mods.contains(.shift) ? [.shift] : [])
            return nil
        case 125, 126: // Up / down always moves through search results.
            let index = min(max(items.count - 1, 0), max(0, ui.selection + (event.keyCode == 126 ? -1 : 1)))
            ui.select(index, in: items, modifiers: mods.contains(.shift) ? [.shift] : [])
            return nil
        case 115, 119:
            if isTextEditing { return event }
            let index = event.keyCode == 115 ? 0 : max(items.count - 1, 0)
            ui.select(index, in: items, modifiers: mods.contains(.shift) ? [.shift] : [])
            return nil
        case 51:
            if isTextEditing { return event }
            if !ui.query.isEmpty { ui.query.removeLast(); ui.resetSelection(in: visibleClips) }
            return nil
        default:
            break
        }

        if !isTextEditing, mods.isDisjoint(with: [.command, .control]),
           let chars = event.characters, !chars.isEmpty,
           chars.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && $0.value < 0xF700 }) {
            ui.query += chars
            ui.resetSelection(in: visibleClips)
            ui.searchFocusRequest = UUID()
            return nil
        }
        return event
    }
}
