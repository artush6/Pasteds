import SwiftUI

struct Keycap: View {
    let key: String
    let accent: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let dark = colorScheme == .dark
        Text(key).font(.system(size: 12, weight: .medium))
            .foregroundStyle(accent ? Color.white : Color.primary)
            .padding(.horizontal, key.count > 1 ? 7 : 0)
            .frame(minWidth: 26, minHeight: 24)
            .background {
                shape.fill(accent ? AnyShapeStyle(Accent.fill)
                                  : AnyShapeStyle(dark ? Color.white.opacity(0.1) : Color.white))
                    .shadow(color: accent ? Accent.deep : (dark ? Color.black.opacity(0.6) : Color(white: 0.89)), radius: 0, y: 2)
            }
            .overlay(shape.strokeBorder(accent ? Color.clear : Color.primary.opacity(0.1)))
            .padding(.bottom, 2)
    }
}
