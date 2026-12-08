import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let pastelClipType = "app.pastel.clip-id"
private let ink = Color.primary

/// The orange from the website: `--accent` (#c2410c) for text, `--accent-bright` (#f26b2a) for fills.
/// The app tile without its dot, for places where the "Pasteds." wordmark sits right beside it.
enum Mark {
    @MainActor static let image: NSImage = Bundle.main.image(forResource: "AppMark") ?? NSApp.applicationIconImage
}

enum Accent {
    /// Readable orange for text and icons: deep in light mode, lifted in dark mode.
    static let text = Color(nsColor: NSColor(name: "PastelAccentText") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 1.0, green: 0.56, blue: 0.33, alpha: 1)
            : NSColor(srgbRed: 0.761, green: 0.255, blue: 0.047, alpha: 1)
    })
    static let bright = Color(red: 0.949, green: 0.420, blue: 0.165)
    static let deep = Color(red: 0.761, green: 0.255, blue: 0.047)
    /// Filled controls that carry white text.
    static let fill = LinearGradient(colors: [Color(red: 0.925, green: 0.380, blue: 0.130), Color(red: 0.800, green: 0.290, blue: 0.060)],
                                     startPoint: .top, endPoint: .bottom)
}

/// "pastel." with the orange full stop, as on the website.
struct Wordmark: View {
    var size: CGFloat = 17
    var body: some View {
        Text("Pasteds\(Text(".").foregroundStyle(Accent.bright))")
            .font(.system(size: size, weight: .medium)).tracking(-size * 0.02)
            .accessibilityLabel("Pasteds")
    }
}

extension GroupColor {
    var tint: Color {
        switch self {
        case .violet: Color(red: 0.52, green: 0.49, blue: 0.59)
        case .blue: Color(red: 0.29, green: 0.56, blue: 0.90)
        case .mint: Color(red: 0.20, green: 0.65, blue: 0.52)
        case .amber: Color(red: 0.84, green: 0.58, blue: 0.20)
        case .rose: Color(red: 0.84, green: 0.38, blue: 0.52)
        }
    }
}

struct BarView: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var ui: UIState
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var updates = UpdateChecker.shared
    var onPaste: (Clip) -> Void
    var onDelete: (Clip) -> Void
    var onClose: () -> Void
    var onPasteSelection: ([Clip]) -> Void
    var onCopySelection: ([Clip]) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool
    @FocusState private var selectFocused: Bool
    @State private var editorPresented = false
    @State private var editingGroup: ClipGroup?
    @State private var pendingClips: [Clip] = []
    @State private var multiSelecting = false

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
            footer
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
                    onClose()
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
            Button(action: onClose) {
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
                    .buttonStyle(.plain).help("Create a group").accessibilityLabel("Create a group")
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
                            .onTapGesture(count: 2) { onPasteSelection(contextSelection(for: clip)) }
                            .simultaneousGesture(TapGesture().onEnded {
                                var modifiers = NSEvent.modifierFlags
                                if multiSelecting { modifiers.insert(.command) }
                                ui.select(index, in: items, modifiers: modifiers)
                                ui.pasteError = nil
                                searchFocused = false
                            })
                            .onDrag {
                                let ids = contextSelection(for: clip).map(\.id)
                                let data = (try? JSONEncoder().encode(ids)) ?? Data()
                                return NSItemProvider(item: data as NSData, typeIdentifier: pastelClipType)
                            }
                            .contextMenu { clipMenu(clip) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(clip.kind.title), \(clip.appName ?? "Unknown app"), \(String((clip.text ?? clip.paths?.first ?? "Image").prefix(180)))")
                            .accessibilityIdentifier("clip-\(clip.id.uuidString)")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAddTraits(ui.isSelected(clip, index: index) ? [.isSelected] : [])
                            .accessibilityRespondsToUserInteraction(true)
                            .accessibilityAction { onPaste(clip) }
                            .accessibilityAction(named: "Paste") { onPaste(clip) }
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
            .onChange(of: ui.selection) { _, index in
                guard items.indices.contains(index) else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { proxy.scrollTo(items[index].id, anchor: .center) }
            }
            .onChange(of: items.map(\.id)) { _, _ in
                if let first = items.first { proxy.scrollTo(first.id, anchor: .leading) }
            }
        }
    }

    private func contextSelection(for clip: Clip) -> [Clip] {
        selectedClips.contains(where: { $0.id == clip.id }) ? selectedClips : [clip]
    }

    @ViewBuilder private func clipMenu(_ clip: Clip) -> some View {
        let selection = contextSelection(for: clip)
        Button(selection.count > 1 ? "Paste \(selection.count) Clips" : "Paste", systemImage: "arrow.turn.down.left") { onPasteSelection(selection) }
        Button(selection.count > 1 ? "Copy \(selection.count) Clips" : "Copy", systemImage: "doc.on.doc") { onCopySelection(selection) }
        Button("Select All") { ui.selectAll(in: items); multiSelecting = true }
        Divider()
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
            Button("New Group…") { openEditor(nil, saving: selection) }
        }
        if let group = activeGroup {
            Button("Remove from \(group.name)") { selection.forEach { store.remove($0, from: group) } }
        }
        Divider()
        Button(selection.count > 1 ? "Delete \(selection.count) Clips Everywhere" : "Delete Everywhere", role: .destructive) { selection.forEach(onDelete) }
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

    private var footer: some View {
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
                Button("Copy") { onCopySelection(selectedClips) }.buttonStyle(.borderless)
                Button {
                    onPasteSelection(selectedClips)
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
                }.buttonStyle(.plain).disabled(selectedClips.isEmpty)
            } else {
                KeyHint(keys: "↩", label: "Paste")
                KeyHint(keys: "⇧↩", label: "Copy")
                KeyHint(keys: "esc", label: "Close")
            }
        }
        .padding(.horizontal, 26).frame(height: 46)
    }
}

private struct GroupTab: View {
    let title: String
    let symbol: String
    let color: Color
    let selected: Bool
    var onDropClips: (([UUID]) -> Void)?
    let action: () -> Void
    @State private var targeted = false
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: symbol == "circle.fill" ? 6 : 12, weight: .medium)).foregroundStyle(color)
                Text(title).font(.system(size: 12, weight: selected ? .semibold : .medium)).lineLimit(1)
            }
            .padding(.horizontal, 11).frame(height: 29)
            .foregroundStyle(selected ? .primary : .secondary)
            .background((selected || targeted) ? Color.primary.opacity(0.07) : Color.primary.opacity(hovering ? 0.035 : 0), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(targeted ? color : .clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .onDrop(of: [pastelClipType], isTargeted: $targeted) { providers in
            guard let callback = onDropClips, let provider = providers.first else { return false }
            _ = provider.loadDataRepresentation(forTypeIdentifier: pastelClipType) { data, _ in
                guard let data else { return }
                if let ids = try? JSONDecoder().decode([UUID].self, from: data) {
                    DispatchQueue.main.async { callback(ids) }
                } else if let string = String(data: data, encoding: .utf8), let id = UUID(uuidString: string) {
                    DispatchQueue.main.async { callback([id]) }
                }
            }
            return true
        }
    }
}

private struct GroupEditor: View {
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

private struct KeyHint: View {
    let keys: String
    let label: String
    var body: some View {
        HStack(spacing: 5) {
            Text(keys).font(.system(size: 10, weight: .medium))
                .padding(.horizontal, 4).frame(minHeight: 17)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 4))
            Text(label).font(.system(size: 10.5))
        }.foregroundStyle(.secondary)
    }
}

private struct ClipCard: View {
    let clip: Clip
    let index: Int
    let selected: Bool
    let imageURL: URL?
    let groups: [ClipGroup]
    let showsSelection: Bool
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    var body: some View {
        let meta = AppMeta.shared.info(for: clip.bundleID)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if showsSelection {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13)).foregroundStyle(selected ? Accent.bright : Color.secondary.opacity(0.6))
                }
                if let icon = meta.icon {
                    Image(nsImage: icon).resizable().frame(width: 17, height: 17)
                } else {
                    Image(systemName: clip.kind.symbol).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Text(clip.appName ?? clip.kind.title).font(.system(size: 11, weight: .medium)).lineLimit(1)
                Spacer(minLength: 4)
                Text(clip.date, style: .relative).font(.system(size: 10)).foregroundStyle(.tertiary).lineLimit(1)
            }
            .padding(.horizontal, 14).frame(height: 39)
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clipped()
            HStack(spacing: 5) {
                if !groups.isEmpty {
                    Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(groups[0].color.tint)
                }
                Text(footerText).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                if index < 9 {
                    HStack(spacing: 5) {
                        Text("⌘")
                        Text("\(index + 1)")
                    }
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(selected ? Color.white : Color.secondary)
                        .padding(.horizontal, 9).frame(minWidth: 45, minHeight: 26)
                        .background {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(selected ? AnyShapeStyle(Accent.fill) : AnyShapeStyle(Color.primary.opacity(0.045)))
                                // A key that sits slightly proud, like the ⇧⌘V keys on the website.
                                .shadow(color: selected ? Accent.deep.opacity(0.9) : .clear, radius: 0, y: 2)
                        }
                }
            }
            .padding(.horizontal, 17).frame(height: 44)
        }
        .frame(width: 260, height: 244)
        .background(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.83 : 0.96))
        .clipShape(shape)
        .overlay(shape.strokeBorder(selected ? Accent.bright : Color.primary.opacity(hovering ? 0.16 : 0.075), lineWidth: selected ? 1.5 : 1))
        .shadow(color: selected ? Accent.bright.opacity(colorScheme == .dark ? 0.42 : 0.3) : .clear, radius: 12)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: selected)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: hovering)
        .contentShape(shape).onHover { hovering = $0 }
    }

    @ViewBuilder private var content: some View {
        switch clip.kind {
        case .text:
            Text(String((clip.text ?? "").prefix(800)))
                .font(.system(size: 13)).lineSpacing(3).lineLimit(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(14)
        case .link:
            let url = URL(string: clip.text ?? "")
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "arrow.up.right").font(.system(size: 19, weight: .light)).foregroundStyle(Accent.text)
                Text(url?.host(percentEncoded: false)?.replacingOccurrences(of: "www.", with: "") ?? "Link")
                    .font(.system(size: 16, weight: .semibold)).lineLimit(1)
                Text(clip.text ?? "").font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(3)
            }.padding(16)
        case .image:
            if let imageURL, let image = ThumbnailCache.shared.image(at: imageURL) {
                GeometryReader { geo in
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                }
            } else {
                Image(systemName: "photo").font(.system(size: 30, weight: .ultraLight)).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .file:
            VStack(spacing: 9) {
                if let first = clip.paths?.first {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: first)).resizable().frame(width: 64, height: 64)
                    Text(URL(fileURLWithPath: first).lastPathComponent).font(.system(size: 12, weight: .medium)).lineLimit(2).multilineTextAlignment(.center)
                }
            }.padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var footerText: String {
        switch clip.kind {
        case .text: "\((clip.text?.count ?? 0).formatted()) characters"
        case .link: "Link"
        case .image: clip.imageWidth.flatMap { w in clip.imageHeight.map { "\(w) × \($0)" } } ?? "Image"
        case .file: "\(clip.paths?.count ?? 0) file\((clip.paths?.count ?? 0) == 1 ? "" : "s")"
        }
    }
}
