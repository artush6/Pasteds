import SwiftUI

/// A shortcut drawn as keys, the last one orange, as on the website.
struct ShortcutKeys: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(keys.indices, id: \.self) { index in
                Keycap(key: keys[index], accent: index == keys.count - 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Shortcut \(keys.joined())")
    }
}
