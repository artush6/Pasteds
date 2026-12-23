import SwiftUI

/// A quiet icon button in the shelf's header. It turns orange while its feature is on.
struct IconControl<Icon: View>: View {
    /// Read by VoiceOver, and the start of the tooltip.
    let title: String
    /// What the tooltip adds: usually the keyboard shortcut.
    var hint: String?
    var active = false
    let action: () -> Void
    @ViewBuilder let icon: Icon
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShelfMetrics.controlRadius, style: .continuous)
        Button(action: action) {
            HStack(spacing: 6) { icon }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(active ? AnyShapeStyle(Accent.text) : AnyShapeStyle(Color.primary.opacity(hovering ? 0.9 : 0.68)))
                .padding(.horizontal, 8).frame(minWidth: 32, minHeight: 32)
                .background(active ? Accent.bright.opacity(0.15) : Color.primary.opacity(hovering ? 0.06 : 0), in: shape)
                .contentShape(shape)
        }
        // The shelf handles Tab, Space and Return itself, so a focus ring here would mislead.
        .buttonStyle(.plain).focusable(false)
        .onHover { hovering = $0 }
        .help(hint.map { "\(title) (\($0))" } ?? title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}
