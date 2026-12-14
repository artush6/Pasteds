import AppKit
import SwiftUI
import UniformTypeIdentifiers

let clipDragType = "app.pasteds.clip-id"
private let ink = Color.primary
struct BarView: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var ui: UIState
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var updates = UpdateChecker.shared
    let actions: ShelfActions
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool
    @FocusState private var selectFocused: Bool
    @State private var editorPresented = false
    @State private var editingGroup: ClipGroup?
    @State private var pendingClips: [Clip] = []
    @State private var multiSelecting = false
    @State private var scrollPosition = ScrollPosition(idType: UUID.self)

    private var items: [Clip] {
        store.clips(in: ui.groupID).filter {
            ($0.kind == ui.filter || ui.filter == nil) && $0.matches(ui.query)
        }
    }
    private var activeGroup: ClipGroup? { store.groups.first { $0.id == ui.groupID } }
    private var selectedClips: [Clip] { ui.selectedClips(in: items) }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            navigation
            Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1)
            if items.isEmpty { emptyState } else { cards(items) }
            ShelfFooter(ui: ui, selectedClips: selectedClips, multiSelecting: multiSelecting, actions: actions)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.82 : 0.93))
        .tint(Accent.bright)
        .onChange(of: ui.query) { _, _ in ui.resetSelection(in: items) }
        .onChange(of: items.map(\.id)) { _, ids in
            ui.reconcileSelection(in: items)
        }
        .onChange(of: ui.searchFocusRequest) { _, _ in searchFocused = true }
        .onChange(of: editorPresented) { _, presented in ui.isEditingGroup = presented }
        .onChange(of: ui.isEditingGroup) { _, editing in
            if !editing { editorPresented = false }
        }
        .onChange(of: store.groups) { _, groups in
            if let id = ui.groupID, !groups.contains(where: { $0.id == id }) {
                ui.groupID = nil; ui.selection = 0
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Image(nsImage: Mark.image)
                .resizable().frame(width: 26, height: 26)
                .accessibilityHidden(true)
            Wordmark(size: 17)
            Text("\(items.count) clip\(items.count == 1 ? "" : "s")")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
            if settings.pauseCapture {
                Label("Paused", systemImage: "pause.fill").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Accent.text)
                    .padding(.horizontal, 8).frame(height: 22)
                    .background(Accent.bright.opacity(0.12), in: Capsule())
            }
            if let version = updates.availableVersion {
                Button {
                    actions.close()
                    SettingsController.shared.show()
                } label: {
                    Label("Pasteds \(version) available", systemImage: "arrow.down.circle.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Accent.text)
                        .padding(.horizontal, 8).frame(height: 22)
                        .background(Accent.bright.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain).help("Open Settings to download the new version")
            }
            Spacer(minLength: 12)
            Button {
                multiSelecting.toggle()
                if multiSelecting, selectedClips.count < 2 {
                    ui.selectedIDs.removeAll()
                    ui.hasExplicitSelection = true
                    ui.selectionAnchorID = nil
                } else if !multiSelecting {
                    ui.select(ui.selection, in: items)
                }
            } label: {
                Label(multiSelecting ? "Done" : "Select", systemImage: multiSelecting ? "checkmark.circle.fill" : "checkmark.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(multiSelecting ? Accent.text : Color.primary)
                    .padding(.horizontal, 10).frame(height: 31)
                    .background(multiSelecting ? Accent.bright.opacity(0.13) : Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                    // Keyboard focus in orange rather than the system blue.
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selectFocused ? Accent.bright.opacity(0.8) : .clear, lineWidth: 1.5))
            }
            .buttonStyle(.plain).focusEffectDisabled().focused($selectFocused).help("Select several clips to paste together. You can also ⌘-click or ⇧-click.")
            searchField
            Button(action: actions.close) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary).frame(width: 28, height: 28)
                    .background(Color.primary.opacity(0.05), in: Circle())
            }
            .buttonStyle(.plain).help("Close (Esc)").accessibilityLabel("Close Pasteds")
        }
        .padding(.horizontal, 26).frame(height: 62)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
            TextField("Search clipboard…", text: $ui.query)
                .textFieldStyle(.plain).font(.system(size: 12.5))
                .focused($searchFocused)
                .accessibilityLabel("Search clipboard")
            if !ui.query.isEmpty {
                Button { ui.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }.buttonStyle(.plain).accessibilityLabel("Clear search")
            } else {
                Text("⌘F").font(.system(size: 10, weight: .medium)).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 11).frame(width: 260, height: 31)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(searchFocused ? Accent.bright.opacity(0.7) : Color.primary.opacity(0.055)))
        .shadow(color: searchFocused ? Accent.bright.opacity(0.28) : .clear, radius: 7)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: searchFocused)
    }

    private var navigation: some View {
        HStack(spacing: 16) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    GroupTab(title: "History", symbol: "clock.arrow.circlepath", color: Accent.text,
                             selected: ui.groupID == nil) { selectGroup(nil) }
                    ForEach(store.groups) { group in
                        GroupTab(title: group.name, symbol: "circle.fill", color: group.color.tint,
                                 selected: ui.groupID == group.id,
                                 onDropClips: { ids in
                                     for id in ids {
                                         if let clip = store.clips.first(where: { $0.id == id }) { store.add(clip, to: group) }
                                     }
                                 }) { selectGroup(group.id) }
                            .contextMenu {
                                Button("Edit Group…") { openEditor(group) }
                                Divider()
                                Button("Delete Group", role: .destructive) { store.deleteGroup(group) }
                            }
                    }
                    Button { openEditor(nil) } label: {
                        Image(systemName: "plus").font(.system(size: 12, weight: .medium))
                            .frame(width: 28, height: 29).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain).help("Create a group. Drop clips here to start one with them.")
                    .accessibilityLabel("Create a group")
                    .onDrop(of: [clipDragType], isTargeted: nil) { providers in
                        ClipDrop.loadIDs(from: providers) { ids in
                            let dropped = ids.compactMap { id in store.clips.first { $0.id == id } }
                            if !dropped.isEmpty { openEditor(nil, saving: dropped) }
                        }
                    }
                    .popover(isPresented: $editorPresented, arrowEdge: .top) {
                        GroupEditor(group: editingGroup, onCancel: { editorPresented = false }) { name, color in
                            if let group = editingGroup {
                                guard !store.groups.contains(where: { $0.id != group.id && $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return false }
                                store.updateGroup(group, name: name, color: color)
                            } else {
                                guard let group = store.createGroup(name: name, color: color) else { return false }
                                pendingClips.forEach { store.add($0, to: group) }
                                selectGroup(group.id)
                            }
                            editorPresented = false
                            return true
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                typeFilters(showLabels: true)
                typeFilters(showLabels: false)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 26).padding(.bottom, 10)
    }

    private func typeFilters(showLabels: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(UIState.filters, id: \.self) { kind in
                Button {
                    ui.filter = kind; ui.resetSelection(in: items)
                } label: {
                    HStack(spacing: 5) {
                        if let kind { Image(systemName: kind.symbol).font(.system(size: 10)) }
                        if showLabels || kind == nil { Text(kind?.pluralTitle ?? "All").font(.system(size: 11, weight: .medium)) }
                    }
                    .foregroundStyle(ui.filter == kind ? Color.primary : Color.secondary)
                    .padding(.horizontal, 9).frame(height: 26)
                    .background(ui.filter == kind ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain).help(kind?.pluralTitle ?? "All types")
                .accessibilityLabel(kind?.pluralTitle ?? "All types")
                .accessibilityAddTraits(ui.filter == kind ? [.isSelected] : [])
            }
        }
    }

    private func selectGroup(_ id: UUID?) {
        ui.groupID = id; ui.resetSelection(in: items)
    }

    private func openEditor(_ group: ClipGroup?, saving clips: [Clip] = []) {
        searchFocused = false
        editingGroup = group
        pendingClips = clips
        ui.isEditingGroup = true
        editorPresented = true
    }

    private func cards(_ items: [Clip]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, clip in
                        ClipCard(clip: clip, index: index, selected: ui.isSelected(clip, index: index),
                                 imageURL: store.imageURL(for: clip), groups: store.groups(for: clip),
                                 showsSelection: multiSelecting || selectedClips.count > 1)
                            .id(clip.id)
                            .onTapGesture(count: 2) { actions.paste(contextSelection(for: clip), false) }
                            .simultaneousGesture(TapGesture().onEnded {
                                var modifiers = NSEvent.modifierFlags
                                if multiSelecting { modifiers.insert(.command) }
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
                                         onSelectAll: { ui.selectAll(in: items); multiSelecting = true },
                                         onNewGroup: { openEditor(nil, saving: $0) })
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
                                multiSelecting = true
                            }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Clipboard clips")
                .padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 12)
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
                if ui.filter != nil || !ui.query.isEmpty {
                    Button("Reset filters") { ui.filter = nil; ui.query = "" }.buttonStyle(.plain).foregroundStyle(Accent.text).padding(.top, 3)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 26)
    }
}
