import Foundation

/// Reads the clips dropped onto a group or the new-group button.
enum ClipDrop {
    /// Calls `received` on the main thread with the dropped clip IDs. Returns false when
    /// nothing dropped came from the shelf.
    static func loadIDs(from providers: [NSItemProvider], received: @escaping @MainActor ([UUID]) -> Void) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(clipDragType) }) else { return false }
        _ = provider.loadDataRepresentation(forTypeIdentifier: clipDragType) { data, _ in
            guard let data else { return }
            let ids = (try? JSONDecoder().decode([UUID].self, from: data))
                ?? String(data: data, encoding: .utf8).flatMap(UUID.init(uuidString:)).map { [$0] }
            guard let ids, !ids.isEmpty else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { received(ids) } }
        }
        return true
    }
}
