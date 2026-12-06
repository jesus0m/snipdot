import AppKit
import CoreImage
import Observation
import SwiftUI

enum BackdropStyle: String, CaseIterable, Identifiable {
    case aurora, sunset, ocean, mint, graphite, snow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .aurora: String(localized: "Aurora")
        case .sunset: String(localized: "Sunset")
        case .ocean: String(localized: "Ocean")
        case .mint: String(localized: "Mint")
        case .graphite: String(localized: "Graphite")
        case .snow: String(localized: "Snow")
        }
    }

    var colors: [Color] {
        switch self {
        case .aurora: [Color(red: 0.36, green: 0.27, blue: 0.95), Color(red: 0.93, green: 0.35, blue: 0.72)]
        case .sunset: [Color(red: 1.0, green: 0.55, blue: 0.25), Color(red: 0.95, green: 0.25, blue: 0.45)]
        case .ocean: [Color(red: 0.1, green: 0.55, blue: 0.95), Color(red: 0.2, green: 0.85, blue: 0.85)]
        case .mint: [Color(red: 0.35, green: 0.85, blue: 0.6), Color(red: 0.75, green: 0.95, blue: 0.45)]
        case .graphite: [Color(red: 0.2, green: 0.21, blue: 0.25), Color(red: 0.42, green: 0.44, blue: 0.5)]
        case .snow: [Color(red: 0.94, green: 0.95, blue: 0.97), Color(red: 0.82, green: 0.85, blue: 0.9)]
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

enum Palette {
    static let colors: [Color] = [
        Color(red: 1.0, green: 0.23, blue: 0.19),
        Color(red: 1.0, green: 0.58, blue: 0.0),
        Color(red: 1.0, green: 0.8, blue: 0.0),
        Color(red: 0.2, green: 0.78, blue: 0.35),
        Color(red: 0.0, green: 0.48, blue: 1.0),
        Color(red: 0.69, green: 0.32, blue: 0.87),
        Color(red: 0.1, green: 0.1, blue: 0.12),
        Color.white,
    ]
    static let widths: [CGFloat] = [2, 4, 7]
}

enum Pixelator {
    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    static func pixelate(_ image: CGImage, scale: CGFloat) -> CGImage {
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent()
            .applyingFilter("CIPixellate", parameters: [
                kCIInputScaleKey: max(8, 11 * scale),
                kCIInputCenterKey: CIVector(x: 0, y: 0),
            ])
            .cropped(to: input.extent)
        return context.createCGImage(output, from: input.extent) ?? image
    }

    static func blur(_ image: CGImage, scale: CGFloat) -> CGImage {
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 14 * scale])
            .cropped(to: input.extent)
        return context.createCGImage(output, from: input.extent) ?? image
    }
}

@MainActor
@Observable
final class EditorModel {
    private(set) var baseImage: CGImage
    private(set) var pixelated: CGImage
    private(set) var blurred: CGImage
    let scale: CGFloat

    var annotations: [Annotation] = []
    var tool: Tool = .arrow {
        didSet {
            guard tool != oldValue else { return }
            endTextEditing()
            if tool != .crop { cropRect = nil }
            if tool == .crop { selectedID = nil }
        }
    }
    var color: Color = Palette.colors[0] {
        didSet { updateSelection { $0.color = color } }
    }
    var strokeWidth: CGFloat = Palette.widths[1] {
        didSet { updateSelection { $0.width = strokeWidth } }
    }
    var redactStyle: RedactStyle = .blur {
        didSet { updateSelection { if $0.kind.isRedaction { $0.redact = redactStyle } } }
    }
    var backdrop: BackdropStyle?
    var frame: FrameStyle?
    var frameTitle = ""
    var selectedID: UUID?
    var editingTextID: UUID?
    var draft: Annotation?
    var cropRect: CGRect?

    @ObservationIgnored private var undoStack: [Snapshot] = []
    @ObservationIgnored private var redoStack: [Snapshot] = []
    private(set) var historyVersion = 0
    @ObservationIgnored private var dragOp: DragOp = .none
    @ObservationIgnored private var dragUndoPushed = false
    @ObservationIgnored private var newTextPushedUndo = false
    @ObservationIgnored private var lastClick: (time: Date, id: UUID?) = (.distantPast, nil)

    private struct Snapshot {
        var annotations: [Annotation]
        var baseImage: CGImage
        var pixelated: CGImage
        var blurred: CGImage
    }

    private enum DragOp {
        case none
        case draw
        case move(UUID, last: CGPoint)
        case handle(UUID, Handle, anchor: CGPoint)
        case crop(start: CGPoint)
    }

    init(capture: Capture) {
        baseImage = capture.image
        scale = capture.scale
        pixelated = Pixelator.pixelate(capture.image, scale: capture.scale)
        blurred = Pixelator.blur(capture.image, scale: capture.scale)
    }

    // MARK: Geometry

    var imageSize: CGSize {
        CGSize(width: CGFloat(baseImage.width) / scale, height: CGFloat(baseImage.height) / scale)
    }

    var backdropPadding: CGFloat {
        (max(36, min(imageSize.width, imageSize.height) * 0.09)).rounded()
    }

    /// Transparent margin around a frame without a background, so its shadow isn't cut off.
    var outerPadding: CGFloat {
        if backdrop != nil { return backdropPadding }
        return frame != nil ? 40 : 0
    }

    var framedSize: CGSize {
        guard let frame else { return imageSize }
        let i = frame.insets(for: imageSize)
        return CGSize(width: imageSize.width + i.leading + i.trailing, height: imageSize.height + i.top + i.bottom)
    }

    var contentSize: CGSize {
        let f = framedSize
        return CGSize(width: f.width + outerPadding * 2, height: f.height + outerPadding * 2)
    }

    var selected: Annotation? {
        guard let selectedID else { return nil }
        return annotations.first { $0.id == selectedID }
    }

    var canUndo: Bool { _ = historyVersion; return !undoStack.isEmpty }
    var canRedo: Bool { _ = historyVersion; return !redoStack.isEmpty }

    var isPristine: Bool { annotations.isEmpty && backdrop == nil && frame == nil && undoStack.isEmpty }

    private var nextCounter: Int {
        (annotations.filter { $0.kind == .counter }.map(\.number).max() ?? 0) + 1
    }

    // MARK: History

    private var snapshot: Snapshot {
        Snapshot(annotations: annotations, baseImage: baseImage, pixelated: pixelated, blurred: blurred)
    }

    func pushUndo() {
        undoStack.append(snapshot)
        if undoStack.count > 200 { undoStack.removeFirst() }
        redoStack.removeAll()
        historyVersion += 1
    }

    private func restore(_ s: Snapshot) {
        annotations = s.annotations
        baseImage = s.baseImage
        pixelated = s.pixelated
        blurred = s.blurred
        if let id = selectedID, !annotations.contains(where: { $0.id == id }) { selectedID = nil }
        historyVersion += 1
    }

    func undo() {
        endTextEditing()
        guard let s = undoStack.popLast() else { return }
        redoStack.append(snapshot)
        restore(s)
    }

    func redo() {
        endTextEditing()
        guard let s = redoStack.popLast() else { return }
        undoStack.append(snapshot)
        restore(s)
    }

    // MARK: Editing

    private func index(of id: UUID) -> Int? { annotations.firstIndex { $0.id == id } }

    private func updateSelection(_ change: (inout Annotation) -> Void) {
        guard let id = selectedID, let i = index(of: id) else { return }
        var copy = annotations[i]
        change(&copy)
        guard copy != annotations[i] else { return }
        pushUndo()
        annotations[i] = copy
    }

    func deleteSelected() {
        guard let id = selectedID, let i = index(of: id) else { return }
        pushUndo()
        annotations.remove(at: i)
        selectedID = nil
    }

    func nudgeSelected(dx: CGFloat, dy: CGFloat) {
        updateSelection { $0.offset(by: CGSize(width: dx, height: dy)) }
    }

    func text(for id: UUID) -> String { annotations.first { $0.id == id }?.text ?? "" }

    func setText(_ text: String, for id: UUID) {
        guard let i = index(of: id) else { return }
        annotations[i].text = text
    }

    func beginEditingText(_ id: UUID) {
        guard let i = index(of: id), annotations[i].kind == .text else { return }
        pushUndo()
        newTextPushedUndo = false
        selectedID = id
        editingTextID = id
    }

    func endTextEditing() {
        guard let id = editingTextID else { return }
        editingTextID = nil
        guard let i = index(of: id) else { return }
        if annotations[i].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            annotations.remove(at: i)
            if selectedID == id { selectedID = nil }
            if newTextPushedUndo, !undoStack.isEmpty {
                undoStack.removeLast()
                historyVersion += 1
            }
        }
        newTextPushedUndo = false
    }

    // MARK: Crop

    func applyCrop() {
        guard let r = cropRect?.intersection(CGRect(origin: .zero, size: imageSize)),
              r.width >= 2, r.height >= 2 else { return }
        let px = CGRect(x: r.minX * scale, y: r.minY * scale, width: r.width * scale, height: r.height * scale).integral
        guard let cropped = baseImage.cropping(to: px) else { return }
        pushUndo()
        baseImage = cropped
        pixelated = Pixelator.pixelate(cropped, scale: scale)
        blurred = Pixelator.blur(cropped, scale: scale)
        let offset = CGSize(width: -px.minX / scale, height: -px.minY / scale)
        annotations = annotations.map { var a = $0; a.offset(by: offset); return a }
        cropRect = nil
        tool = .arrow
    }

    func cancelCrop() {
        cropRect = nil
        tool = .arrow
    }

    // MARK: Pointer interaction (coordinates in image points)

    private func topHit(_ p: CGPoint, tolerance: CGFloat, allowArea: Bool) -> Annotation? {
        annotations.reversed().first { a in
            (allowArea || !a.kind.isArea || tool.annotationKind == a.kind) && a.hitTest(p, tolerance: tolerance)
        }
    }

    func isMovable(at p: CGPoint, tolerance: CGFloat) -> Bool {
        topHit(p, tolerance: tolerance, allowArea: tool == .select) != nil
    }

    func dragBegan(at p: CGPoint, tolerance: CGFloat) {
        endTextEditing()
        dragUndoPushed = false
        let now = Date()
        defer { lastClick = (now, selectedID) }

        if tool != .crop, let sel = selected,
           let handle = sel.handles.first(where: { hypot($0.1.x - p.x, $0.1.y - p.y) <= tolerance * 1.6 }) {
            dragOp = .handle(sel.id, handle.0, anchor: sel.anchor(for: handle.0))
            return
        }

        switch tool {
        case .crop:
            dragOp = .crop(start: p)
            cropRect = CGRect(origin: p, size: .zero)
            return
        case .text:
            if let hit = topHit(p, tolerance: tolerance, allowArea: false), hit.kind == .text {
                beginEditingText(hit.id)
                dragOp = .none
                return
            }
            pushUndo()
            newTextPushedUndo = true
            let a = Annotation(kind: .text, start: CGPoint(x: p.x, y: p.y - (12 + strokeWidth * 3) * 0.6),
                               end: p, color: color, width: strokeWidth)
            annotations.append(a)
            selectedID = a.id
            editingTextID = a.id
            dragOp = .none
            return
        default:
            break
        }

        if let hit = topHit(p, tolerance: tolerance, allowArea: tool == .select) {
            let isDoubleClick = now.timeIntervalSince(lastClick.time) < 0.35 && lastClick.id == hit.id
            if hit.kind == .text, isDoubleClick {
                beginEditingText(hit.id)
                dragOp = .none
                return
            }
            selectedID = hit.id
            dragOp = .move(hit.id, last: p)
            return
        }

        selectedID = nil
        if tool == .counter {
            pushUndo()
            let a = Annotation(kind: .counter, start: p, end: p, color: color, width: strokeWidth, number: nextCounter)
            annotations.append(a)
            selectedID = a.id
            dragUndoPushed = true
            dragOp = .move(a.id, last: p)
            return
        }
        guard let kind = tool.annotationKind else { dragOp = .none; return }
        draft = Annotation(kind: kind, start: p, end: p, points: [p], color: color, width: strokeWidth, redact: redactStyle)
        dragOp = .draw
    }

    func dragChanged(to p: CGPoint) {
        let shift = NSEvent.modifierFlags.contains(.shift)
        switch dragOp {
        case .none:
            break
        case .draw:
            guard var d = draft else { return }
            if d.kind == .pen || d.kind == .blurBrush {
                if let last = d.points.last, hypot(last.x - p.x, last.y - p.y) < 0.8 { return }
                d.points.append(p)
            } else if shift {
                d.end = (d.kind == .line || d.kind == .arrow) ? Geometry.snapAngle(from: d.start, to: p)
                                                                : Geometry.square(from: d.start, to: p)
            } else {
                d.end = p
            }
            draft = d
        case .move(let id, let last):
            guard let i = index(of: id) else { return }
            if !dragUndoPushed { pushUndo(); dragUndoPushed = true }
            annotations[i].offset(by: CGSize(width: p.x - last.x, height: p.y - last.y))
            dragOp = .move(id, last: p)
        case .handle(let id, let handle, let anchor):
            guard let i = index(of: id) else { return }
            if !dragUndoPushed { pushUndo(); dragUndoPushed = true }
            var a = annotations[i]
            let target: CGPoint
            if shift {
                target = (a.kind == .line || a.kind == .arrow) ? Geometry.snapAngle(from: anchor, to: p)
                                                                : Geometry.square(from: anchor, to: p)
            } else {
                target = p
            }
            switch handle {
            case .start: a.start = target
            case .end: a.end = target
            case .corner: a.start = anchor; a.end = target
            }
            annotations[i] = a
        case .crop(let start):
            let bounds = CGRect(origin: .zero, size: imageSize)
            let q = CGPoint(x: min(max(p.x, 0), bounds.maxX), y: min(max(p.y, 0), bounds.maxY))
            cropRect = CGRect(x: min(start.x, q.x), y: min(start.y, q.y),
                              width: abs(q.x - start.x), height: abs(q.y - start.y))
        }
    }

    func dragEnded() {
        if case .draw = dragOp, let d = draft {
            let valid = (d.kind == .pen || d.kind == .blurBrush) ? d.points.count > 1 : hypot(d.end.x - d.start.x, d.end.y - d.start.y) >= 4
            if valid {
                pushUndo()
                annotations.append(d)
                selectedID = d.id
            }
        }
        if case .crop = dragOp, let r = cropRect, r.width < 4 || r.height < 4 { cropRect = nil }
        draft = nil
        dragOp = .none
    }
}
