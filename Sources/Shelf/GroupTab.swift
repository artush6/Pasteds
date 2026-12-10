import SwiftUI

struct GroupTab: View {
    let title: String
    let symbol: String
    let color: Color
    let selected: Bool
    var onDropClips: (([UUID]) -> Void)?
    let action: () -> Void
    @State private var targeted = false
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: symbol == "circle.fill" ? 6 : 12, weight: .medium)).foregroundStyle(color)
                Text(title).font(.system(size: 12, weight: selected ? .semibold : .medium)).lineLimit(1)
            }
            .padding(.horizontal, 11).frame(height: 29)
            .foregroundStyle(selected ? .primary : .secondary)
            .background((selected || targeted) ? Color.primary.opacity(0.07) : Color.primary.opacity(hovering ? 0.035 : 0), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(targeted ? color : .clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .onDrop(of: [pastelClipType], isTargeted: $targeted) { providers in
            guard let callback = onDropClips, let provider = providers.first else { return false }
            _ = provider.loadDataRepresentation(forTypeIdentifier: pastelClipType) { data, _ in
                guard let data else { return }
                if let ids = try? JSONDecoder().decode([UUID].self, from: data) {
                    DispatchQueue.main.async { callback(ids) }
                } else if let string = String(data: data, encoding: .utf8), let id = UUID(uuidString: string) {
                    DispatchQueue.main.async { callback([id]) }
                }
            }
            return true
        }
    }
}
