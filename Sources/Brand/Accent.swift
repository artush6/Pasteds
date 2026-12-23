import AppKit
import SwiftUI

/// The orange from the website: `--accent` (#c2410c) for text, `--accent-bright` (#f26b2a) for fills.
enum Accent {
    /// Readable orange for text and icons: deep in light mode, lifted in dark mode.
    static let text = Color(nsColor: NSColor(name: "PastedsAccentText") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 1.0, green: 0.56, blue: 0.33, alpha: 1)
            : NSColor(srgbRed: 0.761, green: 0.255, blue: 0.047, alpha: 1)
    })
    static let bright = Color(red: 0.949, green: 0.420, blue: 0.165)
    static let deep = Color(red: 0.761, green: 0.255, blue: 0.047)
    /// The shelf's filled controls: one flat orange, no gradient.
    static let flat = Color(red: 0.863, green: 0.333, blue: 0.094)
    /// Filled controls in Settings that carry white text.
    static let fill = LinearGradient(colors: [Color(red: 0.925, green: 0.380, blue: 0.130), Color(red: 0.800, green: 0.290, blue: 0.060)],
                                     startPoint: .top, endPoint: .bottom)
}
