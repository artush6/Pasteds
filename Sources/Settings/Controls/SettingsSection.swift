import SwiftUI

/// A numbered eyebrow over a card of rows, with the same surface and hairline as a clip card.
struct SettingsSection<Content: View>: View {
    let title: String
    let content: Content
    @Environment(\.colorScheme) private var colorScheme

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 11) {
            Eyebrow(text: title)
            VStack(spacing: 0) { content }
                .background(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.83 : 0.96), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.075)))
                .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.2 : 0.05), radius: 15, y: 10)
        }
    }
}
