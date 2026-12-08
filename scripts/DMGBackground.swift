// The picture behind the installer window: the website's type, orange accent and clip cards.
// Usage: swift scripts/DMGBackground.swift <out-dir>   → background.png and background@2x.png
// Icon positions here must match the Finder layout in scripts/release.sh.
import AppKit

let width: CGFloat = 640, height: CGFloat = 420
let appCenter = CGPoint(x: 176, y: 214), appsCenter = CGPoint(x: 464, y: 214)

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
let ink = rgb(0x1C1C1E), mute = rgb(0x8E8E93), soft = rgb(0x6E6E73)
let accent = rgb(0xC2410C), accentBright = rgb(0xF26B2A)

func text(_ string: String, size: CGFloat, weight: NSFont.Weight = .regular, mono: Bool = false,
          color: NSColor, tracking: CGFloat = 0) -> NSAttributedString {
    let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
    return NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .kern: tracking])
}

func draw(scale: CGFloat, to url: URL) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
    let cg = context.cgContext
    // Top-left origin, like the Finder coordinates the release script uses.
    cg.translateBy(x: 0, y: height)
    cg.scaleBy(x: 1, y: -1)

    // Paper, with the warm glow the Settings window wears behind its wordmark.
    rgb(0xFAFAF9).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    let glow = NSGradient(colors: [accentBright.withAlphaComponent(0.14), accentBright.withAlphaComponent(0)])!
    glow.draw(fromCenter: NSPoint(x: 40, y: -10), radius: 0, toCenter: NSPoint(x: 40, y: -10), radius: 380, options: [])

    // Eyebrow: an orange square, then monospaced orange text.
    let square = NSBezierPath(roundedRect: NSRect(x: 40, y: 42, width: 6, height: 6), xRadius: 1.5, yRadius: 1.5)
    accentBright.setFill(); square.fill()
    text("Install Pasteds", size: 11.5, weight: .medium, mono: true, color: accent).draw(at: NSPoint(x: 56, y: 37))

    // Headline in the website's voice: ink, then grey.
    let headline = NSMutableAttributedString()
    headline.append(text("Drag it into Applications. ", size: 25, weight: .medium, color: ink, tracking: -0.9))
    headline.append(text("That’s it.", size: 25, weight: .medium, color: mute, tracking: -0.9))
    headline.draw(at: NSPoint(x: 39, y: 62))

    // Two clip cards for the icons and their Finder labels to sit on.
    for center in [appCenter, appsCenter] {
        let card = NSRect(x: center.x - 92, y: center.y - 78, width: 184, height: 178)
        let path = NSBezierPath(roundedRect: card, xRadius: 16, yRadius: 16)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.06)
        shadow.shadowBlurRadius = 18
        shadow.shadowOffset = NSSize(width: 0, height: -10)
        shadow.set()
        NSColor.white.setFill(); path.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(0.075).setStroke()
        let edge = NSBezierPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), xRadius: 15.5, yRadius: 15.5)
        edge.lineWidth = 1; edge.stroke()
    }

    // The way across: dots that warm up toward Applications, then an orange chevron.
    let startX = appCenter.x + 108, endX = appsCenter.x - 116, y = appCenter.y
    let dots = 7
    for i in 0..<dots {
        let t = CGFloat(i) / CGFloat(dots - 1)
        let x = startX + (endX - startX - 12) * t
        let r: CGFloat = 2 + t * 1.1
        accentBright.withAlphaComponent(0.22 + 0.78 * t).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }
    let chevron = NSBezierPath()
    chevron.move(to: NSPoint(x: endX - 6, y: y - 8))
    chevron.line(to: NSPoint(x: endX + 3, y: y))
    chevron.line(to: NSPoint(x: endX - 6, y: y + 8))
    chevron.lineWidth = 3; chevron.lineCapStyle = .round; chevron.lineJoinStyle = .round
    accentBright.setStroke(); chevron.stroke()

    // Footer: a hairline, the shortcut drawn as keys (the last one orange), and a quiet note.
    NSColor.black.withAlphaComponent(0.07).setFill()
    NSRect(x: 0, y: 344, width: width, height: 1).fill()
    var x: CGFloat = 40
    for (index, key) in ["⇧", "⌘", "V"].enumerated() {
        let isAccent = index == 2
        let cap = NSRect(x: x, y: 364, width: 26, height: 24)
        let base = NSBezierPath(roundedRect: cap.offsetBy(dx: 0, dy: 2), xRadius: 6, yRadius: 6)
        (isAccent ? accent : rgb(0xE6E6E4)).setFill(); base.fill()
        let face = NSBezierPath(roundedRect: cap, xRadius: 6, yRadius: 6)
        (isAccent ? accentBright : NSColor.white).setFill(); face.fill()
        if !isAccent {
            NSColor.black.withAlphaComponent(0.1).setStroke()
            let ring = NSBezierPath(roundedRect: cap.insetBy(dx: 0.5, dy: 0.5), xRadius: 5.5, yRadius: 5.5)
            ring.lineWidth = 1; ring.stroke()
        }
        let label = text(key, size: 12, weight: .medium, color: isAccent ? .white : ink)
        let size = label.size()
        label.draw(at: NSPoint(x: cap.midX - size.width / 2, y: cap.midY - size.height / 2))
        x += 31
    }
    text("Then open your clipboard from any app.", size: 12.5, color: soft).draw(at: NSPoint(x: x + 8, y: 368))
    let note = text("Free and open source", size: 11, weight: .medium, mono: true, color: mute)
    note.draw(at: NSPoint(x: width - 40 - note.size().width, y: 369.5))

    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
draw(scale: 1, to: out.appendingPathComponent("background.png"))
draw(scale: 2, to: out.appendingPathComponent("background@2x.png"))
print("wrote \(out.path)/background.png and background@2x.png")
