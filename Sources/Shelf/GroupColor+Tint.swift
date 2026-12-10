import SwiftUI

extension GroupColor {
    var tint: Color {
        switch self {
        case .violet: Color(red: 0.52, green: 0.49, blue: 0.59)
        case .blue: Color(red: 0.29, green: 0.56, blue: 0.90)
        case .mint: Color(red: 0.20, green: 0.65, blue: 0.52)
        case .amber: Color(red: 0.84, green: 0.58, blue: 0.20)
        case .rose: Color(red: 0.84, green: 0.38, blue: 0.52)
        }
    }
}
