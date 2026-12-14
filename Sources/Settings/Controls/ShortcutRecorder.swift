import AppKit
import SwiftUI

/// Shows the shortcut as keycaps. Click it, then press a new combination; Esc cancels.
struct ShortcutRecorder: View {
    let shortcut: Shortcut?
    @Binding var isRecording: Bool
    var onRecord: (Shortcut) -> Void
    @State private var monitor: Any?

    var body: some View {
        Button { isRecording.toggle() } label: {
            Group {
                if isRecording {
                    Text("Press keys…").font(.system(size: 12, weight: .medium)).foregroundStyle(Accent.text)
                        .padding(.horizontal, 12).frame(height: 28)
                        .background(Accent.bright.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Accent.bright.opacity(0.6)))
                } else if let shortcut {
                    ShortcutKeys(keys: shortcut.symbols)
                } else {
                    Text("Not set").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isRecording ? "Press the new shortcut, or Esc to cancel" : "Click to record a new shortcut")
        .accessibilityLabel(isRecording ? "Recording shortcut. Press the new keys, or Escape to cancel."
                                        : "Shortcut \(shortcut?.display ?? "not set"). Change")
        .onChange(of: isRecording) { _, recording in recording ? startMonitor() : stopMonitor() }
        .onDisappear { isRecording = false; stopMonitor() }
    }

    private func startMonitor() {
        stopMonitor()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            nonisolated(unsafe) let event = event
            MainActor.assumeIsolated { handle(event) }
            return nil
        }
    }

    private func stopMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 53, flags.isDisjoint(with: [.command, .option, .control, .shift]) {
            isRecording = false
            return
        }
        var modifiers: Shortcut.Modifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        let key = Self.label(for: event)
        // A plain key or ⇧-key would stop that character from being typed anywhere.
        let isFunctionKey = key.hasPrefix("F") && key.count > 1
        guard !modifiers.isDisjoint(with: [.command, .option, .control]) || isFunctionKey else {
            NSSound.beep()
            return
        }
        isRecording = false
        onRecord(Shortcut(keyCode: Int(event.keyCode), modifiers: modifiers, key: key))
    }

    private static let namedKeys: [UInt16: String] = [
        49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 117: "⌦", 53: "⎋",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
    ]

    private static func label(for event: NSEvent) -> String {
        if let name = namedKeys[event.keyCode] { return name }
        // The key's own character, without ⇧ or ⌥ changing it ("1", not "!").
        let base = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? "?"
        return base.uppercased()
    }
}
