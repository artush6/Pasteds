import SwiftUI

/// The shelf's one header row: the name, the groups in the middle, and the icon controls.
struct ShelfHeader: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var ui: UIState
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var updates = UpdateChecker.shared
    let items: [Clip]
    @FocusState.Binding var searchFocused: Bool
    let actions: ShelfActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rowWidth: CGFloat = 0
    @State private var brandWidth: CGFloat = 0
    @State private var controlsWidth: CGFloat = 0
    private let spacing: CGFloat = 20

    var body: some View {
        HeaderLayout(spacing: spacing) {
            brand.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { brandWidth = $0 }
            GroupBar(store: store, ui: ui, room: rowWidth - brandWidth - controlsWidth - spacing * 2)
            ShelfControls(ui: ui, items: items, searchFocused: $searchFocused, onClose: actions.close)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { controlsWidth = $0 }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        .padding(.leading, ShelfMetrics.padding).padding(.trailing, 14)
        .frame(height: ShelfMetrics.headerHeight)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: ui.isSearchOpen)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            Image(nsImage: Mark.image)
                .resizable().frame(width: 26, height: 26)
                .accessibilityHidden(true)
            Wordmark(size: 17)
            if settings.pauseCapture {
                chip("Paused", symbol: "pause.fill").help("Copies aren't being saved. Resume from the menu bar.")
            }
            if let version = updates.availableVersion {
                Button {
                    actions.close()
                    SettingsController.shared.show()
                } label: { chip("\(version) available", symbol: "arrow.down.circle.fill") }
                    .buttonStyle(.plain).focusable(false)
                    .help("Open Settings to download Pasteds \(version)")
                    .accessibilityLabel("Pasteds \(version) available")
            }
        }
        .fixedSize()
    }

    private func chip(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 11, weight: .medium)).foregroundStyle(Accent.text)
            .padding(.horizontal, 8).frame(height: 22)
            .background(Accent.bright.opacity(0.12), in: Capsule())
    }
}
