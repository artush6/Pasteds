import SwiftUI

/// History and the groups that fit, in the user's own order. The rest are behind "N more".
struct GroupBar: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var ui: UIState
    /// The width the whole bar may take.
    let room: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drag: Drag?
    @State private var overMore = false

    private static let spacing: CGFloat = 3
    private static let moreWidth: CGFloat = 84
    private static let addWidth: CGFloat = 28

    /// A tab being moved: where it started, where it would land, and how far it has gone.
    private struct Drag {
        let id: UUID
        let from: Int
        var to: Int
        var distance: CGFloat
    }

    private var widths: [CGFloat] { store.groups.map { GroupTab.width(title: $0.name, symbol: "circle.fill") } }

    private var fit: GroupBarFit {
        let fixed = GroupTab.width(title: "History", symbol: "clock") + Self.addWidth + Self.spacing
        return GroupBarFit(widths: widths, active: store.groups.firstIndex { $0.id == ui.groupID },
                           room: room - fixed, more: Self.moreWidth, spacing: Self.spacing)
    }

    var body: some View {
        let fit = fit
        HStack(spacing: Self.spacing) {
            GroupTab(title: "History", symbol: "clock.arrow.circlepath", color: Accent.text,
                     selected: ui.groupID == nil) { ui.open(nil, in: store) }
            ForEach(fit.visible.map { store.groups[$0] }) { group in tab(group, fit: fit) }
            if fit.count < store.groups.count { moreButton(hidden: store.groups.count - fit.count, onBar: fit.count) }
            addButton
        }
        .fixedSize()
        // The list hangs from "N more", which goes away once every group fits.
        .onChange(of: fit.count < store.groups.count) { _, overflows in if !overflows { ui.isListingGroups = false } }
    }

    // MARK: Tabs

    private func tab(_ group: ClipGroup, fit: GroupBarFit) -> some View {
        let index = store.groups.firstIndex(of: group) ?? 0
        return GroupTab(title: group.name, symbol: "circle.fill", color: group.color.tint,
                        selected: ui.groupID == group.id,
                        onDropClips: { store.add(ids: $0, to: group) }) { ui.open(group.id, in: store) }
            .help(group.name)
            .contextMenu {
                Button("Edit Group…") { ui.editGroup(group) }
                Button("Move Left") { store.moveGroup(group, to: index - 1) }.disabled(index == 0)
                Button("Move Right") { store.moveGroup(group, to: index + 1) }.disabled(index == store.groups.count - 1)
                Divider()
                Button("Delete Group", role: .destructive) { store.deleteGroup(group) }
            }
            .offset(x: offset(of: group.id, at: index))
            .zIndex(drag?.id == group.id ? 1 : 0)
            // High priority, so letting go after a move doesn't also open the group.
            .highPriorityGesture(reorder(group, at: index, fit: fit), isEnabled: index < fit.count)
    }

    private func reorder(_ group: ClipGroup, at index: Int, fit: GroupBarFit) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                let moved = Drag(id: group.id, from: index, to: target(from: index, distance: value.translation.width, fit: fit),
                                 distance: value.translation.width)
                if moved.to != (drag?.to ?? index) {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { drag = moved }
                } else { drag = moved }
            }
            .onEnded { _ in
                let to = drag?.to ?? index
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                    drag = nil
                    store.moveGroup(group, to: to)
                }
            }
    }

    /// The place a dragged tab would take: past every neighbour it has covered by half.
    private func target(from index: Int, distance: CGFloat, fit: GroupBarFit) -> Int {
        let widths = widths
        let others = fit.visible.filter { $0 != index && $0 < fit.count }
        let start = widths.prefix(index).reduce(0) { $0 + $1 + Self.spacing }
        var x: CGFloat = 0
        return others.reduce(0) { passed, other in
            defer { x += widths[other] + Self.spacing }
            return x + widths[other] / 2 < start + distance ? passed + 1 : passed
        }
    }

    /// The dragged tab follows the pointer; the ones it has passed step into its place.
    private func offset(of id: UUID, at index: Int) -> CGFloat {
        guard let drag, drag.from < store.groups.count else { return 0 }
        if id == drag.id { return drag.distance }
        let step = widths[drag.from] + Self.spacing
        if index > drag.from, index <= drag.to { return -step }
        if index < drag.from, index >= drag.to { return step }
        return 0
    }

    // MARK: More and new

    private func moreButton(hidden: Int, onBar: Int) -> some View {
        let open = ui.isListingGroups
        let shape = RoundedRectangle(cornerRadius: ShelfMetrics.controlRadius, style: .continuous)
        return Button { ui.isListingGroups.toggle() } label: {
            HStack(spacing: 5) {
                Text("\(hidden) more").font(.system(size: 12, weight: .medium))
                Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(open ? .primary : .secondary).padding(.horizontal, 10).frame(height: 29)
            .background(Color.primary.opacity(open ? 0.1 : 0), in: shape).contentShape(shape)
        }
        .buttonStyle(.plain).focusable(false).help("Show and arrange every group")
        .accessibilityLabel("\(hidden) more groups")
        // Holding a dragged clip here opens the list, so it can be dropped on a hidden group.
        .onDrop(of: [clipDragType], isTargeted: $overMore) { _ in false }
        .onChange(of: overMore) { _, over in if over { ui.isListingGroups = true } }
        .popover(isPresented: $ui.isListingGroups, arrowEdge: .top) { GroupList(store: store, ui: ui, onBar: onBar) }
    }

    private var addButton: some View {
        Button { ui.editGroup(nil) } label: {
            Image(systemName: "plus").font(.system(size: 12, weight: .medium))
                .frame(width: Self.addWidth, height: 29).foregroundStyle(.secondary).contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false).help("Create a group. Drop clips here to start one with them.")
        .accessibilityLabel("Create a group")
        .onDrop(of: [clipDragType], isTargeted: nil) { providers in
            ClipDrop.loadIDs(from: providers) { ids in
                let dropped = ids.compactMap { id in store.clips.first { $0.id == id } }
                if !dropped.isEmpty { ui.editGroup(nil, saving: dropped) }
            }
        }
        .popover(isPresented: $ui.isEditingGroup, arrowEdge: .top) {
            GroupEditor(group: ui.editedGroup, onCancel: { ui.isEditingGroup = false }, onSave: save)
        }
    }

    /// Returns false when another group already has the name.
    private func save(name: String, color: GroupColor) -> Bool {
        if let group = ui.editedGroup {
            guard !store.groups.contains(where: { $0.id != group.id && $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return false }
            store.updateGroup(group, name: name, color: color)
        } else {
            guard let group = store.createGroup(name: name, color: color) else { return false }
            store.add(ids: ui.clipsForNewGroup.map(\.id), to: group)
            ui.open(group.id, in: store)
        }
        ui.isEditingGroup = false
        return true
    }
}
