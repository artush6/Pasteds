import Foundation

/// How many clips history keeps. Clips saved to groups never count.
enum HistoryLimit: Int, CaseIterable, Identifiable {
    case hundred = 100, fiveHundred = 500, thousand = 1000, fiveThousand = 5000
    var id: Int { rawValue }
    var title: String { rawValue.formatted() }
}
