import AppKit

extension PanelController {
    // MARK: Input

    func installMonitors() {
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
                if event.window !== self.panel && !self.ui.isEditing && !self.isTrackingMenu { self.hide() }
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

    func removeMonitors() {
        for monitor in [keyMonitor, localClickMonitor, globalClickMonitor] {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
        keyMonitor = nil
        localClickMonitor = nil
        globalClickMonitor = nil
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        // Naming groups must retain all native editing keys, including Return, Tab and shortcuts.
        guard !ui.isEditing, !isTrackingMenu, event.window === panel else { return event }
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
        case 49: // Space previews the selected clip, unless it is being typed into a search.
            if !ui.query.isEmpty { break }
            ui.isPreviewing.toggle()
            return nil
        case 53: // Escape closes the preview, clears search, then dismisses the shelf.
            if ui.isPreviewing {
                ui.isPreviewing = false
            } else if !ui.query.isEmpty {
                ui.query = ""
                ui.resetSelection(in: visibleClips)
            } else if ui.selectedClips(in: items).count > 1 {
                ui.select(ui.selection, in: items)
            } else { hide() }
            return nil
        case 36, 76: // Return / keypad Enter. ⌥ drops formatting, ⇧ copies without pasting.
            let selected = ui.selectedClips(in: items)
            let plain = mods.contains(.option)
            if mods.contains(.shift) {
                if copyOnly(selected, plainText: plain) { hide() }
            } else {
                paste(selected, plainText: plain)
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
