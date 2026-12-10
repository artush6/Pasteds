import SwiftUI

struct FooterLink: View {
    let title: String
    let url: URL
    @State private var hovering = false

    var body: some View {
        Link(destination: url) {
            Text(title).font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(hovering ? Accent.text : Color.secondary)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
