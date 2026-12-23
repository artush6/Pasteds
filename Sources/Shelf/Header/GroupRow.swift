import SwiftUI

/// One group in `GroupList`: color, name, clip count, and a handle while the pointer is on it.
struct GroupRow: View {
    let group: ClipGroup
    let count: Int
    let selected: Bool
    /// The row is being dragged to another place.
    let lifted: Bool
    let canMove: Bool
    let onDropClips: @MainActor ([UUID]) -> Void
    let action: () -> Void
    @State private var hovering = false
    @State private var targeted = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: 9) {
            Circle().fill(group.color.tint).frame(width: 7, height: 7).frame(width: 9)
            Text(group.name).font(.system(size: 12.5, weight: selected ? .semibold : .medium)).lineLimit(1)
            Spacer(minLength: 6)
            if canMove, hovering || lifted {
                Image(systemName: "line.3.horizontal").font(.system(size: 11)).foregroundStyle(.secondary)
            } else {
                Text("\(count)").font(.system(size: 11).monospacedDigit()).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 10).frame(height: 28)
        .background(Color.primary.opacity(hovering || lifted || targeted ? 0.09 : selected ? 0.06 : 0), in: shape)
        // Opaque while lifted, so the rows it passes over don't show through.
        .background(lifted ? Color(nsColor: .windowBackgroundColor) : .clear, in: shape)
        .overlay(shape.strokeBorder(targeted ? group.color.tint : .clear, lineWidth: 1.5))
        .contentShape(shape)
        .onHover { hovering = $0 }
        .onTapGesture(perform: action)
        .onDrop(of: [clipDragType], isTargeted: $targeted) { ClipDrop.loadIDs(from: $0, received: onDropClips) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(group.name), \(count) clip\(count == 1 ? "" : "s")")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
    }
}
