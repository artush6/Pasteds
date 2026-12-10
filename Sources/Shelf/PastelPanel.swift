import AppKit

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
