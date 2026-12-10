import SwiftUI

struct KeyHint: View {
    let keys: String
    let label: String
    var body: some View {
        HStack(spacing: 5) {
            Text(keys).font(.system(size: 10, weight: .medium))
                .padding(.horizontal, 4).frame(minHeight: 17)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 4))
            Text(label).font(.system(size: 10.5))
        }.foregroundStyle(.secondary)
    }
}
