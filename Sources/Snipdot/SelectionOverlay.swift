import AppKit
import SwiftUI

enum SelectionResult {
    case cancelled
    case image(Capture)
    case area(Capture, displayID: CGDirectDisplayID, rect: CGRect)
    case window(CGWindowID, fallback: Capture)
    case color(NSColor)
}

enum SelectionMode {
    case capture, colorPicker
}

private struct LocalWindow {
    let id: CGWindowID
    let rect: CGRect // flipped, in the overlay view's coordinates
}

final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Shows a frozen copy of every screen and lets the user drag an area or click a window.
@MainActor
final class SelectionSession {
    private var windows: [OverlayWindow] = []
    private let frozen: [FrozenScreen]
    private let windowInfos: [WindowInfo]
    private let mode: SelectionMode
    private var completion: ((SelectionResult) -> Void)?

    init(frozen: [FrozenScreen], windows: [WindowInfo], mode: SelectionMode = .capture,
         completion: @escaping (SelectionResult) -> Void) {
        self.frozen = frozen
        self.windowInfos = mode == .capture ? windows : []
        self.mode = mode
        self.completion = completion
    }

    func begin() {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        for item in frozen {
            let frame = item.screen.frame
            let originCG = CGPoint(x: frame.minX, y: primaryHeight - frame.maxY)
            let bounds = CGRect(origin: .zero, size: frame.size)
            let local: [LocalWindow] = windowInfos.compactMap { info in
                let r = info.frame.offsetBy(dx: -originCG.x, dy: -originCG.y).intersection(bounds)
                guard !r.isNull, r.width > 20, r.height > 20 else { return nil }
                return LocalWindow(id: info.id, rect: r)
            }
            let window = OverlayWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.setFrame(frame, display: false)
            window.level = .screenSaver
            window.isOpaque = true
            window.backgroundColor = .black
            window.hasShadow = false
            window.isReleasedWhenClosed = false
            window.acceptsMouseMovedEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.contentView = OverlayRootView(frame: bounds, frozen: item, windows: local, mode: mode, session: self)
            windows.append(window)
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.forEach { $0.orderFrontRegardless() }
        let mouse = NSEvent.mouseLocation
        let key = windows.first { NSMouseInRect(mouse, $0.frame, false) } ?? windows.first
        key?.makeKeyAndOrderFront(nil)
        if let root = key?.contentView as? OverlayRootView { key?.makeFirstResponder(root.drawView) }
    }

    func finish(_ result: SelectionResult) {
        guard let completion else { return }
        self.completion = nil
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        completion(result)
    }
}

private final class OverlayRootView: NSView {
    let drawView: OverlayDrawView

    init(frame: NSRect, frozen: FrozenScreen, windows: [LocalWindow], mode: SelectionMode, session: SelectionSession) {
        drawView = OverlayDrawView(frame: CGRect(origin: .zero, size: frame.size), frozen: frozen, windows: windows,
                                   mode: mode, session: session)
        super.init(frame: frame)
        wantsLayer = true
        layer?.contents = frozen.image
        layer?.contentsGravity = .resize
        drawView.autoresizingMask = [.width, .height]
        addSubview(drawView)

        let hint = PassthroughHostingView(rootView: OverlayHint(mode: mode))
        hint.frame.size = hint.fittingSize
        hint.frame.origin = CGPoint(x: (frame.width - hint.frame.width) / 2, y: 56)
        hint.autoresizingMask = [.minXMargin, .maxXMargin]
        addSubview(hint)
    }

    required init?(coder: NSCoder) { fatalError() }
}

private final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct OverlayHint: View {
    let mode: SelectionMode

    var body: some View {
        HStack(spacing: 14) {
            if mode == .colorPicker {
                Label("Click to copy the color", systemImage: "eyedropper")
            } else {
                Label("Drag to capture an area", systemImage: "rectangle.dashed")
                Label("Click a window", systemImage: "macwindow")
            }
            Label("Esc to cancel", systemImage: "escape")
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .glassEffect(.regular, in: .capsule)
        .padding(10)
    }
}

private final class OverlayDrawView: NSView {
    private let frozen: FrozenScreen
    private let windows: [LocalWindow]
    private let mode: SelectionMode
    private weak var session: SelectionSession?
    private var mouse: CGPoint?
    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?
    private var hover: LocalWindow?

    init(frame: NSRect, frozen: FrozenScreen, windows: [LocalWindow], mode: SelectionMode, session: SelectionSession) {
        self.frozen = frozen
        self.windows = windows
        self.mode = mode
        self.session = session
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        let global = NSEvent.mouseLocation
        let screenFrame = frozen.screen.frame
        if NSMouseInRect(global, screenFrame, false) {
            let p = CGPoint(x: global.x - screenFrame.minX, y: screenFrame.maxY - global.y)
            mouse = p
            hover = windows.first { $0.rect.contains(p) }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited],
                                       owner: self))
        super.updateTrackingAreas()
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }

    private func point(_ event: NSEvent) -> CGPoint {
        let p = convert(event.locationInWindow, from: nil)
        return CGPoint(x: min(max(p.x, 0), bounds.maxX), y: min(max(p.y, 0), bounds.maxY))
    }

    override func mouseMoved(with event: NSEvent) {
        let p = point(event)
        mouse = p
        hover = windows.first { $0.rect.contains(p) }
        NSCursor.crosshair.set()
        needsDisplay = true
    }

    override func mouseEntered(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        mouseMoved(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        mouse = nil
        hover = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let p = point(event)
        if mode == .colorPicker {
            if let color = color(at: p) { session?.finish(.color(color)) }
            return
        }
        dragStart = p
        dragCurrent = p
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let p = point(event)
        dragCurrent = p
        mouse = p
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = dragStart, let current = dragCurrent else { return }
        dragStart = nil
        dragCurrent = nil
        let rect = Self.rect(start, current)
        if rect.width >= 4, rect.height >= 4 {
            session?.finish(.area(crop(rect), displayID: frozen.screen.displayID ?? 0, rect: rect))
        } else if let hover {
            session?.finish(.window(hover.id, fallback: crop(hover.rect)))
        } else {
            session?.finish(.image(Capture(image: frozen.image, scale: frozen.scale)))
        }
    }

    override func rightMouseDown(with event: NSEvent) { session?.finish(.cancelled) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { session?.finish(.cancelled) } else { super.keyDown(with: event) }
    }

    private func color(at p: CGPoint) -> NSColor? {
        let s = frozen.scale
        let x = min(max(Int(p.x * s), 0), frozen.image.width - 1)
        let y = min(max(Int(p.y * s), 0), frozen.image.height - 1)
        guard let pixel = frozen.image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var data = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return NSColor(srgbRed: CGFloat(data[0]) / 255, green: CGFloat(data[1]) / 255, blue: CGFloat(data[2]) / 255, alpha: 1)
    }

    private func crop(_ rect: CGRect) -> Capture {
        let s = frozen.scale
        let px = CGRect(x: rect.minX * s, y: rect.minY * s, width: rect.width * s, height: rect.height * s)
            .integral
            .intersection(CGRect(x: 0, y: 0, width: frozen.image.width, height: frozen.image.height))
        let image = frozen.image.cropping(to: px) ?? frozen.image
        return Capture(image: image, scale: s)
    }

    private static func rect(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    private var selection: CGRect? {
        guard let s = dragStart, let c = dragCurrent else { return nil }
        let r = Self.rect(s, c)
        return r.width >= 1 || r.height >= 1 ? r : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let accent = NSColor.controlAccentColor
        let sel = selection
        let focus = sel ?? (dragStart == nil ? hover?.rect : nil)

        let dim = CGMutablePath()
        dim.addRect(bounds)
        if let focus { dim.addRect(focus) }
        if mode == .capture {
            ctx.addPath(dim)
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.34).cgColor)
            ctx.fillPath(using: .evenOdd)
        }

        if let sel {
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.5).cgColor)
            ctx.setLineWidth(3)
            ctx.stroke(sel.insetBy(dx: -1.5, dy: -1.5))
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(1.5)
            ctx.stroke(sel)
            drawSizeLabel(for: sel)
        } else if let hover, dragStart == nil {
            ctx.setFillColor(accent.withAlphaComponent(0.14).cgColor)
            ctx.fill(hover.rect)
            ctx.setStrokeColor(accent.cgColor)
            ctx.setLineWidth(3)
            ctx.stroke(hover.rect.insetBy(dx: 1.5, dy: 1.5))
        }

        if let m = mouse {
            if dragStart == nil {
                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
                ctx.setLineWidth(1)
                ctx.setLineDash(phase: 0, lengths: [4, 4])
                ctx.strokeLineSegments(between: [CGPoint(x: 0, y: m.y), CGPoint(x: bounds.maxX, y: m.y),
                                                 CGPoint(x: m.x, y: 0), CGPoint(x: m.x, y: bounds.maxY)])
                ctx.setLineDash(phase: 0, lengths: [])
            }
            drawLoupe(ctx, at: m)
        }
    }

    private func drawSizeLabel(for rect: CGRect) {
        let text = "\(Int(rect.width.rounded())) × \(Int(rect.height.rounded()))" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let size = text.size(withAttributes: attrs)
        var origin = CGPoint(x: rect.maxX - size.width - 16, y: rect.maxY + 8)
        if origin.y + size.height + 8 > bounds.maxY { origin.y = rect.maxY - size.height - 16 }
        origin.x = max(4, origin.x)
        let pill = CGRect(x: origin.x, y: origin.y, width: size.width + 16, height: size.height + 8)
        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        text.draw(at: CGPoint(x: pill.minX + 8, y: pill.minY + 4), withAttributes: attrs)
    }

    private func drawLoupe(_ ctx: CGContext, at m: CGPoint) {
        let size: CGFloat = 124
        let zoom: CGFloat = 8
        let s = frozen.scale
        let samplePoints = size / zoom
        let src = CGRect(x: (m.x - samplePoints / 2) * s, y: (m.y - samplePoints / 2) * s,
                         width: samplePoints * s, height: samplePoints * s).integral
        guard let sub = frozen.image.cropping(to: src) else { return }

        var origin = CGPoint(x: m.x + 26, y: m.y + 26)
        if origin.x + size > bounds.maxX { origin.x = m.x - 26 - size }
        if origin.y + size + 30 > bounds.maxY { origin.y = m.y - 26 - size - 30 }
        let r = CGRect(origin: origin, size: CGSize(width: size, height: size))

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 14, color: NSColor.black.withAlphaComponent(0.45).cgColor)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fillEllipse(in: r)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addEllipse(in: r)
        ctx.clip()
        ctx.interpolationQuality = .none
        ctx.translateBy(x: r.minX, y: r.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(sub, in: CGRect(origin: .zero, size: r.size))
        ctx.restoreGState()

        let pixel = zoom / s
        let center = CGRect(x: r.midX - pixel / 2, y: r.midY - pixel / 2, width: pixel, height: pixel)
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.7).cgColor)
        ctx.setLineWidth(2)
        ctx.stroke(center.insetBy(dx: -1, dy: -1))
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(1)
        ctx.stroke(center)

        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(3)
        ctx.strokeEllipse(in: r.insetBy(dx: 1.5, dy: 1.5))

        let label: NSString
        if mode == .colorPicker, let c = color(at: m) {
            label = c.hexString as NSString
        } else {
            label = "\(Int(m.x)), \(Int(m.y))" as NSString
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let ls = label.size(withAttributes: attrs)
        let pill = CGRect(x: r.midX - ls.width / 2 - 8, y: r.maxY + 6, width: ls.width + 16, height: ls.height + 6)
        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        label.draw(at: CGPoint(x: pill.minX + 8, y: pill.minY + 3), withAttributes: attrs)
    }
}

extension NSColor {
    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? self
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }
}
