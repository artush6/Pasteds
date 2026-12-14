/// What the shelf's views can ask its controller to do. One value instead of a growing list of closures.
import Foundation

struct ShelfActions {
    /// Pastes clips into the app that was in front. `plainText` drops formatting.
    var paste: (_ clips: [Clip], _ plainText: Bool) -> Void
    /// Puts clips on the clipboard without pasting.
    var copy: (_ clips: [Clip], _ plainText: Bool) -> Void
    var delete: ([Clip]) -> Void
    var close: () -> Void
    /// Starts dragging clips out of the shelf and returns what they carry.
    var drag: ([Clip]) -> NSItemProvider
    /// Opens the large preview on a clip.
    var preview: (Clip) -> Void
    /// Opens the text editor on a clip.
    var edit: (Clip) -> Void
    /// Puts plain text, such as the text found in an image, on the clipboard.
    var copyText: (String) -> Void
    /// Pastes the first clip, then each ⌘V pastes the next.
    var pasteOneByOne: ([Clip]) -> Void
}
