// Pastel's flat typographic mark. No fonts or external artwork required.
// Usage: swift scripts/Icon.swift Resources/AppIcon.png [Resources/MenuBarIcon.pdf]
import AppKit
import UniformTypeIdentifiers

let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// A lowercase p drawn as geometry rather than a font dependency.
// Its circular bowl and modest descender match the selected white icon study.
// The generous counter keeps the same mark readable in the menu bar.
func monogram() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 364, y: 328))
    p.addLine(to: CGPoint(x: 410, y: 328))
    p.addQuadCurve(to: CGPoint(x: 416, y: 334), control: CGPoint(x: 416, y: 328))
    p.addLine(to: CGPoint(x: 416, y: 452))
    p.addCurve(to: CGPoint(x: 524, y: 410), control1: CGPoint(x: 445, y: 423), control2: CGPoint(x: 484, y: 410))
    p.addCurve(to: CGPoint(x: 666, y: 552), control1: CGPoint(x: 602.424, y: 410), control2: CGPoint(x: 666, y: 473.576))
    p.addCurve(to: CGPoint(x: 524, y: 694), control1: CGPoint(x: 666, y: 630.424), control2: CGPoint(x: 602.424, y: 694))
    p.addCurve(to: CGPoint(x: 416, y: 650), control1: CGPoint(x: 482, y: 694), control2: CGPoint(x: 444, y: 680))
    p.addLine(to: CGPoint(x: 416, y: 682))
    p.addQuadCurve(to: CGPoint(x: 410, y: 688), control: CGPoint(x: 416, y: 688))
    p.addLine(to: CGPoint(x: 364, y: 688))
    p.addQuadCurve(to: CGPoint(x: 358, y: 682), control: CGPoint(x: 358, y: 688))
    p.addLine(to: CGPoint(x: 358, y: 334))
    p.addQuadCurve(to: CGPoint(x: 364, y: 328), control: CGPoint(x: 358, y: 328))
    p.closeSubpath()
    p.addEllipse(in: CGRect(x: 434, y: 462, width: 180, height: 180))
    return p
}

// Standard macOS icon proportions; a single quiet paper-colored surface.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = rounded(body, 186)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 16, color: color(0x000000, 0.10))
ctx.addPath(bodyPath)
ctx.setFillColor(color(0xFAFAF9))
ctx.fillPath()
ctx.restoreGState()

ctx.addPath(rounded(body.insetBy(dx: 1.5, dy: 1.5), 184.5))
ctx.setStrokeColor(color(0x151515, 0.065))
ctx.setLineWidth(3)
ctx.strokePath()

let glyph = monogram()
ctx.addPath(glyph)
ctx.setFillColor(color(0x242424))
ctx.drawPath(using: .eoFill)

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png")
let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest), "Could not write app icon")
print("wrote \(out.path)")

if CommandLine.arguments.count > 2 {
    let pdfURL = URL(fileURLWithPath: CommandLine.arguments[2])
    var media = CGRect(x: 0, y: 0, width: 18, height: 18)
    let pdf = CGContext(pdfURL as CFURL, mediaBox: &media, nil)!
    pdf.beginPDFPage(nil)
    pdf.translateBy(x: 1.5, y: 1.5)
    pdf.scaleBy(x: 15 / 366, y: 15 / 366)
    pdf.translateBy(x: -329, y: -328)
    pdf.addPath(glyph)
    pdf.setFillColor(CGColor(gray: 0, alpha: 1))
    pdf.drawPath(using: .eoFill)
    pdf.endPDFPage()
    pdf.closePDF()
    print("wrote \(pdfURL.path)")
}
