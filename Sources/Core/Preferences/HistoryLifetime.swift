import Foundation

/// How long a clip stays in history. Clips saved to groups stay until removed.
enum HistoryLifetime: String, CaseIterable, Identifiable {
    case day, week, month, forever
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        case .forever: "Forever"
        }
    }
    /// Seconds a clip is kept, or nil to keep it until the history limit pushes it out.
    var duration: TimeInterval? {
        switch self {
        case .day: 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        case .forever: nil
        }
    }
}
