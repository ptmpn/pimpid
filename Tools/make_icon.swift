import Cocoa
// Usage: swift make_icon.swift out.png
let S: CGFloat = 1024
let blue = NSColor(srgbRed: 48/255, green: 111/255, blue: 199/255, alpha: 1)
let yellow = NSColor(srgbRed: 246/255, green: 194/255, blue: 74/255, alpha: 1)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let rect = NSRect(x: 100, y: 100, width: S - 200, height: S - 200)   // macOS icon grid margin
let shape = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
NSGraphicsContext.current!.saveGraphicsState()
shape.addClip()
NSGradient(starting: NSColor(srgbRed: 70/255, green: 135/255, blue: 220/255, alpha: 1), ending: NSColor(srgbRed: 34/255, green: 90/255, blue: 175/255, alpha: 1))!.draw(in: rect, angle: -90)
NSGraphicsContext.current!.restoreGraphicsState()

let green = NSColor(srgbRed: 67/255, green: 147/255, blue: 143/255, alpha: 1)
func glyph(_ s: String, size: CGFloat, color: NSColor, center: NSPoint) {
    let a = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: color])
    let sz = a.size()
    a.draw(at: NSPoint(x: center.x - sz.width / 2, y: center.y - sz.height / 2))
}
func tile(_ r: NSRect, _ c: NSColor) {
    let sh = NSShadow(); sh.shadowColor = NSColor.black.withAlphaComponent(0.28); sh.shadowBlurRadius = 24; sh.shadowOffset = NSSize(width: 0, height: -10)
    NSGraphicsContext.current!.saveGraphicsState(); sh.set()
    c.setFill(); NSBezierPath(roundedRect: r, xRadius: 60, yRadius: 60).fill()
    NSGraphicsContext.current!.restoreGraphicsState()
}
// Google-Translate-style pair of overlapping tiles
let t1 = NSRect(x: 195, y: 450, width: 400, height: 400)
let t2 = NSRect(x: 470, y: 195, width: 360, height: 360)
tile(t1, .white)
glyph("ก", size: 300, color: blue, center: NSPoint(x: t1.midX - 25, y: t1.midY + 30))
tile(t2, yellow)
glyph("A", size: 280, color: NSColor(srgbRed: 28/255, green: 75/255, blue: 150/255, alpha: 1), center: NSPoint(x: t2.midX, y: t2.midY))

// check-mark badge
let c = NSPoint(x: 300, y: 330), r: CGFloat = 125
let sh = NSShadow(); sh.shadowColor = NSColor.black.withAlphaComponent(0.3); sh.shadowBlurRadius = 20; sh.shadowOffset = NSSize(width: 0, height: -8)
NSGraphicsContext.current!.saveGraphicsState(); sh.set()
green.setFill(); NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)).fill()
NSGraphicsContext.current!.restoreGraphicsState()
NSColor.white.setStroke(); NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)).stroke()
let ck = NSBezierPath(); ck.lineWidth = 46; ck.lineCapStyle = .round; ck.lineJoinStyle = .round
ck.move(to: NSPoint(x: c.x - 58, y: c.y - 4)); ck.line(to: NSPoint(x: c.x - 16, y: c.y - 48)); ck.line(to: NSPoint(x: c.x + 62, y: c.y + 46))
NSColor.white.setStroke(); ck.stroke()
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
