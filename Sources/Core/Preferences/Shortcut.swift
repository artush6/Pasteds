import Foundation

/// A key combination for opening the shelf, stored without depending on the API that registers it.
struct Shortcut: Codable, Equatable {
    struct Modifiers: OptionSet, Codable, Equatable {
        let rawValue: Int
        static let command = Modifiers(rawValue: 1 << 0)
        static let shift = Modifiers(rawValue: 1 << 1)
        static let option = Modifiers(rawValue: 1 << 2)
        static let control = Modifiers(rawValue: 1 << 3)
    }

    /// The hardware key code, the same on every keyboard layout.
    var keyCode: Int
    var modifiers: Modifiers
    /// The key's label when it was recorded: "V", "Space", "F5".
    var key: String

    /// ⇧⌘V. Key code 9 is the V key.
    static let standard = Shortcut(keyCode: 9, modifiers: [.command, .shift], key: "V")
    /// ⌥⌘V, used when another app already owns ⇧⌘V.
    static let standardFallback = Shortcut(keyCode: 9, modifiers: [.command, .option], key: "V")

    /// Each key as drawn on a keycap, in the order macOS writes them: ⌃⌥⇧⌘ then the key.
    var symbols: [String] {
        var keys: [String] = []
        if modifiers.contains(.control) { keys.append("⌃") }
        if modifiers.contains(.option) { keys.append("⌥") }
        if modifiers.contains(.shift) { keys.append("⇧") }
        if modifiers.contains(.command) { keys.append("⌘") }
        return keys + [key]
    }

    var display: String { symbols.joined() }
}
