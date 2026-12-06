// Renders the Vistazo app icon (1024×1024 PNG).
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// Squircle body following the macOS icon grid (824pt body, 100pt margin).
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let squircle = NSBezierPath(roundedRect: body, xRadius: 186, yRadius: 186)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: NSColor.black.withAlphaComponent(0.35).cgColor)
NSColor.black.setFill()
squircle.fill()
ctx.restoreGState()

ctx.saveGState()
squircle.addClip()
let gradient = NSGradient(colors: [
    NSColor(red: 0.31, green: 0.25, blue: 0.96, alpha: 1),
    NSColor(red: 0.62, green: 0.27, blue: 0.93, alpha: 1),
    NSColor(red: 0.98, green: 0.38, blue: 0.62, alpha: 1),
], atLocations: [0, 0.55, 1], colorSpace: .deviceRGB)!
gradient.draw(in: body, angle: -55)

// Soft glass highlight at the top.
let shine = NSGradient(colors: [NSColor.white.withAlphaComponent(0.32), NSColor.white.withAlphaComponent(0)])!
shine.draw(in: NSBezierPath(ovalIn: CGRect(x: 40, y: 520, width: 944, height: 560)), angle: -90)
ctx.restoreGState()

// Glass frame (viewfinder card).
let card = CGRect(x: 262, y: 262, width: 500, height: 500)
let cardPath = NSBezierPath(roundedRect: card, xRadius: 92, yRadius: 92)
NSColor.white.withAlphaComponent(0.16).setFill()
cardPath.fill()
NSColor.white.withAlphaComponent(0.45).setStroke()
cardPath.lineWidth = 5
cardPath.stroke()

// Viewfinder corners.
let corner = NSBezierPath()
corner.lineWidth = 46
corner.lineCapStyle = .round
corner.lineJoinStyle = .round
let inset: CGFloat = 214, len: CGFloat = 120, r: CGFloat = 70
let lo = inset, hi = size - inset
func bracket(_ x: CGFloat, _ y: CGFloat, _ dx: CGFloat, _ dy: CGFloat) {
    corner.move(to: CGPoint(x: x, y: y + dy * len))
    corner.line(to: CGPoint(x: x, y: y + dy * r))
    corner.curve(to: CGPoint(x: x + dx * r, y: y), controlPoint1: CGPoint(x: x, y: y + dy * r * 0.45),
                 controlPoint2: CGPoint(x: x + dx * r * 0.45, y: y))
    corner.line(to: CGPoint(x: x + dx * len, y: y))
}
bracket(lo, lo, 1, 1)
bracket(hi, lo, -1, 1)
bracket(lo, hi, 1, -1)
bracket(hi, hi, -1, -1)
NSColor.white.setStroke()
corner.stroke()

// Arrow annotation.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: NSColor.black.withAlphaComponent(0.3).cgColor)
let s = CGPoint(x: 395, y: 395), e = CGPoint(x: 640, y: 640)
let dx = e.x - s.x, dy = e.y - s.y, l = hypot(dx, dy)
let ux = dx / l, uy = dy / l, nx = -uy, ny = ux
let headL: CGFloat = 150, headW: CGFloat = 78, shaft: CGFloat = 30, tail: CGFloat = 12
let b = CGPoint(x: e.x - ux * headL, y: e.y - uy * headL)
func p(_ o: CGPoint, _ k: CGFloat) -> CGPoint { CGPoint(x: o.x + nx * k, y: o.y + ny * k) }
let arrow = NSBezierPath()
arrow.move(to: p(s, tail))
arrow.line(to: p(b, shaft))
arrow.line(to: p(b, headW))
arrow.line(to: e)
arrow.line(to: p(b, -headW))
arrow.line(to: p(b, -shaft))
arrow.line(to: p(s, -tail))
arrow.close()
arrow.lineJoinStyle = .round
NSColor(red: 1, green: 0.84, blue: 0.2, alpha: 1).setFill()
arrow.fill()
arrow.lineWidth = 10
NSColor(red: 1, green: 0.84, blue: 0.2, alpha: 1).setStroke()
arrow.stroke()
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
