// The Pasteds mark: a geometric capital P with the wordmark's orange full stop
// tucked under its bowl. No fonts or external artwork required.
// Usage: swift scripts/Icon.swift <AppIcon.png> [MenuBarIcon.pdf] [AppMark.png]
//   AppMark.png is the same tile without the dot, for places that sit beside the "Pasteds." wordmark.
import AppKit
import UniformTypeIdentifiers

let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// The P drawn as geometry: a straight stem and a round bowl with an even stroke (y up, baseline at 0).
let capHeight: CGFloat = 440, width: CGFloat = 304, stem: CGFloat = 80, stroke: CGFloat = 72, bowl: CGFloat = 276
func capitalP() -> CGMutablePath {
    let r = bowl / 2, bx = width - r, top = capHeight
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 0, y: 0))
    p.addLine(to: CGPoint(x: 0, y: top))
    p.addLine(to: CGPoint(x: bx, y: top))
    p.addArc(center: CGPoint(x: bx, y: top - r), radius: r, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
    p.addLine(to: CGPoint(x: stem, y: top - bowl))
    p.addLine(to: CGPoint(x: stem, y: 0))
    p.closeSubpath()
    // The counter.
    p.move(to: CGPoint(x: stem, y: top - stroke))
    p.addLine(to: CGPoint(x: bx, y: top - stroke))
    p.addArc(center: CGPoint(x: bx, y: top - r), radius: r - stroke, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
    p.addLine(to: CGPoint(x: stem, y: top - bowl + stroke))
    p.closeSubpath()
    return p
}

// The dot sits on the baseline in the corner the bowl leaves empty, flush with the bowl's right edge.
let dotDiameter: CGFloat = 84
let dotRect = CGRect(x: width - dotDiameter - 2, y: 0, width: dotDiameter, height: dotDiameter)

/// Centres the mark in the tile: the P and its dot together, or the P alone.
func placed(withDot: Bool) -> (glyph: CGPath, dot: CGPath?) {
    let raw = capitalP()
    let box = withDot ? raw.boundingBox.union(dotRect) : raw.boundingBox
    let t = CGAffineTransform(translationX: CGFloat(size) / 2 - box.midX, y: CGFloat(size) / 2 - box.midY)
    return (raw.copy(using: [t])!, withDot ? CGPath(ellipseIn: dotRect, transform: [t]) : nil)
}

func tile(withDot: Bool) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Standard macOS icon proportions; a single quiet paper-colored surface.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 16, color: color(0x000000, 0.10))
    ctx.addPath(rounded(body, 186))
    ctx.setFillColor(color(0xFAFAF9))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(rounded(body.insetBy(dx: 1.5, dy: 1.5), 184.5))
    ctx.setStrokeColor(color(0x151515, 0.065))
    ctx.setLineWidth(3)
    ctx.strokePath()

    let mark = placed(withDot: withDot)
    ctx.addPath(mark.glyph)
    ctx.setFillColor(color(0x242424))
    ctx.drawPath(using: .eoFill)
    if let dot = mark.dot {
        ctx.addPath(dot)
        ctx.setFillColor(color(0xF26B2A))
        ctx.fillPath()
    }
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "Could not write \(path)")
    print("wrote \(url.path)")
}

let args = CommandLine.arguments
writePNG(tile(withDot: true), to: args.count > 1 ? args[1] : "icon.png")

if args.count > 2 {
    // Menu bar template: the P and its dot in one ink, fitted to a 15-point square.
    let pdfURL = URL(fileURLWithPath: args[2])
    var media = CGRect(x: 0, y: 0, width: 18, height: 18)
    let pdf = CGContext(pdfURL as CFURL, mediaBox: &media, nil)!
    pdf.beginPDFPage(nil)
    let mark = placed(withDot: true)
    let box = mark.glyph.boundingBox.union(mark.dot!.boundingBox)
    let scale = 15 / max(box.width, box.height)
    pdf.translateBy(x: 1.5 + (15 - box.width * scale) / 2, y: 1.5 + (15 - box.height * scale) / 2)
    pdf.scaleBy(x: scale, y: scale)
    pdf.translateBy(x: -box.minX, y: -box.minY)
    pdf.addPath(mark.glyph)
    pdf.setFillColor(CGColor(gray: 0, alpha: 1))
    pdf.drawPath(using: .eoFill)
    pdf.addPath(mark.dot!)
    pdf.fillPath()
    pdf.endPDFPage()
    pdf.closePDF()
    print("wrote \(pdfURL.path)")
}

if args.count > 3 {
    writePNG(tile(withDot: false), to: args[3])
}
