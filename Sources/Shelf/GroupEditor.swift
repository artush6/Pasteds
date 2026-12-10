import SwiftUI

struct GroupEditor: View {
    let group: ClipGroup?
    var onCancel: () -> Void
    var onSave: (String, GroupColor) -> Bool
    @State private var name: String
    @State private var color: GroupColor
    @State private var hasError = false
    @FocusState private var nameFocused: Bool

    init(group: ClipGroup?, onCancel: @escaping () -> Void, onSave: @escaping (String, GroupColor) -> Bool) {
        self.group = group; self.onCancel = onCancel; self.onSave = onSave
        _name = State(initialValue: group?.name ?? "")
        _color = State(initialValue: group?.color ?? .violet)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(group == nil ? "New group" : "Edit group").font(.system(size: 16, weight: .semibold))
            TextField("Group name", text: $name).textFieldStyle(.roundedBorder).focused($nameFocused).onSubmit(save)
            HStack(spacing: 12) {
                ForEach(GroupColor.allCases, id: \.self) { option in
                    Button { color = option } label: {
                        Circle().fill(option.tint).frame(width: 24, height: 24)
                            .overlay { if option == color { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white) } }
                            .padding(3).overlay(Circle().strokeBorder(option == color ? option.tint.opacity(0.5) : .clear))
                    }.buttonStyle(.plain).accessibilityLabel(option.rawValue.capitalized)
                        .accessibilityAddTraits(option == color ? [.isSelected] : [])
                }
            }
            if hasError { Text("A group with this name already exists.").font(.caption).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button(group == nil ? "Create Group" : "Save", action: save)
                    .buttonStyle(.borderedProminent).tint(Accent.deep)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22).frame(width: 290).onAppear { nameFocused = true }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        hasError = !onSave(trimmed, color)
    }
}
