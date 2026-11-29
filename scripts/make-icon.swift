// Draws the pink app icon into an .iconset folder. Usage: swift make-icon.swift <out.iconset>
import AppKit

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let inset = s * 0.09
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)

    // soft drop shadow
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(srgbRed: 0.85, green: 0.25, blue: 0.5, alpha: 0.35)
    shadow.shadowBlurRadius = s * 0.03
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    shadow.set()
    NSColor.white.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()

    let grad = NSGradient(colors: [
        NSColor(srgbRed: 1.00, green: 0.74, blue: 0.85, alpha: 1),
        NSColor(srgbRed: 1.00, green: 0.42, blue: 0.65, alpha: 1),
    ])!
    grad.draw(in: path, angle: -90)

    // speech bubble
    let bw = rect.width * 0.62, bh = rect.height * 0.46
    let bubble = NSRect(x: rect.midX - bw / 2, y: rect.midY - bh / 2 + rect.height * 0.05, width: bw, height: bh)
    let bp = NSBezierPath(roundedRect: bubble, xRadius: bh * 0.42, yRadius: bh * 0.42)
    let tail = NSBezierPath()
    tail.move(to: NSPoint(x: bubble.minX + bw * 0.22, y: bubble.minY + 2))
    tail.line(to: NSPoint(x: bubble.minX + bw * 0.14, y: bubble.minY - bh * 0.26))
    tail.line(to: NSPoint(x: bubble.minX + bw * 0.42, y: bubble.minY + 2))
    tail.close()
    NSColor.white.setFill()
    bp.fill()
    tail.fill()

    // "Ä" inside bubble
    let font = NSFont.systemFont(ofSize: bh * 0.68, weight: .black)
    let rounded = font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: bh * 0.68) } ?? font
    let attrs: [NSAttributedString.Key: Any] = [
        .font: rounded,
        .foregroundColor: NSColor(srgbRed: 1.0, green: 0.36, blue: 0.6, alpha: 1),
    ]
    let str = NSAttributedString(string: "Ä", attributes: attrs)
    let sz = str.size()
    str.draw(at: NSPoint(x: bubble.midX - sz.width / 2, y: bubble.midY - sz.height / 2))

    // little heart
    let hs = rect.width * 0.2
    let heart = NSAttributedString(string: "♥", attributes: [
        .font: NSFont.systemFont(ofSize: hs, weight: .bold),
        .foregroundColor: NSColor.white,
    ])
    heart.draw(at: NSPoint(x: bubble.maxX - hs * 0.55, y: bubble.maxY - hs * 0.45))

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! draw(base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! draw(base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
