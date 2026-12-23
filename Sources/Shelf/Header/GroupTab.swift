import AppKit
import SwiftUI

/// One tab on the header's bar: History or a group. Clips can be dropped on a group.
struct GroupTab: View {
    let title: String
    let symbol: String
    let color: Color
    let selected: Bool
    var onDropClips: (@MainActor ([UUID]) -> Void)?
    let action: () -> Void
    @State private var targeted = false
    @State private var hovering = false

    private static let titleLimit: CGFloat = 160
    private static let edge: CGFloat = 11
    private static let gap: CGFloat = 7
    private static func symbolWidth(_ symbol: String) -> CGFloat { symbol == "circle.fill" ? 7 : 15 }

    /// The title's width at its heaviest, so opening a group never moves its neighbours.
    private static func titleWidth(_ title: String) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        return min(ceil((title as NSString).size(withAttributes: [.font: font]).width) + 1, titleLimit)
    }

    /// Known before drawing, so the bar can work out how many groups fit.
    static func width(title: String, symbol: String) -> CGFloat {
        edge * 2 + symbolWidth(symbol) + gap + titleWidth(title)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShelfMetrics.controlRadius, style: .continuous)
        Button(action: action) {
            HStack(spacing: Self.gap) {
                Image(systemName: symbol).font(.system(size: symbol == "circle.fill" ? 6 : 12, weight: .medium)).foregroundStyle(color)
                    .frame(width: Self.symbolWidth(symbol))
                Text(title).font(.system(size: 12, weight: selected ? .semibold : .medium)).lineLimit(1)
                    .frame(width: Self.titleWidth(title), alignment: .leading)
            }
            .padding(.horizontal, Self.edge).frame(height: 29)
            .foregroundStyle(selected ? .primary : .secondary)
            .background((selected || targeted) ? Color.primary.opacity(0.07) : Color.primary.opacity(hovering ? 0.035 : 0), in: shape)
            .overlay(shape.strokeBorder(targeted ? color : .clear, lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain).focusable(false).onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .onDrop(of: [clipDragType], isTargeted: $targeted) { providers in
            guard let onDropClips else { return false }
            return ClipDrop.loadIDs(from: providers, received: onDropClips)
        }
    }
}
