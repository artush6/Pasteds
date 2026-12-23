import SwiftUI

/// The icons at the right of the header: search, content types, Select and close.
struct ShelfControls: View {
    @ObservedObject var ui: UIState
    let items: [Clip]
    @FocusState.Binding var searchFocused: Bool
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            if ui.isSearchOpen {
                searchField.padding(.trailing, 6).transition(.opacity)
            } else {
                IconControl(title: "Search", hint: "⌘F, or just type", action: { ui.openSearch() }) {
                    Image(systemName: "magnifyingglass")
                }
                .transition(.opacity)
            }
            IconControl(title: "Content types", hint: "Tab", active: !ui.kinds.isEmpty, action: { ui.isChoosingKinds.toggle() }) {
                Image(systemName: "line.3.horizontal.decrease")
                ForEach(ClipKind.allCases.filter(ui.kinds.contains), id: \.self) { kind in
                    Image(systemName: kind.symbol).font(.system(size: 11.5))
                }
            }
            .accessibilityValue(ui.kinds.isEmpty ? "All types" : ClipKind.allCases.filter(ui.kinds.contains).map(\.pluralTitle).joined(separator: ", "))
            .popover(isPresented: $ui.isChoosingKinds, arrowEdge: .top) { TypeSelector(ui: ui) }
            let picking = ui.isPickingSeveral(in: items)
            IconControl(title: picking ? "Done selecting" : "Select several clips", hint: picking ? "Esc" : "or ⌘-click, ⇧-click",
                        active: picking, action: { ui.toggleMultiSelect(in: items) }) {
                Image(systemName: picking ? "checkmark.circle.fill" : "checkmark.circle")
            }
            IconControl(title: "Close Pasteds", hint: "Esc", action: onClose) {
                Image(systemName: "xmark").font(.system(size: 13, weight: .medium))
            }
        }
    }

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: ShelfMetrics.controlRadius, style: .continuous)
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
            TextField("Search clipboard…", text: $ui.query)
                .textFieldStyle(.plain).font(.system(size: 12.5))
                .focused($searchFocused)
                .accessibilityLabel("Search clipboard")
            Button(action: ui.closeSearch) {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain).focusable(false).help("Close search (Esc)").accessibilityLabel("Close search")
        }
        .padding(.horizontal, 11).frame(width: 210, height: 31)
        .background(Color.primary.opacity(0.045), in: shape)
        .overlay(shape.strokeBorder(searchFocused ? Accent.bright.opacity(0.7) : Color.primary.opacity(0.055)))
    }
}
