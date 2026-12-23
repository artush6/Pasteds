import AppKit

/// Drives the real shelf window with its real view: size, search, content types, Select,
/// and which groups fit on the bar. Uses a disposable store and never posts global events.
@main
struct ShelfTests {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main else {
            fputs("Shelf tests require access to the logged-in macOS display.\n", stderr)
            exit(78)
        }
        groupBarFit()
        contentTypes()

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PastedsShelfTests-" + UUID().uuidString)
        let store = ClipStore(baseURL: directory)
        defer {
            store.flushPendingWrites()
            try? FileManager.default.removeItem(at: directory)
        }
        for value in ["alpha", "abacus", "beta"] {
            store.add(Clip(kind: .text, text: value, hash: value, date: Date()))
        }
        let controller = PanelController(store: store, watcher: PasteboardWatcher(store: store))
        let ui = controller.ui
        controller.show()
        let panel = controller.panel!
        func settle(_ seconds: TimeInterval = 0.5) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func send(_ code: UInt16, _ characters: String, modifiers: NSEvent.ModifierFlags = []) {
            app.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: code)!)
        }
        settle()

        // The shelf floats inside the screen's edges.
        let margin = ShelfMetrics.margin
        precondition(panel.frame == NSRect(x: screen.frame.minX + margin, y: screen.frame.minY + margin,
                                           width: screen.frame.width - margin * 2, height: ShelfMetrics.height),
                     "Unexpected shelf frame \(panel.frame)")

        checkCorners(of: panel)

        // Typing opens the search and keeps every letter, before and after the field takes over.
        precondition(!ui.isSearchOpen)
        for pause in [0, 0.002, 0.005, 0.01, 0.02, 0.04, 0.08, 0.3] {
            send(0, "a")
            precondition(ui.isSearchOpen && ui.query == "a")
            settle(pause)
            send(11, "b")
            settle(pause)
            send(0, "a")
            settle(0.3)
            precondition(ui.query == "aba", "Letters \(pause) s apart must follow each other, got \(ui.query)")
            precondition(panel.firstResponder is NSTextView, "The search field must take the keyboard")
            if pause < 0.3 {
                send(53, "\u{1b}")
                settle(0.3)
            }
        }
        precondition(controller.visibleClips.map(\.text) == ["abacus"])
        send(53, "\u{1b}")
        settle()
        precondition(ui.query.isEmpty && !ui.isSearchOpen && panel.isVisible, "Esc closes the search before the shelf")
        send(3, "f", modifiers: .command)
        settle()
        precondition(ui.isSearchOpen && panel.firstResponder is NSTextView, "Command-F opens the search")
        send(53, "\u{1b}")
        settle()
        precondition(!ui.isSearchOpen && panel.isVisible)

        // The footer is there only while several clips are being picked, or after a failed paste.
        ui.toggleMultiSelect(in: controller.visibleClips)
        settle()
        precondition(panel.frame.height == ShelfMetrics.height + ShelfMetrics.footerHeight && panel.frame.minY == screen.frame.minY + margin,
                     "Select must grow the shelf upwards")
        checkCorners(of: panel)
        precondition(ui.selectedClips(in: controller.visibleClips).isEmpty, "Select starts with nothing picked")
        send(53, "\u{1b}")
        settle()
        precondition(!ui.isMultiSelecting && panel.isVisible && panel.frame.height == ShelfMetrics.height, "Esc leaves Select")
        precondition(ui.selectedClips(in: controller.visibleClips).count == 1)
        ui.pasteError = "Missing"
        settle()
        precondition(panel.frame.height == ShelfMetrics.height + ShelfMetrics.footerHeight, "Paste errors need the footer")
        ui.pasteError = nil
        settle()

        // Tabs open on a click and move on a drag, which must not also open them.
        func mouse(_ type: NSEvent.EventType, _ point: NSPoint, in window: NSWindow) {
            app.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!)
            settle(0.02)
        }
        func click(_ point: NSPoint, in window: NSWindow) {
            mouse(.leftMouseDown, point, in: window)
            mouse(.leftMouseUp, point, in: window)
            settle()
        }
        func drag(_ from: NSPoint, by delta: NSSize, in window: NSWindow) {
            mouse(.leftMouseDown, from, in: window)
            for step in 1...10 {
                let part = CGFloat(step) / 10
                mouse(.leftMouseDragged, NSPoint(x: from.x + delta.width * part, y: from.y + delta.height * part), in: window)
            }
            mouse(.leftMouseUp, NSPoint(x: from.x + delta.width, y: from.y + delta.height), in: window)
            settle()
        }
        for name in ["One", "Two", "Three"] { store.createGroup(name: name, color: .blue) }
        settle()
        let history = GroupTab.width(title: "History", symbol: "clock")
        let tabs = ["One", "Two", "Three"].map { GroupTab.width(title: $0, symbol: "circle.fill") }
        let bar = history + tabs.reduce(0, +) + 28 + 3 * 4
        let first = (20 + panel.frame.width - 14) / 2 - bar / 2 + history + 3
        let headerY = panel.frame.height - ShelfMetrics.headerHeight / 2
        drag(NSPoint(x: first + tabs[0] / 2, y: headerY), by: NSSize(width: tabs[1] + 6, height: 0), in: panel)
        precondition(store.groups.map(\.name) == ["Two", "One", "Three"], "Dragging a tab right must move it, got \(store.groups.map(\.name))")
        precondition(ui.groupID == nil, "Moving a group must not open it")
        drag(NSPoint(x: first + tabs[1] + 3 + tabs[0] / 2, y: headerY), by: NSSize(width: -tabs[1] - 6, height: 0), in: panel)
        precondition(store.groups.map(\.name) == ["One", "Two", "Three"], "Dragging a tab left must move it back")
        click(NSPoint(x: first + tabs[0] / 2, y: headerY), in: panel)
        precondition(ui.groupID == store.groups[0].id, "Clicking a tab opens its group")
        ui.open(nil, in: store)

        // With too many groups the list opens; its rows open and move too.
        for index in 1...40 { store.createGroup(name: "Group number \(index)", color: .blue) }
        settle()
        ui.isListingGroups = true
        settle()
        guard let list = panel.childWindows?.first else { preconditionFailure("The group list must open") }
        let top = list.contentView!.bounds.height
        let secondRow = NSPoint(x: 100, y: top - (9 + 31 + 8 + 22 + 28 + 14))
        drag(secondRow, by: NSSize(width: 0, height: -56), in: list)
        precondition(store.groups.prefix(4).map(\.name) == ["One", "Three", "Group number 1", "Two"],
                     "Dragging a row must move it, got \(store.groups.prefix(4).map(\.name))")
        precondition(ui.groupID == nil && ui.isListingGroups && panel.isVisible)
        click(secondRow, in: list)
        precondition(ui.groupID == store.groups[1].id && !ui.isListingGroups && panel.isVisible, "Clicking a row opens its group")
        ui.open(store.groups.last!.id, in: store)
        settle()
        // Popovers keep the shelf open, and Esc closes only them.
        for path in [\UIState.isChoosingKinds, \UIState.isListingGroups] {
            ui[keyPath: path] = true
            settle()
            precondition(panel.isVisible, "Opening a popover must not close the shelf")
            send(53, "\u{1b}")
            settle()
            precondition(!ui.hasOpenPopover && panel.isVisible)
            precondition(panel.isKeyWindow, "The shelf must get the keyboard back from a popover")
        }

        // Reopening starts clean.
        ui.isMultiSelecting = true
        ui.toggleKind(.image)
        controller.hide(animated: false)
        controller.show()
        settle()
        precondition(ui.kinds.isEmpty && !ui.isMultiSelecting && panel.frame.height == ShelfMetrics.height)
        controller.hide(animated: false)
        print("PASS: floating frame, search opening and typing, footer growth, Select, popovers, content types, groups on the bar, clicking and dragging groups")
    }

    /// Content taller than the window gets cut off, and the first thing to go is the rounded corners.
    @MainActor static func checkCorners(of panel: NSPanel) {
        let view = panel.contentView!
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: image)
        let right = image.pixelsWide - 1, bottom = image.pixelsHigh - 1
        for (x, y) in [(0, 0), (right, 0), (0, bottom), (right, bottom)] {
            precondition((image.colorAt(x: x, y: y)?.alphaComponent ?? 1) < 0.05, "The shelf's corner at \(x), \(y) is cut off")
        }
        precondition((image.colorAt(x: right / 2, y: bottom / 2)?.alphaComponent ?? 0) > 0.9, "The shelf must be solid")
    }

    @MainActor static func contentTypes() {
        let ui = UIState()
        ui.cycleKind(backwards: false)
        precondition(ui.kinds == [.text])
        ui.cycleKind(backwards: true)
        ui.cycleKind(backwards: true)
        precondition(ui.kinds == [.file], "Shift-Tab wraps from all to files")
        ui.toggleKind(.link)
        precondition(ui.kinds == [.file, .link], "Several types can be ticked")
        ui.toggleKind(.link)
        ui.toggleKind(.file)
        precondition(ui.kinds.isEmpty, "Unticking the last type shows everything")
        ClipKind.allCases.forEach(ui.toggleKind)
        precondition(ui.kinds.isEmpty, "Every type ticked is no filter")
    }

    static func groupBarFit() {
        func fit(_ room: CGFloat, active: Int? = nil) -> GroupBarFit {
            GroupBarFit(widths: [100, 100, 100, 100], active: active, room: room, more: 80, spacing: 0)
        }
        precondition(fit(400).visible == [0, 1, 2, 3], "No More button when everything fits")
        precondition(fit(399).visible == [0, 1, 2], "The More button takes its share of the room")
        precondition(fit(300, active: 1).visible == [0, 1])
        precondition(fit(300, active: 3).visible == [0, 3] && fit(300, active: 3).count == 2, "An open hidden group takes the last place")
        precondition(fit(0).visible.isEmpty)
        precondition(GroupBarFit(widths: [], active: nil, room: 100, more: 80, spacing: 0).visible.isEmpty)
    }
}
