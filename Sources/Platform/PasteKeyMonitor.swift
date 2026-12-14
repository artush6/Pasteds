import AppKit

/// Notices ⌘V pressed in other apps. Needs Accessibility permission, which automatic paste
/// already asks for. Only runs while a paste stack is active.
@MainActor
final class PasteKeyMonitor {
    private var monitor: Any?

    func start(onPaste: @escaping () -> Void) {
        stop()
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
            guard flags == .command, event.keyCode == 9 else { return } // 9 is the V key
            MainActor.assumeIsolated { onPaste() }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
