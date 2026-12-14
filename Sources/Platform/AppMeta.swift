import AppKit
import SwiftUI

// MARK: - App icons and their tint colors for card headers

@MainActor
final class AppMeta {
    static let shared = AppMeta()
    struct Info { let icon: NSImage?; let color: Color }
    private var cache: [String: Info] = [:]
    private let fallback = Info(icon: nil, color: Color(nsColor: .systemGray))

    func info(for bundleID: String?) -> Info {
        guard let bundleID else { return fallback }
        if let hit = cache[bundleID] { return hit }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            cache[bundleID] = fallback
            return fallback
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        let info = Info(icon: icon, color: Color(nsColor: Self.tint(of: icon)))
        cache[bundleID] = info
        return info
    }

    /// The app's display name ("Safari"), or nil when it isn't installed.
    func name(for bundleID: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// Saturation-weighted average color of an icon, kept in a range white text reads well on.
    private static func tint(of image: NSImage) -> NSColor {
        let side = 24
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                         isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: side * 4, bitsPerPixel: 32) else { return .systemGray }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()

        var r = 0.0, g = 0.0, b = 0.0, total = 0.0
        for x in 0..<side {
            for y in 0..<side {
                guard let c = rep.colorAt(x: x, y: y), c.alphaComponent > 0.6 else { continue }
                let weight = 0.15 + c.saturationComponent * 2
                r += c.redComponent * weight
                g += c.greenComponent * weight
                b += c.blueComponent * weight
                total += weight
            }
        }
        guard total > 0 else { return .systemGray }
        let avg = NSColor(deviceRed: r / total, green: g / total, blue: b / total, alpha: 1)
        let hue = avg.hueComponent
        let sat = min(avg.saturationComponent * 1.25, 0.9)
        let bri = min(max(avg.brightnessComponent, 0.42), sat < 0.15 ? 0.45 : 0.78)
        return NSColor(deviceHue: hue, saturation: sat, brightness: bri, alpha: 1)
    }
}
