import Combine
import Foundation

/// Reads the text in image clips, one at a time in the background, so search finds
/// screenshots by what they say. Runs for new copies and for images saved before this existed.
@MainActor
final class ImageTextIndexer {
    private let store: ClipStore
    private var observer: AnyCancellable?
    private var isWorking = false

    init(store: ClipStore) {
        self.store = store
    }

    func start() {
        observer = store.$clips.sink { [weak self] _ in
            // The store publishes before it changes; look once the change has landed.
            DispatchQueue.main.async { self?.indexNext() }
        }
    }

    private func indexNext() {
        guard !isWorking,
              let clip = store.clips.first(where: { $0.kind == .image && $0.recognizedText == nil }),
              let url = store.imageURL(for: clip) else { return }
        isWorking = true
        Task { [weak self] in
            let text = await TextRecognizer.text(in: url)
            guard let self else { return }
            // An empty result is stored too, so the image isn't read again.
            self.store.setRecognizedText(text, for: clip.id)
            self.isWorking = false
            self.indexNext()
        }
    }
}
