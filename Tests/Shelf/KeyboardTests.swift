import AppKit

/// These tests dispatch events through NSApplication and the real panel monitor.
/// They never post global keystrokes or read/write the user's clipboard history.
final class KeyboardProbeView: NSView {
    var receivedKeys = 0
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        receivedKeys += 1
        super.keyDown(with: event)
    }
}

final class AlertPathProbe: NSResponder {
    var unhandledKeys = 0
    override func noResponder(for eventSelector: Selector) {
        // NSResponder's implementation plays the system alert. Count that path silently.
        unhandledKeys += 1
    }
}

@main
struct KeyboardTests {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        guard !NSScreen.screens.isEmpty else {
            fputs("Keyboard tests require access to the logged-in macOS display.\n", stderr)
            exit(78)
        }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PastedsKeyboardTests-" + UUID().uuidString)
        let store = ClipStore(baseURL: directory)
        defer {
            store.flushPendingWrites()
            try? FileManager.default.removeItem(at: directory)
        }
        for value in ["one", "two", "three"] {
            store.add(Clip(kind: .text, text: value, hash: value, date: Date()))
        }
        let controller = PanelController(store: store, watcher: PasteboardWatcher(store: store))
        controller.show()
        let panel = app.windows.compactMap { $0 as? ShelfPanel }.first!
        let probe = KeyboardProbeView(frame: panel.contentView!.bounds)
        panel.contentView = probe
        let alertPath = AlertPathProbe()
        panel.nextResponder = alertPath
        panel.makeFirstResponder(probe)

        func event(_ code: UInt16, _ characters: String,
                   modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: code)!
        }
        func send(_ code: UInt16, _ characters: String,
                  modifiers: NSEvent.ModifierFlags = []) {
            app.sendEvent(event(code, characters, modifiers: modifiers))
        }
        let right = String(UnicodeScalar(NSRightArrowFunctionKey)!)
        let left = String(UnicodeScalar(NSLeftArrowFunctionKey)!)

        // Selection changes operate on clip IDs, while clipboard output follows visible order.
        let items = store.clips
        let state = UIState()
        precondition(state.selectedClips(in: items).map(\.id) == [items[0].id])
        state.select(2, in: items, modifiers: .command)
        precondition(state.selectedClips(in: items).map(\.id) == [items[0].id, items[2].id])
        state.select(0, in: items, modifiers: .command)
        precondition(state.selectedClips(in: items).map(\.id) == [items[2].id])
        state.select(2, in: items, modifiers: .command)
        precondition(state.hasExplicitSelection && state.selectedClips(in: items).isEmpty,
                     "Toggling the final clip off must preserve an explicit empty selection")
        state.reconcileSelection(in: items)
        precondition(state.selectedClips(in: items).isEmpty)
        state.select(0, in: items)
        state.select(2, in: items, modifiers: .shift)
        precondition(state.selectedClips(in: items).map(\.id) == items.map(\.id))
        state.select(1, in: items, modifiers: .shift)
        precondition(state.selectedClips(in: items).map(\.id) == Array(items.prefix(2)).map(\.id),
                     "Reversing a shift range must contract it from the original anchor")
        state.selectAll(in: items)
        state.reconcileSelection(in: [items[2]])
        precondition(state.selectedClips(in: [items[2]]).map(\.id) == [items[2].id])
        state.reconcileSelection(in: [])
        precondition(state.selectedIDs.isEmpty && state.selectedClips(in: []).isEmpty)

        controller.ui.select(0, in: items)
        controller.ui.select(0, in: items, modifiers: .command)
        send(36, "\r")
        precondition(panel.isVisible && controller.ui.selectedClips(in: items).isEmpty && controller.ui.pasteError == nil,
                     "Return with an explicit empty selection must be a silent no-op")
        send(124, right)
        precondition(controller.ui.selectedClips(in: items).map(\.id) == [items[1].id],
                     "Plain keyboard navigation must restore one selected clip")
        precondition(controller.ui.selection == 1 && probe.receivedKeys == 0)
        send(124, right, modifiers: .shift)
        precondition(controller.ui.selectedClips(in: items).map(\.id) == Array(items[1...2]).map(\.id),
                     "Shift-arrow must extend selection without reaching the responder")
        send(0, "a", modifiers: .command)
        precondition(controller.ui.selectedClips(in: items).count == 3 && probe.receivedKeys == 0,
                     "Command-A must select all clips when no field editor is active")
        controller.ui.select(1, in: items)
        send(124, right)
        send(124, right) // Moving beyond the final card is a silent no-op.
        precondition(controller.ui.selection == 2 && probe.receivedKeys == 0)
        send(123, left, modifiers: .command)
        precondition(controller.ui.selection == 1 && probe.receivedKeys == 0)
        send(48, "\t")
        precondition(controller.ui.kinds == [.text] && probe.receivedKeys == 0)
        controller.ui.query = "filter"
        send(53, "\u{1b}")
        precondition(controller.ui.query.isEmpty && probe.receivedKeys == 0)
        send(51, "\u{7f}")
        precondition(probe.receivedKeys == 0 && alertPath.unhandledKeys == 0)

        // Unassigned keys reach the responder chain, whose panel endpoint stays quiet.
        send(40, "k", modifiers: .control)
        precondition(probe.receivedKeys == 1 && alertPath.unhandledKeys == 0)
        let standardPanel = NSPanel(contentRect: panel.frame, styleMask: .borderless,
                                    backing: .buffered, defer: false)
        standardPanel.nextResponder = alertPath
        standardPanel.keyDown(with: event(40, "k", modifiers: .control))
        precondition(alertPath.unhandledKeys == 1, "The control panel must exercise the alert path")

        // Context menus temporarily own key status and all navigation keys.
        let menu = NSMenu(title: "Context")
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        let menuWindow = NSPanel(contentRect: NSRect(x: panel.frame.minX + 80,
            y: panel.frame.maxY + 10, width: 100, height: 80), styleMask: .nonactivatingPanel,
            backing: .buffered, defer: false)
        menuWindow.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        precondition(panel.isVisible, "A tracked menu taking key status must not dismiss the shelf")
        controller.ui.selection = 0
        let beforeMenuKey = probe.receivedKeys
        send(124, right)
        precondition(controller.ui.selection == 0 && probe.receivedKeys == beforeMenuKey + 1,
                     "Shelf navigation must yield to native menu navigation")
        let menuClick = NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 10, y: 10),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: menuWindow.windowNumber, context: nil, eventNumber: 1,
            clickCount: 1, pressure: 1)!
        app.sendEvent(menuClick)
        precondition(panel.isVisible, "Clicks in tracked menu windows must leave the shelf open")
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu)
        menuWindow.orderOut(nil)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(probe)
        let afterMenuKey = probe.receivedKeys
        send(124, right)
        precondition(controller.ui.selection == 1 && probe.receivedKeys == afterMenuKey,
                     "Shelf navigation must resume after menu tracking")

        // The quiet window fallback must not interfere with legitimate native text editing.
        let textField = NSTextField(string: "Draft")
        textField.frame = NSRect(x: 24, y: 24, width: 240, height: 24)
        probe.addSubview(textField)
        panel.makeFirstResponder(textField)
        let editor = panel.firstResponder as! NSTextView
        editor.setSelectedRange(NSRange(location: editor.string.count, length: 0))
        controller.ui.query = "Draft"
        send(0, "a")
        precondition(editor.string == "Drafta", "Native text input must reach the field editor")
        send(123, left)
        precondition(editor.selectedRange().location == 5)
        send(124, right, modifiers: .shift)
        precondition(editor.selectedRange() == NSRange(location: 5, length: 1))
        send(51, "\u{7f}")
        precondition(editor.string == "Draft", "Native delete must retain normal editing behavior")
        editor.string = ""
        editor.setSelectedRange(NSRange(location: 0, length: 0))
        controller.ui.query = ""
        send(0, "a", modifiers: .command)
        precondition(controller.ui.selectedClips(in: items).count == 3,
                     "Command-A must select clips even when the initially empty search has focus")
        editor.string = "Draft"
        controller.ui.query = "Draft"
        editor.setSelectedRange(NSRange(location: editor.string.count, length: 0))
        send(0, "a", modifiers: .command)
        precondition(editor.selectedRange() == NSRange(location: 0, length: 5),
                     "Command-A must keep native select-all behavior in a nonempty search field")
        editor.setSelectedRange(NSRange(location: editor.string.count, length: 0))
        controller.ui.query = ""
        editor.string = ""
        panel.makeFirstResponder(probe)
        send(49, " ")
        precondition(controller.ui.isPreviewing, "Space opens the preview when nothing is being searched")
        send(53, "\u{1b}")
        precondition(!controller.ui.isPreviewing && panel.isVisible, "Esc closes the preview before the shelf")
        controller.ui.query = "x"
        send(49, " ")
        precondition(!controller.ui.isPreviewing, "Space is typed into a search, not used for preview")
        controller.ui.query = ""
        panel.makeFirstResponder(textField)
        editor.string = "Draft"
        editor.setSelectedRange(NSRange(location: editor.string.count, length: 0))
        controller.ui.isEditingGroup = true
        send(123, left)
        precondition(editor.selectedRange().location == 4, "Group name editing bypasses card navigation")
        controller.ui.isEditingGroup = false
        controller.hide(animated: false)

        // Dragging clips: group tabs read their IDs, other apps read real text.
        let dragged = Array(store.clips.prefix(2))
        let provider = ClipDragItem.provider(for: dragged, store: store, separator: " ")
        precondition(provider.hasItemConformingToTypeIdentifier("public.utf8-plain-text"), "Other apps get plain text")
        var dropped: [UUID]?
        precondition(ClipDrop.loadIDs(from: [provider]) { dropped = $0 })
        let deadline = Date().addingTimeInterval(2)
        while dropped == nil && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        precondition(dropped == dragged.map(\.id), "A drop onto a group receives every dragged clip, in order")
        precondition(!ClipDrop.loadIDs(from: [NSItemProvider(object: "outside text" as NSString)]) { _ in },
                     "Text dragged in from other apps is not taken as clips")
        print("PASS: ID-based multi-selection/ranges/filter prune, Cmd-A/Shift-arrow, silent navigation, native text editing, preview toggling, drag payloads for groups and apps, and context-menu tracking")
    }
}
