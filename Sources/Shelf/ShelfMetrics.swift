import Foundation

/// The shelf's sizes, shared by the window (`PanelController`) and what is drawn in it.
enum ShelfMetrics {
    /// The gap between the shelf and the screen's edges.
    static let margin: CGFloat = 12
    static let cornerRadius: CGFloat = 22
    /// Between the shelf's edge and what's in it: the same at the sides and at the bottom.
    static let padding: CGFloat = 20
    static let headerHeight: CGFloat = 54
    /// Between the header and the clips.
    static let headerGap: CGFloat = 4
    /// Header and clips. The window adds `footerHeight` only while the footer shows.
    static let height = headerHeight + headerGap + cardSize.height + padding
    static let footerControlHeight: CGFloat = 30
    static let footerHeight = footerControlHeight + padding
    static let cardSize = CGSize(width: 260, height: 236)
    static let cardRadius: CGFloat = 13
    static let controlRadius: CGFloat = 9
}
