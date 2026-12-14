import AppKit
import SwiftUI

struct ClipCard: View {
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
        case .text: (clip.richName != nil ? "Formatted · " : "") + "\((clip.text?.count ?? 0).formatted()) characters"
        case .link: "Link"
        case .image:
            (clip.imageWidth.flatMap { w in clip.imageHeight.map { "\(w) × \($0)" } } ?? "Image")
                + (clip.recognizedText?.isEmpty == false ? " · Has text" : "")
        case .file: "\(clip.paths?.count ?? 0) file\((clip.paths?.count ?? 0) == 1 ? "" : "s")"
        }
    }
}
