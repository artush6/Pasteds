import AppKit
import SwiftUI

/// Read-only, selectable, scrolling text that shows formatting exactly as it was copied.
struct RichTextView: NSViewRepresentable {
    let text: NSAttributedString

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        if let view = scroll.documentView as? NSTextView {
            view.isEditable = false
            view.isSelectable = true
            view.drawsBackground = false
            view.textContainerInset = NSSize(width: 18, height: 16)
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView,
              view.textStorage?.isEqual(to: text) != true else { return }
        view.textStorage?.setAttributedString(text)
        view.scrollToBeginningOfDocument(nil)
    }
}
