import SwiftUI

/// The right-click menu of a clip, or of the selection it belongs to.
struct ClipMenu: View {
    let clip: Clip
    /// The clips the menu acts on: the whole selection when the clip is part of it.
    let selection: [Clip]
    @ObservedObject var store: ClipStore
    let activeGroup: ClipGroup?
    let actions: ShelfActions
    var onSelectAll: () -> Void
    var onNewGroup: ([Clip]) -> Void

    private var count: Int { selection.count }
    private var hasText: Bool { selection.contains { $0.kind == .text || $0.kind == .link } }

    private var textClips: [Clip] { selection.filter { $0.kind == .text || $0.kind == .link } }

    /// Transforms that would change at least one selected text clip.
    private var availableTransforms: [TextTransform] {
        TextTransform.allCases.filter { transform in
            textClips.contains { transform.apply($0.text ?? "") != nil }
        }
    }

    private func apply(_ transform: TextTransform) {
        for clip in textClips {
            if let result = transform.apply(clip.text ?? "") { store.updateText(of: clip, to: result) }
        }
    }

    var body: some View {
        Button(count > 1 ? "Paste \(count) Clips" : "Paste", systemImage: "arrow.turn.down.left") { actions.paste(selection, false) }
        if count > 1 {
            Button("Paste One by One", systemImage: "square.stack.3d.down.right") { actions.pasteOneByOne(selection) }
        }
        if hasText {
            Button("Paste as Plain Text", systemImage: "textformat") { actions.paste(selection, true) }
        }
        Button(count > 1 ? "Copy \(count) Clips" : "Copy", systemImage: "doc.on.doc") { actions.copy(selection, false) }
        Button("Quick Look", systemImage: "eye") { actions.preview(clip) }
        if count == 1, let found = clip.recognizedText, !found.isEmpty {
            Button("Copy Text from Image", systemImage: "text.viewfinder") { actions.copyText(found) }
        }
        Button("Select All", action: onSelectAll)
        Divider()
        if count == 1, clip.kind == .text || clip.kind == .link {
            Button("Edit Text…", systemImage: "pencil") { actions.edit(clip) }
        }
        let transforms = availableTransforms
        if !transforms.isEmpty {
            Menu("Transform", systemImage: "wand.and.stars") {
                ForEach(transforms) { transform in
                    Button(transform.title) { apply(transform) }
                }
            }
        }
        Menu("Save to Group", systemImage: "folder.badge.plus") {
            ForEach(store.groups) { group in
                let saved = selection.allSatisfy { group.clipIDs.contains($0.id) }
                Button {
                    for item in selection {
                        saved ? store.remove(item, from: group) : store.add(item, to: group)
                    }
                } label: {
                    Label(group.name, systemImage: saved ? "checkmark.circle.fill" : "circle")
                }
            }
            if !store.groups.isEmpty { Divider() }
            Button("New Group…") { onNewGroup(selection) }
        }
        if let group = activeGroup {
            Button("Remove from \(group.name)") { selection.forEach { store.remove($0, from: group) } }
        }
        if let bundleID = clip.bundleID, let app = clip.appName {
            Button("Never Save from \(app)", systemImage: "eye.slash") { AppSettings.shared.ignore(bundleID: bundleID) }
        }
        Divider()
        Button(count > 1 ? "Delete \(count) Clips Everywhere" : "Delete Everywhere", role: .destructive) {
            actions.delete(selection)
        }
    }
}
