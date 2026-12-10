import Foundation

enum PasteSeparator: String, CaseIterable, Identifiable {
    case newline, blankLine, space
    var id: String { rawValue }
    var title: String {
        switch self {
        case .newline: "New line"
        case .blankLine: "Blank line"
        case .space: "Space"
        }
    }
    var stringValue: String {
        switch self {
        case .newline: "\n"
        case .blankLine: "\n\n"
        case .space: " "
        }
    }
}
