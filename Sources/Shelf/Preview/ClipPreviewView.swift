import AppKit
import SwiftUI

/// A large look at the selected clip: full text with its formatting, the whole image, or the file itself.
struct ClipPreviewView: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var ui: UIState
    /// The clip under the shelf's selection, read again whenever the selection changes.
    let selectedClip: () -> Clip?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 0) {
            if let clip = selectedClip() {
                header(clip)
                Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1)
                content(clip).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("Nothing selected").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.9 : 0.97), in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.1)))
        .padding(1)
    }

    private func header(_ clip: Clip) -> some View {
        HStack(spacing: 8) {
            if let icon = AppMeta.shared.info(for: clip.bundleID).icon {
                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
            }
            Text(clip.appName ?? clip.kind.title).font(.system(size: 12, weight: .medium))
            Text(clip.date, style: .relative).font(.system(size: 11)).foregroundStyle(.tertiary)
            Spacer()
            KeyHint(keys: "space", label: "Close")
        }
        .padding(.horizontal, 18).frame(height: 42)
    }

    @ViewBuilder private func content(_ clip: Clip) -> some View {
        switch clip.kind {
        case .text, .link:
            RichTextView(text: attributedText(of: clip))
        case .image:
            if let url = store.imageURL(for: clip), let image = NSImage(contentsOf: url) {
                HStack(spacing: 0) {
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFit().padding(16)
                    if let found = clip.recognizedText, !found.isEmpty {
                        Rectangle().fill(Color.primary.opacity(0.07)).frame(width: 1)
                        RichTextView(text: NSAttributedString(string: found, attributes: [
                            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor,
                        ]))
                        .frame(width: 280)
                    }
                }
            } else {
                missing("This image is no longer available.")
            }
        case .file:
            if let path = clip.paths?.first, FileManager.default.fileExists(atPath: path) {
                VStack(spacing: 0) {
                    FilePreview(url: URL(fileURLWithPath: path))
                    if let count = clip.paths?.count, count > 1 {
                        Text("and \(count - 1) more file\(count == 2 ? "" : "s")")
                            .font(.system(size: 11)).foregroundStyle(.secondary).padding(8)
                    }
                }
            } else {
                missing("This file has been moved or deleted.")
            }
        }
    }

    private func missing(_ message: String) -> some View {
        Text(message).font(.system(size: 13)).foregroundStyle(.secondary)
    }

    /// The formatted copy when there is one; plain text in the system font otherwise.
    private func attributedText(of clip: Clip) -> NSAttributedString {
        if let url = store.richTextURL(for: clip), let data = try? Data(contentsOf: url) {
            let rich = url.pathExtension == "html"
                ? NSAttributedString(html: data, documentAttributes: nil)
                : NSAttributedString(rtf: data, documentAttributes: nil)
            if let rich { return rich }
        }
        let text = clip.text ?? ""
        return NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 14),
            .foregroundColor: NSColor.labelColor,
        ])
    }
}
