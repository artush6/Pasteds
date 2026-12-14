import SwiftUI

/// Edits the text of a clip in place.
struct ClipEditor: View {
    var onCancel: () -> Void
    var onSave: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool

    init(text: String, onCancel: @escaping () -> Void, onSave: @escaping (String) -> Void) {
        self.onCancel = onCancel; self.onSave = onSave
        _text = State(initialValue: text)
    }

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Edit clip").font(.system(size: 16, weight: .semibold))
            TextEditor(text: $text)
                .font(.system(size: 13)).focused($focused)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
                .frame(height: 180)
            Text("Saving drops any formatting the clip was copied with.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Save") { onSave(text) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent).tint(Accent.deep)
                    .disabled(isEmpty)
            }
        }
        .padding(20).frame(width: 380).onAppear { focused = true }
    }
}
