import AppKit
import Combine

@MainActor
final class UIState: ObservableObject {
    @Published var query = ""
    @Published var selection = 0
    /// The content types shown. Empty means all of them.
    @Published var kinds: Set<ClipKind> = []
    @Published var groupID: UUID?
    /// The group editor is open, for `editedGroup` or for a new group holding `clipsForNewGroup`.
    @Published var isEditingGroup = false
    private(set) var editedGroup: ClipGroup?
    private(set) var clipsForNewGroup: [Clip] = []
    /// The clip whose text is open in the editor.
    @Published var editingClipID: UUID?
    @Published var isPreviewing = false
    /// The search icon has opened into the search field.
    @Published var isSearchOpen = false
    /// Changed to put the keyboard in the search field, including when it is already open.
    @Published var searchFocusRequest = UUID()
    /// Typing opened the search and the field hasn't had a key yet, so the next letter must
    /// follow the last one. Cleared by the first key or click that reaches the field.
    var searchContinuesTyping = false
    /// The type selector and the full group list, the header's two popovers.
    @Published var isChoosingKinds = false
    @Published var isListingGroups = false
    /// Select mode: plain clicks add clips to the selection.
    @Published var isMultiSelecting = false
    /// Set by the shelf's view; the window grows by the footer's height while it is true.
    @Published var showsFooter = false
    /// Changed each time the shelf opens, so the clip row starts at its beginning.
    @Published var scrollToStartRequest = UUID()
    @Published var selectedIDs: Set<UUID> = []
    @Published var hasExplicitSelection = false
    @Published var selectionAnchorID: UUID?
    @Published var pasteError: String?

    /// A popover is open: its fields get every key, and clicking it must not close the shelf.
    var hasOpenPopover: Bool { isEditingGroup || editingClipID != nil || isChoosingKinds || isListingGroups }

    func closePopovers() {
        isEditingGroup = false
        editingClipID = nil
        isChoosingKinds = false
        isListingGroups = false
    }

    // MARK: Groups

    /// Opens a group, or all history with nil.
    func open(_ group: UUID?, in store: ClipStore) {
        groupID = group
        resetSelection(in: visibleClips(in: store))
    }

    func editGroup(_ group: ClipGroup?, saving clips: [Clip] = []) {
        editedGroup = group
        clipsForNewGroup = clips
        isEditingGroup = true
    }

    // MARK: Search and types

    func openSearch(continuingTyping: Bool = false) {
        searchContinuesTyping = continuingTyping
        isSearchOpen = true
        searchFocusRequest = UUID()
    }

    func closeSearch() {
        query = ""
        isSearchOpen = false
        searchContinuesTyping = false
    }

    /// The clips on the shelf: the open group or all history, narrowed by type and search.
    func visibleClips(in store: ClipStore) -> [Clip] {
        store.clips(in: groupID).filter { (kinds.isEmpty || kinds.contains($0.kind)) && $0.matches(query) }
    }

    /// Ticks or unticks one type. Every type ticked is the same as no filter.
    func toggleKind(_ kind: ClipKind) {
        if kinds.remove(kind) == nil { kinds.insert(kind) }
        if kinds.count == ClipKind.allCases.count { kinds = [] }
    }

    /// Steps through all, text, links, images, files. Several ticked types count as "all".
    func cycleKind(backwards: Bool) {
        let stops: [Set<ClipKind>] = [[]] + ClipKind.allCases.map { [$0] }
        let index = stops.firstIndex(of: kinds) ?? 0
        kinds = stops[(index + (backwards ? stops.count - 1 : 1)) % stops.count]
    }

    // MARK: Selection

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

    /// More than one clip is, or can be, picked with plain clicks.
    func isPickingSeveral(in items: [Clip]) -> Bool {
        isMultiSelecting || selectedClips(in: items).count > 1
    }

    /// Turns Select on with nothing picked yet, or goes back to one selected clip.
    func toggleMultiSelect(in items: [Clip]) {
        guard !isPickingSeveral(in: items) else {
            endMultiSelect(in: items)
            return
        }
        isMultiSelecting = true
        selectedIDs.removeAll()
        hasExplicitSelection = true
        selectionAnchorID = nil
    }

    func endMultiSelect(in items: [Clip]) {
        isMultiSelecting = false
        hasExplicitSelection = false
        select(selection, in: items)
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
}
