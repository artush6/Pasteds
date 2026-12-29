import AppKit

/// Asks once whether Pasteds may share anonymous usage and crash reports. Nothing is sent before the answer.
@MainActor
enum UsagePrompt {
    static func askIfNeeded() {
        let usage = UsageReporter.shared
        guard usage.shouldAsk else { return }
        let alert = NSAlert()
        alert.messageText = "Help improve Pasteds?"
        alert.informativeText = """
        Pasteds can send anonymous reports: which features you use on which day, your versions of Pasteds and macOS, \
        and where in its code it crashed. They carry a random number, not your name. \
        Never your clips or anything you type. You can change this in Settings.
        """
        alert.addButton(withTitle: "Share")
        // Esc also means no.
        alert.addButton(withTitle: "Don’t Share").keyEquivalent = "\u{1b}"
        NSApp.activate()
        usage.setSharing(alert.runModal() == .alertFirstButtonReturn)
    }
}
