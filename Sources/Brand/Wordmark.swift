import SwiftUI

/// "Pasteds." with the orange full stop, as on the website.
struct Wordmark: View {
    var size: CGFloat = 17
    var body: some View {
        Text("Pasteds\(Text(".").foregroundStyle(Accent.bright))")
            .font(.system(size: size, weight: .medium)).tracking(-size * 0.02)
            .accessibilityLabel("Pasteds")
    }
}
