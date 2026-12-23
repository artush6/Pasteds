import AppKit

extension PanelController {
    // MARK: Dragging clips out

    /// Starts a drag of `clips`. Once the pointer leaves the shelf, the shelf fades and lets
    /// the mouse through, so fields it was covering can take the drop. It returns when the drag ends.
    func beginDrag(_ clips: [Clip]) -> NSItemProvider {
        watchDrag()
        return ClipDragItem.provider(for: clips, store: store,
                                     separator: AppSettings.shared.pasteSeparator.stringValue)
    }

    private func watchDrag() {
        dragWatch?.invalidate()
        // Drags run AppKit's tracking loop, so the timer must run in common modes.
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.dragTick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        dragWatch = timer
    }

    private func dragTick() {
        guard NSEvent.pressedMouseButtons & 1 != 0 else {
            endDrag()
            return
        }
        if !isSteppedAside, !isOverShelf(NSEvent.mouseLocation) { stepAside() }
    }

    /// The group list opens above the shelf during a drag, and clips can be dropped on it too.
    private func isOverShelf(_ point: NSPoint) -> Bool {
        if panel.frame.contains(point) { return true }
        return ui.isListingGroups && (panel.childWindows ?? []).contains { $0.frame.contains(point) }
    }

    private func stepAside() {
        isSteppedAside = true
        ui.isPreviewing = false
        ui.isListingGroups = false
        panel.ignoresMouseEvents = true
        fade(to: 0, duration: 0.16)
    }

    private func endDrag() {
        dragWatch?.invalidate()
        dragWatch = nil
        guard isSteppedAside else { return }
        isSteppedAside = false
        panel.ignoresMouseEvents = false
        guard panel.isVisible else { return }
        fade(to: 1, duration: 0.22)
        panel.makeKeyAndOrderFront(nil)
    }

    private func fade(to alpha: CGFloat, duration: TimeInterval) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.alphaValue = alpha
            return
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = alpha
        }
    }
}
