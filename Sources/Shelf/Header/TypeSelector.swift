import SwiftUI

/// The popover of the filter icon: tick one content type or several.
struct TypeSelector: View {
    @ObservedObject var ui: UIState

    var body: some View {
        VStack(spacing: 0) {
            TypeRow(symbol: "square.grid.2x2", title: "All types", ticked: ui.kinds.isEmpty) { ui.kinds = [] }
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.vertical, 5)
            ForEach(ClipKind.allCases, id: \.self) { kind in
                TypeRow(symbol: kind.symbol, title: kind.pluralTitle, ticked: ui.kinds.contains(kind)) { ui.toggleKind(kind) }
            }
        }
        .padding(7).frame(width: 180)
        .presentationBackground(Color(nsColor: .windowBackgroundColor))
    }
}

private struct TypeRow: View {
    let symbol: String
    let title: String
    let ticked: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 12)).frame(width: 16)
                    .foregroundStyle(ticked ? AnyShapeStyle(Accent.text) : AnyShapeStyle(.secondary))
                Text(title).font(.system(size: 12.5, weight: .medium))
                Spacer()
                if ticked {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Accent.text)
                }
            }
            .padding(.horizontal, 9).frame(height: 28)
            .background(Color.primary.opacity(hovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(ticked ? [.isSelected] : [])
    }
}
