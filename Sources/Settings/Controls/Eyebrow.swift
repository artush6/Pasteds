import SwiftUI

/// The website's section label: an orange square, then monospaced orange text.
struct Eyebrow: View {
    let text: String
    var body: some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 1.5).fill(Accent.bright).frame(width: 6, height: 6)
            Text(text).font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(Accent.text)
        }
        .padding(.leading, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
