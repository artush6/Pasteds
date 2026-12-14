import AppKit
import UniformTypeIdentifiers

/// What a clip carries when it is dragged: its IDs for dropping onto a group inside Pasteds,
/// and real text, formatting, images or files for every other app.
@MainActor
enum ClipDragItem {
    static func provider(for clips: [Clip], store: ClipStore, separator: String) -> NSItemProvider {
        let provider = NSItemProvider()
        let ids = (try? JSONEncoder().encode(clips.map(\.id))) ?? Data()
        provider.registerDataRepresentation(forTypeIdentifier: clipDragType, visibility: .ownProcess) { done in
            done(ids, nil)
            return nil
        }

        let texts = clips.compactMap { $0.kind == .text || $0.kind == .link ? $0.text : nil }
        if texts.count == clips.count {
            // Text clips travel together, joined the same way as a multi-clip paste.
            if clips.count == 1, let rich = store.richTextURL(for: clips[0]),
               let data = try? Data(contentsOf: rich) {
                let type = rich.pathExtension == "html" ? UTType.html : UTType.rtf
                provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .all) { done in
                    done(data, nil)
                    return nil
                }
            }
            if clips.count == 1, clips[0].kind == .link, let url = URL(string: texts[0]) {
                provider.registerObject(url as NSURL, visibility: .all)
            }
            provider.registerObject(texts.joined(separator: separator) as NSString, visibility: .all)
            return provider
        }

        // Anything else is dragged as the first non-text clip: an image or the files it holds.
        guard let clip = clips.first(where: { $0.kind == .image || $0.kind == .file }) else { return provider }
        if clip.kind == .image, let url = store.imageURL(for: clip) {
            provider.suggestedName = "Pasteds Image"
            provider.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [],
                                                visibility: .all) { done in
                done(url, false, nil)
                return nil
            }
        } else if let path = clip.paths?.first {
            let url = URL(fileURLWithPath: path)
            provider.suggestedName = url.lastPathComponent
            provider.registerObject(url as NSURL, visibility: .all)
        }
        return provider
    }
}
