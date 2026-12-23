import SwiftUI

/// The row that appears under the clips while several are being picked, or when a paste failed.
struct ShelfFooter: View {
    @ObservedObject var ui: UIState
    let selectedClips: [Clip]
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
            } else {
                Text("\(selectedClips.count) selected").font(.system(size: 11)).foregroundStyle(.secondary)
                Button("Copy") { actions.copy(selectedClips, false) }.buttonStyle(.borderless).disabled(selectedClips.isEmpty)
                if selectedClips.count > 1 {
                    Button("One by One") { actions.pasteOneByOne(selectedClips) }
                        .buttonStyle(.borderless)
                        .help("Paste the first clip now. Each ⌘V after that pastes the next one.")
                }
                pasteButton
            }
        }
        .padding(.horizontal, ShelfMetrics.padding)
        .frame(height: ShelfMetrics.footerHeight, alignment: .top)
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
            .padding(.horizontal, 12).frame(height: ShelfMetrics.footerControlHeight)
            .background(Accent.flat, in: RoundedRectangle(cornerRadius: ShelfMetrics.controlRadius))
            .opacity(selectedClips.isEmpty ? 0.45 : 1)
        }
        .buttonStyle(.plain).disabled(selectedClips.isEmpty)
    }
}
