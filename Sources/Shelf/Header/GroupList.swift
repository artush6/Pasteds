import SwiftUI

/// Every group in the user's own order, for when they don't all fit on the bar.
/// Dragging a row changes the order; the first rows are the ones on the bar.
struct GroupList: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var ui: UIState
    let onBar: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var search = ""
    @State private var drag: (from: Int, to: Int, distance: CGFloat)?
    @FocusState private var searchFocused: Bool

    private static let rowHeight: CGFloat = 28
    private static let labelHeight: CGFloat = 22
    private static let sectionGap: CGFloat = 8

    private var matches: [ClipGroup] {
        store.groups.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            searchField.padding(.bottom, 8)
            ScrollView { rows }
                .scrollBounceBehavior(.basedOnSize)
                // A long list ends mid-row, which shows that it scrolls.
                .frame(height: min(contentHeight, 434))
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.vertical, 7)
            Button { edit(nil) } label: {
                HStack(spacing: 9) {
                    Image(systemName: "plus").font(.system(size: 11, weight: .semibold)).frame(width: 9)
                    Text("New group").font(.system(size: 12.5, weight: .medium))
                    Spacer()
                }
                .padding(.horizontal, 10).frame(height: Self.rowHeight).foregroundStyle(Accent.text).contentShape(Rectangle())
            }
            .buttonStyle(.plain).focusable(false)
        }
        .padding(9).frame(width: 250)
        .presentationBackground(Color(nsColor: .windowBackgroundColor))
        .onAppear { searchFocused = true }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
            TextField("Find a group", text: $search)
                .textFieldStyle(.plain).font(.system(size: 12.5)).focused($searchFocused)
                .onSubmit { if !search.isEmpty, let first = matches.first { open(first) } }
        }
        .padding(.horizontal, 10).frame(height: 31)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: ShelfMetrics.controlRadius))
    }

    // MARK: Rows

    /// Rows are placed by hand so one can follow the pointer while the others make room.
    @ViewBuilder private var rows: some View {
        if search.isEmpty {
            ZStack(alignment: .topLeading) {
                if onBar > 0 { label("On the bar") }
                label("More").offset(y: y(of: onBar) - Self.labelHeight)
                ForEach(Array(store.groups.enumerated()), id: \.element.id) { index, group in
                    row(group, at: index)
                        .offset(y: position(of: index))
                        .zIndex(drag?.from == index ? 1 : 0)
                        .gesture(reorder(group, at: index))
                }
            }
            .frame(maxWidth: .infinity, minHeight: contentHeight, alignment: .topLeading)
        } else if matches.isEmpty {
            Text("No group with that name").font(.system(size: 12)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: contentHeight)
        } else {
            VStack(spacing: 0) { ForEach(matches) { row($0, at: nil) } }
        }
    }

    private var contentHeight: CGFloat {
        search.isEmpty ? y(of: store.groups.count - 1) + Self.rowHeight : CGFloat(max(matches.count, 1)) * Self.rowHeight
    }

    private func label(_ title: String) -> some View {
        Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .padding(.horizontal, 10).frame(height: Self.labelHeight)
    }

    private func row(_ group: ClipGroup, at index: Int?) -> some View {
        GroupRow(group: group, count: store.groupCount(group), selected: ui.groupID == group.id,
                 lifted: index != nil && drag?.from == index, canMove: index != nil,
                 onDropClips: { store.add(ids: $0, to: group) }) { open(group) }
            .contextMenu {
                Button("Edit Group…") { edit(group) }
                if let index {
                    Button("Move to Front") { store.moveGroup(group, to: 0) }.disabled(index == 0)
                    Button("Move Up") { store.moveGroup(group, to: index - 1) }.disabled(index == 0)
                    Button("Move Down") { store.moveGroup(group, to: index + 1) }.disabled(index == store.groups.count - 1)
                }
                Divider()
                Button("Delete Group", role: .destructive) { store.deleteGroup(group) }
            }
    }

    private func open(_ group: ClipGroup) {
        ui.open(group.id, in: store)
        ui.isListingGroups = false
    }

    /// The editor hangs from the + button, so this list has to close first.
    private func edit(_ group: ClipGroup?) {
        ui.isListingGroups = false
        DispatchQueue.main.async { ui.editGroup(group) }
    }

    // MARK: Reordering

    /// Where a place in the order sits, below the section labels.
    private func y(of index: Int) -> CGFloat {
        let label = onBar > 0 ? Self.labelHeight : 0
        let more = index >= onBar ? Self.labelHeight + (onBar > 0 ? Self.sectionGap : 0) : 0
        return label + more + CGFloat(index) * Self.rowHeight
    }

    private func position(of index: Int) -> CGFloat {
        guard let drag else { return y(of: index) }
        if index == drag.from { return y(of: index) + drag.distance }
        if index > drag.from, index <= drag.to { return y(of: index - 1) }
        if index < drag.from, index >= drag.to { return y(of: index + 1) }
        return y(of: index)
    }

    private func reorder(_ group: ClipGroup, at index: Int) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                let top = y(of: index) + value.translation.height
                let to = store.groups.indices.min { abs(y(of: $0) - top) < abs(y(of: $1) - top) } ?? index
                let moved = (from: index, to: to, distance: value.translation.height)
                if to != (drag?.to ?? index) {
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
}
