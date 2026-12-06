import AppKit
import SwiftUI

enum Tool: String, CaseIterable, Identifiable {
    case select, arrow, line, rectangle, ellipse, pen, highlighter, text, counter, spotlight, pixelate, blurBrush, crop

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .select: "cursorarrow"
        case .arrow: "arrow.up.right"
        case .line: "line.diagonal"
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .pen: "scribble"
        case .highlighter: "highlighter"
        case .text: "textformat"
        case .counter: "1.circle"
        case .spotlight: "flashlight.on.fill"
        case .pixelate: "checkerboard.rectangle"
        case .blurBrush: "paintbrush.pointed"
        case .crop: "crop"
        }
    }

    var shortcutKey: Character {
        switch self {
        case .select: "v"
        case .arrow: "a"
        case .line: "l"
        case .rectangle: "r"
        case .ellipse: "o"
        case .pen: "p"
        case .highlighter: "h"
        case .text: "t"
        case .counter: "n"
        case .spotlight: "s"
        case .pixelate: "b"
        case .blurBrush: "u"
        case .crop: "c"
        }
    }

    var title: String {
        switch self {
        case .select: String(localized: "Select & Move")
        case .arrow: String(localized: "Arrow")
        case .line: String(localized: "Line")
        case .rectangle: String(localized: "Rectangle")
        case .ellipse: String(localized: "Ellipse")
        case .pen: String(localized: "Pen")
        case .highlighter: String(localized: "Highlighter")
        case .text: String(localized: "Text")
        case .counter: String(localized: "Step Counter")
        case .spotlight: String(localized: "Spotlight")
        case .pixelate: String(localized: "Blur Area")
        case .blurBrush: String(localized: "Blur Brush")
        case .crop: String(localized: "Crop")
        }
    }

    var annotationKind: AnnotationKind? {
        switch self {
        case .arrow: .arrow
        case .line: .line
        case .rectangle: .rectangle
        case .ellipse: .ellipse
        case .pen: .pen
        case .highlighter: .highlighter
        case .text: .text
        case .counter: .counter
        case .spotlight: .spotlight
        case .pixelate: .pixelate
        case .blurBrush: .blurBrush
        case .select, .crop: nil
        }
    }

    static let groups: [[Tool]] = [
        [.select],
        [.arrow, .line, .rectangle, .ellipse, .pen, .highlighter],
        [.text, .counter, .spotlight],
        [.pixelate, .blurBrush, .crop],
    ]
}

enum AnnotationKind {
    case arrow, line, rectangle, ellipse, pen, highlighter, text, counter, pixelate, blurBrush, spotlight

    var isArea: Bool { self == .highlighter || self == .pixelate || self == .spotlight }
    var isRedaction: Bool { self == .pixelate || self == .blurBrush }
}

enum RedactStyle: String, CaseIterable, Identifiable {
    case blur, pixelate, blackout
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .blur: "drop.fill"
        case .pixelate: "checkerboard.rectangle"
        case .blackout: "rectangle.fill"
        }
    }
    var title: String {
        switch self {
        case .blur: String(localized: "Blur")
        case .pixelate: String(localized: "Pixelate")
        case .blackout: String(localized: "Black Out")
        }
    }
}

/// Pre-rendered versions of the screenshot used by the redaction tools.
struct RedactImages {
    var blurred: GraphicsContext.ResolvedImage?
    var pixelated: GraphicsContext.ResolvedImage?
}

enum Handle: Equatable {
    case start, end, corner(Int)
}

struct Annotation: Identifiable, Equatable {
    var id = UUID()
    var kind: AnnotationKind
    var start: CGPoint
    var end: CGPoint
    var points: [CGPoint] = []
    var color: Color
    var width: CGFloat
    var text = ""
    var number = 0
    var redact: RedactStyle = .blur

    var rect: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
               width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    var fontSize: CGFloat { 12 + width * 3 }
    var counterRadius: CGFloat { 10 + width * 1.6 }
    var brushWidth: CGFloat { width * 6 }

    static func nsFont(size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: .bold)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    static func font(size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .rounded) }

    var textSize: CGSize {
        let string = (text.isEmpty ? "W" : text) as NSString
        let size = string.size(withAttributes: [.font: Self.nsFont(size: fontSize)])
        return CGSize(width: ceil(size.width), height: ceil(size.height))
    }

    var bounds: CGRect {
        switch kind {
        case .pen, .blurBrush:
            guard let first = points.first else { return .zero }
            var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
            for p in points {
                minX = min(minX, p.x); maxX = max(maxX, p.x)
                minY = min(minY, p.y); maxY = max(maxY, p.y)
            }
            let w = kind == .blurBrush ? brushWidth : width
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                .insetBy(dx: -w / 2, dy: -w / 2)
        case .text:
            return CGRect(origin: start, size: textSize)
        case .counter:
            let r = counterRadius
            return CGRect(x: start.x - r, y: start.y - r, width: r * 2, height: r * 2)
        case .line, .arrow:
            return rect.insetBy(dx: -width * 2, dy: -width * 2)
        default:
            return rect
        }
    }

    var handles: [(Handle, CGPoint)] {
        switch kind {
        case .line, .arrow:
            return [(.start, start), (.end, end)]
        case .rectangle, .ellipse, .highlighter, .pixelate, .spotlight:
            let r = rect
            return [(.corner(0), CGPoint(x: r.minX, y: r.minY)), (.corner(1), CGPoint(x: r.maxX, y: r.minY)),
                    (.corner(2), CGPoint(x: r.maxX, y: r.maxY)), (.corner(3), CGPoint(x: r.minX, y: r.maxY))]
        default:
            return []
        }
    }

    /// The corner opposite to the given one; it stays fixed while a corner is dragged.
    func anchor(for handle: Handle) -> CGPoint {
        let r = rect
        switch handle {
        case .start: return end
        case .end: return start
        case .corner(let i):
            return [CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY),
                    CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY)][i % 4]
        }
    }

    mutating func offset(by d: CGSize) {
        start = CGPoint(x: start.x + d.width, y: start.y + d.height)
        end = CGPoint(x: end.x + d.width, y: end.y + d.height)
        points = points.map { CGPoint(x: $0.x + d.width, y: $0.y + d.height) }
    }

    func hitTest(_ p: CGPoint, tolerance tol: CGFloat) -> Bool {
        switch kind {
        case .line:
            return Geometry.distance(p, segment: start, end) <= width / 2 + tol
        case .arrow:
            return Geometry.distance(p, segment: start, end) <= max(width * 1.8, 6) + tol
        case .rectangle:
            let r = rect
            let pad = width / 2 + tol
            let outer = r.insetBy(dx: -pad, dy: -pad)
            let inner = r.insetBy(dx: pad, dy: pad)
            return outer.contains(p) && !(inner.width > 0 && inner.height > 0 && inner.contains(p))
        case .ellipse:
            let r = rect
            guard r.width > 1, r.height > 1 else { return false }
            let nx = (p.x - r.midX) / (r.width / 2)
            let ny = (p.y - r.midY) / (r.height / 2)
            let d = sqrt(nx * nx + ny * ny)
            let tolN = (width / 2 + tol) / min(r.width / 2, r.height / 2)
            return abs(d - 1) <= tolN
        case .pen, .blurBrush:
            let w = kind == .blurBrush ? brushWidth : width
            if points.count == 1 { return hypot(p.x - points[0].x, p.y - points[0].y) <= w / 2 + tol }
            return zip(points, points.dropFirst()).contains {
                Geometry.distance(p, segment: $0, $1) <= w / 2 + tol
            }
        case .text, .counter, .highlighter, .pixelate, .spotlight:
            return bounds.insetBy(dx: -tol, dy: -tol).contains(p)
        }
    }

    // MARK: Drawing

    func draw(in context: GraphicsContext, redact images: RedactImages, imageRect: CGRect) {
        switch kind {
        case .spotlight:
            break // drawn together by the canvas
        case .pixelate, .blurBrush:
            let shape: Path = kind == .pixelate
                ? Path(rect)
                : Geometry.smoothPath(points).strokedPath(StrokeStyle(lineWidth: brushWidth, lineCap: .round, lineJoin: .round))
            if redact == .blackout {
                context.fill(shape, with: .color(.black))
                return
            }
            guard let image = redact == .blur ? images.blurred : images.pixelated else { return }
            var ctx = context
            ctx.clip(to: shape)
            ctx.draw(image, in: imageRect)
        case .highlighter:
            context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(color.opacity(0.4)))
        default:
            context.drawLayer { ctx in
                ctx.addFilter(.shadow(color: .black.opacity(0.3), radius: 2.5, x: 0, y: 1))
                drawShape(in: ctx)
            }
        }
    }

    private func drawShape(in ctx: GraphicsContext) {
        let shading = GraphicsContext.Shading.color(color)
        switch kind {
        case .arrow:
            let path = Geometry.arrowPath(from: start, to: end, width: width)
            ctx.fill(path, with: shading)
            ctx.stroke(path, with: shading, style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        case .line:
            var path = Path()
            path.move(to: start)
            path.addLine(to: end)
            ctx.stroke(path, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round))
        case .rectangle:
            ctx.stroke(Path(roundedRect: rect, cornerRadius: min(4, width)), with: shading,
                       style: StrokeStyle(lineWidth: width, lineJoin: .round))
        case .ellipse:
            ctx.stroke(Path(ellipseIn: rect), with: shading, style: StrokeStyle(lineWidth: width))
        case .pen:
            ctx.stroke(Geometry.smoothPath(points), with: shading,
                       style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        case .text:
            ctx.draw(Text(verbatim: text).font(Self.font(size: fontSize)).foregroundStyle(color),
                     at: start, anchor: .topLeading)
        case .counter:
            let r = counterRadius
            let circle = CGRect(x: start.x - r, y: start.y - r, width: r * 2, height: r * 2)
            ctx.fill(Path(ellipseIn: circle), with: shading)
            ctx.stroke(Path(ellipseIn: circle.insetBy(dx: 1, dy: 1)), with: .color(.white), lineWidth: 2)
            ctx.draw(Text(verbatim: "\(number)").font(.system(size: r * 1.15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white),
                     at: start, anchor: .center)
        case .highlighter, .pixelate, .blurBrush, .spotlight:
            break
        }
    }
}

enum Geometry {
    static func distance(_ p: CGPoint, segment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    /// A tapered arrow: thin tail, thicker shaft and a sharp head.
    static func arrowPath(from s: CGPoint, to e: CGPoint, width w: CGFloat) -> Path {
        let dx = e.x - s.x, dy = e.y - s.y
        let length = max(hypot(dx, dy), 0.001)
        let ux = dx / length, uy = dy / length
        let nx = -uy, ny = ux
        let headLength = min(length * 0.7, max(16, w * 4.6))
        let headHalf = max(7, w * 1.9)
        let shaftHalf = max(1.5, w * 0.62)
        let tailHalf = max(0.75, w * 0.22)
        let b = CGPoint(x: e.x - ux * headLength, y: e.y - uy * headLength)
        func pt(_ base: CGPoint, _ k: CGFloat) -> CGPoint { CGPoint(x: base.x + nx * k, y: base.y + ny * k) }
        var path = Path()
        path.move(to: pt(s, tailHalf))
        path.addLine(to: pt(b, shaftHalf))
        path.addLine(to: pt(b, headHalf))
        path.addLine(to: e)
        path.addLine(to: pt(b, -headHalf))
        path.addLine(to: pt(b, -shaftHalf))
        path.addLine(to: pt(s, -tailHalf))
        path.closeSubpath()
        return path
    }

    static func smoothPath(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        if points.count < 3 {
            points.dropFirst().forEach { path.addLine(to: $0) }
            if points.count == 1 { path.addLine(to: first) }
            return path
        }
        for i in 1..<points.count {
            let prev = points[i - 1], cur = points[i]
            path.addQuadCurve(to: CGPoint(x: (prev.x + cur.x) / 2, y: (prev.y + cur.y) / 2), control: prev)
        }
        path.addLine(to: points[points.count - 1])
        return path
    }

    static func snapAngle(from s: CGPoint, to p: CGPoint) -> CGPoint {
        let dx = p.x - s.x, dy = p.y - s.y
        let length = hypot(dx, dy)
        let step = CGFloat.pi / 4
        let angle = (atan2(dy, dx) / step).rounded() * step
        return CGPoint(x: s.x + cos(angle) * length, y: s.y + sin(angle) * length)
    }

    static func square(from s: CGPoint, to p: CGPoint) -> CGPoint {
        let dx = p.x - s.x, dy = p.y - s.y
        let side = max(abs(dx), abs(dy))
        return CGPoint(x: s.x + (dx < 0 ? -side : side), y: s.y + (dy < 0 ? -side : side))
    }
}
