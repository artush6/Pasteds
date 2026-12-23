import AppKit
import SwiftUI
import UniformTypeIdentifiers

let clipDragType = "app.pasteds.clip-id"

/// What is drawn in the shelf's window: the header, the clips, and the footer when it's needed.
struct BarView: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var ui: UIState
    let actions: ShelfActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool
    @State private var scrollPosition = ScrollPosition(idType: UUID.self)

    private var items: [Clip] { ui.visibleClips(in: store) }
    private var activeGroup: ClipGroup? { store.groups.first { $0.id == ui.groupID } }
    private var selectedClips: [Clip] { ui.selectedClips(in: items) }

    /// The footer is there only while there's something to say or several clips to paste.
    private var needsFooter: Bool { ui.isPickingSeveral(in: items) || ui.pasteError != nil }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShelfMetrics.cornerRadius, style: .continuous)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                ShelfHeader(store: store, ui: ui, items: items, searchFocused: $searchFocused, actions: actions)
                if items.isEmpty { emptyState } else { cards(items) }
            }
            .frame(height: ShelfMetrics.height)
            // Always laid out below the clips; the window grows to uncover it.
            ShelfFooter(ui: ui, selectedClips: selectedClips, actions: actions)
                .allowsHitTesting(needsFooter).accessibilityHidden(!needsFooter)
        }
        // The zero minimums keep this the window's size. Without them the taller content would
        // stretch it, and the window would centre that and cut off the top of the header.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.13)))
        .tint(Accent.bright)
        .onChange(of: needsFooter) { _, needed in ui.showsFooter = needed }
        .onChange(of: ui.query) { _, _ in ui.resetSelection(in: items) }
        .onChange(of: ui.kinds) { _, _ in ui.resetSelection(in: items) }
        .onChange(of: items.map(\.id)) { _, _ in ui.reconcileSelection(in: items) }
        // The field is only created when search opens, so it can take the keyboard a moment later.
        .onChange(of: ui.searchFocusRequest) { _, _ in DispatchQueue.main.async { focusSearch() } }
        .onChange(of: searchFocused) { _, focused in
            if !focused, ui.query.isEmpty { ui.isSearchOpen = false }
        }
        .onChange(of: ui.isEditingGroup) { _, editing in
            if editing { searchFocused = false }
        }
        .onChange(of: store.groups) { _, groups in
            if let id = ui.groupID, !groups.contains(where: { $0.id == id }) {
                ui.groupID = nil; ui.selection = 0
            }
        }
    }

    private func focusSearch() {
        searchFocused = true
        guard ui.searchContinuesTyping else { return }
        // macOS selects a field's text when it gets the keyboard. This shows the cursor after it instead;
        // PanelController makes sure of it when the next key arrives, however soon that is.
        DispatchQueue.main.async {
            (NSApp.keyWindow?.firstResponder as? NSTextView)?.moveToEndOfDocument(nil)
        }
    }

    private func cards(_ items: [Clip]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, clip in
                        ClipCard(clip: clip, index: index, selected: ui.isSelected(clip, index: index),
                                 imageURL: store.imageURL(for: clip), groups: store.groups(for: clip),
                                 showsSelection: ui.isPickingSeveral(in: items))
                            .id(clip.id)
                            .onTapGesture(count: 2) { actions.paste(contextSelection(for: clip), false) }
                            .simultaneousGesture(TapGesture().onEnded {
                                var modifiers = NSEvent.modifierFlags
                                if ui.isMultiSelecting { modifiers.insert(.command) }
                                ui.select(index, in: items, modifiers: modifiers)
                                ui.pasteError = nil
                                searchFocused = false
                            })
                            .onDrag { actions.drag(contextSelection(for: clip)) }
                            .popover(isPresented: editorBinding(for: clip), arrowEdge: .top) {
                                ClipEditor(text: clip.text ?? "", onCancel: { ui.editingClipID = nil }) { text in
                                    store.updateText(of: clip, to: text)
                                    ui.editingClipID = nil
                                }
                            }
                            .contextMenu {
                                ClipMenu(clip: clip, selection: contextSelection(for: clip), store: store,
                                         activeGroup: activeGroup, actions: actions,
                                         onSelectAll: { ui.selectAll(in: items); ui.isMultiSelecting = true },
                                         onNewGroup: { ui.editGroup(nil, saving: $0) })
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(clip.kind.title), \(clip.appName ?? "Unknown app"), \(String((clip.text ?? clip.paths?.first ?? "Image").prefix(180)))")
                            .accessibilityIdentifier("clip-\(clip.id.uuidString)")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAddTraits(ui.isSelected(clip, index: index) ? [.isSelected] : [])
                            .accessibilityRespondsToUserInteraction(true)
                            .accessibilityAction { actions.paste([clip], false) }
                            .accessibilityAction(named: "Paste") { actions.paste([clip], false) }
                            .accessibilityAction(named: "Add to selection") {
                                ui.select(index, in: items, modifiers: .command)
                                ui.isMultiSelecting = true
                            }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Clipboard clips")
                .padding(.horizontal, ShelfMetrics.padding).padding(.top, ShelfMetrics.headerGap).padding(.bottom, ShelfMetrics.padding)
            }
            .scrollPosition($scrollPosition)
            .onChange(of: ui.selection) { _, index in
                guard items.indices.contains(index) else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { proxy.scrollTo(items[index].id, anchor: .center) }
            }
            // Back to the very start, margin included. Anchoring the first card to the
            // leading edge instead would hide the row's left padding.
            .onChange(of: items.map(\.id)) { _, _ in scrollPosition.scrollTo(edge: .leading) }
            .onChange(of: ui.scrollToStartRequest) { _, _ in scrollPosition.scrollTo(edge: .leading) }
        }
    }

    private func editorBinding(for clip: Clip) -> Binding<Bool> {
        Binding(get: { ui.editingClipID == clip.id },
                set: { if !$0, ui.editingClipID == clip.id { ui.editingClipID = nil } })
    }

    private func contextSelection(for clip: Clip) -> [Clip] {
        selectedClips.contains(where: { $0.id == clip.id }) ? selectedClips : [clip]
    }

    private var emptyState: some View {
        HStack(spacing: 20) {
            Image(systemName: !ui.query.isEmpty ? "magnifyingglass" : activeGroup != nil ? "folder" : "square.on.square")
                .font(.system(size: 28, weight: .ultraLight)).foregroundStyle(.tertiary)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 7) {
                Text(!ui.query.isEmpty ? "No matching clips" : activeGroup != nil ? "A place for your go-to clips" : "Your clipboard starts here")
                    .font(.system(size: 17, weight: .semibold))
                Text(!ui.query.isEmpty ? "Try another search or choose a different type." : activeGroup != nil ? "Drag a clip onto this group, or right-click a clip to save it here." : "Copy text, a link, an image, or a file. It will be waiting here.")
                    .font(.system(size: 12.5)).foregroundStyle(.secondary)
                if !ui.kinds.isEmpty || !ui.query.isEmpty {
                    Button("Reset filters") { ui.kinds = []; ui.closeSearch() }.buttonStyle(.plain).foregroundStyle(Accent.text).padding(.top, 3)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, ShelfMetrics.padding)
    }
}
