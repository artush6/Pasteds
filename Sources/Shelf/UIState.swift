import AppKit
import Combine

@MainActor
final class UIState: ObservableObject {
    @Published var query = ""
    @Published var selection = 0
    @Published var filter: ClipKind?
    @Published var groupID: UUID?
    @Published var isEditingGroup = false
    /// The clip whose text is open in the editor.
    @Published var editingClipID: UUID?
    @Published var isPreviewing = false
    @Published var searchFocusRequest = UUID()
    /// Changed each time the shelf opens, so the clip row starts at its beginning.
    @Published var scrollToStartRequest = UUID()
    @Published var selectedIDs: Set<UUID> = []
    @Published var hasExplicitSelection = false
    @Published var selectionAnchorID: UUID?
    @Published var pasteError: String?

    /// A popover editor is open: its fields get every key, and clicking it must not close the shelf.
    var isEditing: Bool { isEditingGroup || editingClipID != nil }

    /// Visible order is also the order in which clips are combined on the clipboard.
    func selectedClips(in items: [Clip]) -> [Clip] {
        if hasExplicitSelection { return items.filter { selectedIDs.contains($0.id) } }
        return items.indices.contains(selection) ? [items[selection]] : []
    }

    func isSelected(_ clip: Clip, index: Int) -> Bool {
        hasExplicitSelection ? selectedIDs.contains(clip.id) : index == selection
    }

    func select(_ index: Int, in items: [Clip], modifiers: NSEvent.ModifierFlags = []) {
        guard items.indices.contains(index) else { return }
        if modifiers.contains(.shift) {
            let anchor = selectionAnchorID.flatMap { id in items.firstIndex { $0.id == id } }
                ?? min(max(selection, 0), items.count - 1)
            if selectionAnchorID == nil { selectionAnchorID = items[anchor].id }
            let range = Set(items[min(anchor, index)...max(anchor, index)].map(\.id))
            selectedIDs = modifiers.contains(.command) ? selectedIDs.union(range) : range
        } else if modifiers.contains(.command) {
            var ids = Set(selectedClips(in: items).map(\.id))
            if !ids.insert(items[index].id).inserted { ids.remove(items[index].id) }
            selectedIDs = ids
            selectionAnchorID = items[index].id
        } else {
            selectedIDs = [items[index].id]
            selectionAnchorID = items[index].id
        }
        hasExplicitSelection = true
        selection = index
    }

    func selectAll(in items: [Clip]) {
        selectedIDs = Set(items.map(\.id))
        hasExplicitSelection = true
        if let first = items.first { selectionAnchorID = first.id }
        selection = min(selection, max(0, items.count - 1))
    }

    func resetSelection(in items: [Clip]) {
        selection = 0
        selectedIDs.removeAll()
        hasExplicitSelection = false
        selectionAnchorID = items.first?.id
        pasteError = nil
    }

    func reconcileSelection(in items: [Clip]) {
        let visibleIDs = Set(items.map(\.id))
        let previouslyHadItems = !selectedIDs.isEmpty
        selectedIDs.formIntersection(visibleIDs)
        if previouslyHadItems && selectedIDs.isEmpty { hasExplicitSelection = false }
        selection = min(max(selection, 0), max(0, items.count - 1))
        if let selectionAnchorID, !visibleIDs.contains(selectionAnchorID) {
            self.selectionAnchorID = items.indices.contains(selection) ? items[selection].id : nil
        }
    }

    static let filters: [ClipKind?] = [nil, .text, .link, .image, .file]
}
