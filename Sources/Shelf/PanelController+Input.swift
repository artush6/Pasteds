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
                self.ui.searchContinuesTyping = false
                if event.window !== self.panel && !self.ui.hasOpenPopover && !self.isTrackingMenu { self.hide() }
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
        // The header's popovers have no Cancel button of their own to take Escape.
        if event.keyCode == 53, ui.isChoosingKinds || ui.isListingGroups {
            ui.closePopovers()
            return nil
        }
        // Popovers must retain all native editing keys, including Return, Tab and shortcuts.
        guard !ui.hasOpenPopover, !isTrackingMenu, event.window === panel else { return event }
        let items = visibleClips
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let isTextEditing = event.window?.firstResponder is NSTextView
        if ui.searchContinuesTyping, let editor = event.window?.firstResponder as? NSTextView {
            ui.searchContinuesTyping = false
            // The field may still be catching up with letters typed before it had the keyboard.
            if editor.string != ui.query { editor.string = ui.query }
            editor.moveToEndOfDocument(nil)
        }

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
            ui.openSearch()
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
            if ui.isPreviewing, !ui.selectedClips(in: items).isEmpty { UsageReporter.shared.used(.preview) }
            return nil
        case 53: // Escape closes the preview, the search, then Select, and finally the shelf.
            if ui.isPreviewing {
                ui.isPreviewing = false
            } else if ui.isSearchOpen || !ui.query.isEmpty {
                let hadQuery = !ui.query.isEmpty
                ui.closeSearch()
                if hadQuery { ui.resetSelection(in: visibleClips) }
            } else if ui.isPickingSeveral(in: items) {
                ui.endMultiSelect(in: items)
            } else { hide() }
            return nil
        case 36, 76: // Return / keypad Enter. ⌥ drops formatting, ⇧ copies without pasting.
            let selected = ui.selectedClips(in: items)
            let plain = mods.contains(.option)
            if mods.contains(.shift) {
                if copyOnly(selected, plainText: plain) {
                    UsageReporter.shared.used(.copy)
                    hide()
                }
            } else {
                paste(selected, plainText: plain)
            }
            return nil
        case 48: // Tab cycles content kinds; Shift-Tab goes backwards.
            ui.cycleKind(backwards: mods.contains(.shift))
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
            ui.openSearch(continuingTyping: true)
            return nil
        }
        return event
    }
}
