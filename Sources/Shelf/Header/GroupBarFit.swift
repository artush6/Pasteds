import Foundation

/// Decides which groups are on the header's bar when there isn't room for all of them.
struct GroupBarFit: Equatable {
    /// How many groups, from the start of the user's order, belong on the bar.
    let count: Int
    /// The groups to draw, by index. An open group from further down takes the last place.
    let visible: [Int]

    /// - Parameters:
    ///   - widths: every group tab's width, in the user's order.
    ///   - active: the open group.
    ///   - room: the space for group tabs and the "more" button.
    ///   - more: the "more" button's width, needed only when some groups don't fit.
    init(widths: [CGFloat], active: Int?, room: CGFloat, more: CGFloat, spacing: CGFloat) {
        for count in stride(from: widths.count, through: 0, by: -1) {
            var visible = Array(0..<count)
            if let active, active >= count, !visible.isEmpty { visible[count - 1] = active }
            var needed = visible.reduce(0) { $0 + widths[$1] + spacing }
            if count < widths.count { needed += more + spacing }
            if needed <= room || count == 0 {
                self.count = count
                self.visible = visible
                return
            }
        }
        count = 0
        visible = []
    }
}
