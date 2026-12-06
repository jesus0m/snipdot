// Renders the Snipdot app icon (1024×1024 PNG): graphite tile, two crop corners and a dot.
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

// Tile on the macOS icon grid (824 pt body, 100 pt margin).
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let tile = NSBezierPath(roundedRect: body, xRadius: 186, yRadius: 186)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
NSColor.black.setFill()
tile.fill()
ctx.restoreGState()

ctx.saveGState()
tile.addClip()
NSGradient(colors: [NSColor(red: 0.20, green: 0.21, blue: 0.24, alpha: 1),
                    NSColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 1)])!
    .draw(in: body, angle: -90)
ctx.restoreGState()

// Hairline edge for a glassy finish.
let edge = NSBezierPath(roundedRect: body.insetBy(dx: 2, dy: 2), xRadius: 184, yRadius: 184)
edge.lineWidth = 4
NSColor.white.withAlphaComponent(0.12).setStroke()
edge.stroke()

// Two crop corners (top-left and bottom-right).
let stroke: CGFloat = 64
let arm: CGFloat = 230
let radius: CGFloat = 60
let lo: CGFloat = 300, hi: CGFloat = 724

func corner(_ x: CGFloat, _ y: CGFloat, _ dx: CGFloat, _ dy: CGFloat) -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: CGPoint(x: x, y: y + dy * arm))
    p.line(to: CGPoint(x: x, y: y + dy * radius))
    p.appendArc(from: CGPoint(x: x, y: y), to: CGPoint(x: x + dx * radius, y: y), radius: radius)
    p.line(to: CGPoint(x: x + dx * arm, y: y))
    p.lineWidth = stroke
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    return p
}

NSColor.white.setStroke()
corner(lo, hi, 1, -1).stroke()   // top-left
corner(hi, lo, -1, 1).stroke()   // bottom-right

// The dot.
let d: CGFloat = 150
let dot = NSBezierPath(ovalIn: CGRect(x: hi - d / 2 - 10, y: hi - d / 2 - 10, width: d, height: d))
NSColor(red: 1.0, green: 0.36, blue: 0.30, alpha: 1).setFill()
dot.fill()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
