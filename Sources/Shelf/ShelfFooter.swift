import SwiftUI

/// The bottom row of the shelf: key hints, a paste error, or the multi-selection paste button.
struct ShelfFooter: View {
    @ObservedObject var ui: UIState
    let selectedClips: [Clip]
    let multiSelecting: Bool
    let actions: ShelfActions

    var body: some View {
        HStack(spacing: 16) {
            KeyHint(keys: "← →", label: "Navigate")
            KeyHint(keys: "⌘ click", label: "Select more")
            KeyHint(keys: "⇧ click", label: "Select range")
            Spacer(minLength: 12)
            if let error = ui.pasteError {
                Text(error).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                Button { ui.pasteError = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss paste error")
            } else if selectedClips.count > 1 || multiSelecting {
                Text("\(selectedClips.count) selected").font(.system(size: 11)).foregroundStyle(.secondary)
                Button("Copy") { actions.copy(selectedClips, false) }.buttonStyle(.borderless)
                if selectedClips.count > 1 {
                    Button("One by One") { actions.pasteOneByOne(selectedClips) }
                        .buttonStyle(.borderless)
                        .help("Paste the first clip now. Each ⌘V after that pastes the next one.")
                }
                pasteButton
            } else {
                KeyHint(keys: "↩", label: "Paste")
                KeyHint(keys: "⌥↩", label: "Plain text")
                KeyHint(keys: "⇧↩", label: "Copy")
                KeyHint(keys: "esc", label: "Close")
            }
        }
        .padding(.horizontal, 26).frame(height: 46)
    }

    private var pasteButton: some View {
        Button {
            actions.paste(selectedClips, false)
        } label: {
            HStack(spacing: 9) {
                Text("Paste \(selectedClips.count) clip\(selectedClips.count == 1 ? "" : "s")")
                Text("↩").opacity(0.75)
            }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Accent.fill, in: RoundedRectangle(cornerRadius: 8))
            .shadow(color: Accent.bright.opacity(selectedClips.isEmpty ? 0 : 0.35), radius: 8, y: 2)
            .opacity(selectedClips.isEmpty ? 0.45 : 1)
        }
        .buttonStyle(.plain).disabled(selectedClips.isEmpty)
    }
}
