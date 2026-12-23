import SwiftUI

/// Places three views in one row: the first at the left, the last at the right, and the
/// middle one centred on the shelf, moving aside only when a neighbour needs the room.
struct HeaderLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let content = sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(sizes.count - 1, 0))
        return CGSize(width: proposal.width ?? content, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        let first = bounds.minX + widths[0] + spacing
        let last = bounds.maxX - widths[2] - spacing - widths[1]
        let middle = max(first, min(bounds.midX - widths[1] / 2, last))
        for (subview, x) in zip(subviews, [bounds.minX, middle, bounds.maxX - widths[2]]) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        }
    }
}
