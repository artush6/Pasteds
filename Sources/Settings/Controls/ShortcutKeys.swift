import SwiftUI

/// ⇧⌘V drawn as keys, the last one orange, as on the website.
struct ShortcutKeys: View {
    let shortcut: String

    var body: some View {
        let keys = shortcut.map(String.init)
        if !shortcut.isEmpty, shortcut.count <= 5, !shortcut.contains(" ") {
            HStack(spacing: 5) {
                ForEach(keys.indices, id: \.self) { index in
                    Keycap(key: keys[index], accent: index == keys.count - 1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Shortcut \(shortcut)")
        } else {
            Text(shortcut).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }
}
