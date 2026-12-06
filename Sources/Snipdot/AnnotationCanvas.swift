import AppKit
import SwiftUI

/// The screenshot plus its annotations. Used both on screen (interactive) and for export.
struct AnnotationCanvas: View {
    @Bindable var model: EditorModel
    let zoom: CGFloat
    let interactive: Bool

    @State private var dragging = false
    @FocusState private var textFocused: Bool

    var body: some View {
        let size = model.imageSize
        ZStack(alignment: .topLeading) {
            Image(decorative: model.baseImage, scale: model.scale)
                .resizable()
                .interpolation(zoom < 1 ? .high : .none)
                .frame(width: size.width * zoom, height: size.height * zoom)

            Canvas { context, _ in
                context.scaleBy(x: zoom, y: zoom)
                let imageRect = CGRect(origin: .zero, size: size)
                let images = RedactImages(
                    blurred: context.resolve(Image(decorative: model.blurred, scale: model.scale)),
                    pixelated: context.resolve(Image(decorative: model.pixelated, scale: model.scale)))
                drawSpotlights(in: context, imageRect: imageRect)
                for a in model.annotations where !(interactive && a.id == model.editingTextID) {
                    a.draw(in: context, redact: images, imageRect: imageRect)
                }
                if let draft = model.draft {
                    draft.draw(in: context, redact: images, imageRect: imageRect)
                }
                if interactive {
                    drawSelection(in: context)
                    drawCrop(in: context, imageRect: imageRect)
                }
            }
            .frame(width: size.width * zoom, height: size.height * zoom)
            .allowsHitTesting(false)

            if interactive { textEditor }
        }
        .frame(width: size.width * zoom, height: size.height * zoom)
        .contentShape(Rectangle())
        .gesture(dragGesture, isEnabled: interactive)
        .onContinuousHover { phase in
            guard interactive else { return }
            switch phase {
            case .active(let location):
                cursor(at: CGPoint(x: location.x / zoom, y: location.y / zoom)).set()
            case .ended:
                NSCursor.arrow.set()
            }
        }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                let p = CGPoint(x: value.location.x / zoom, y: value.location.y / zoom)
                if !dragging {
                    dragging = true
                    let s = CGPoint(x: value.startLocation.x / zoom, y: value.startLocation.y / zoom)
                    model.dragBegan(at: s, tolerance: 6 / zoom)
                }
                model.dragChanged(to: p)
            }
            .onEnded { _ in
                model.dragEnded()
                dragging = false
            }
    }

    private func cursor(at p: CGPoint) -> NSCursor {
        if model.tool != .crop, let sel = model.selected,
           sel.handles.contains(where: { hypot($0.1.x - p.x, $0.1.y - p.y) <= 6 / zoom * 1.6 }) {
            return .crosshair
        }
        if model.tool != .crop, model.tool != .text, model.isMovable(at: p, tolerance: 6 / zoom) {
            return dragging ? .closedHand : .openHand
        }
        switch model.tool {
        case .select: return .arrow
        case .text: return .iBeam
        default: return .crosshair
        }
    }

    @ViewBuilder
    private var textEditor: some View {
        if let id = model.editingTextID, let a = model.annotations.first(where: { $0.id == id }) {
            TextField("", text: Binding(get: { model.text(for: id) }, set: { model.setText($0, for: id) }),
                      prompt: Text("Type…"))
                .textFieldStyle(.plain)
                .font(Annotation.font(size: a.fontSize * zoom))
                .foregroundStyle(a.color)
                .shadow(color: .black.opacity(0.3), radius: 2.5 * zoom, y: zoom)
                .fixedSize()
                .frame(minWidth: 60 * zoom, alignment: .leading)
                .focused($textFocused)
                .onSubmit { model.endTextEditing() }
                .offset(x: a.start.x * zoom, y: a.start.y * zoom)
                .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { textFocused = true } }
                .id(id)
        }
    }

    /// Dims everything except the spotlight areas (all of them at once).
    private func drawSpotlights(in context: GraphicsContext, imageRect: CGRect) {
        var spots = model.annotations.filter { $0.kind == .spotlight }
        if let draft = model.draft, draft.kind == .spotlight { spots.append(draft) }
        guard !spots.isEmpty else { return }
        context.drawLayer { layer in
            layer.fill(Path(imageRect), with: .color(.black.opacity(0.55)))
            layer.blendMode = .destinationOut
            for spot in spots {
                layer.fill(Path(roundedRect: spot.rect, cornerRadius: 8), with: .color(.black))
            }
        }
    }

    private func drawSelection(in context: GraphicsContext) {
        guard let sel = model.selected, sel.id != model.editingTextID, model.draft == nil else { return }
        let accent = Color.accentColor
        let line = 1.2 / zoom
        if sel.handles.isEmpty || sel.kind.isArea || sel.kind == .pixelate {
            let r = sel.bounds.insetBy(dx: -4 / zoom, dy: -4 / zoom)
            context.stroke(Path(roundedRect: r, cornerRadius: 4 / zoom), with: .color(accent),
                           style: StrokeStyle(lineWidth: line, dash: [4 / zoom, 3 / zoom]))
        }
        let radius = 5 / zoom
        for (_, p) in sel.handles {
            let r = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: r), with: .color(.white))
            context.stroke(Path(ellipseIn: r), with: .color(accent), lineWidth: 1.5 / zoom)
        }
    }

    private func drawCrop(in context: GraphicsContext, imageRect: CGRect) {
        guard model.tool == .crop, let crop = model.cropRect else { return }
        var dim = Path(imageRect)
        dim.addRect(crop)
        context.fill(dim, with: .color(.black.opacity(0.5)), style: FillStyle(eoFill: true))
        context.stroke(Path(crop), with: .color(.white), lineWidth: 1.5 / zoom)
        var thirds = Path()
        for i in 1...2 {
            let x = crop.minX + crop.width * CGFloat(i) / 3
            let y = crop.minY + crop.height * CGFloat(i) / 3
            thirds.move(to: CGPoint(x: x, y: crop.minY)); thirds.addLine(to: CGPoint(x: x, y: crop.maxY))
            thirds.move(to: CGPoint(x: crop.minX, y: y)); thirds.addLine(to: CGPoint(x: crop.maxX, y: y))
        }
        context.stroke(thirds, with: .color(.white.opacity(0.45)), lineWidth: 0.8 / zoom)
    }
}

/// Optional gradient background around the screenshot ("beautify").
struct BackdropContainer<Content: View>: View {
    let model: EditorModel
    let zoom: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        if let frame = model.frame {
            let framed = FrameChrome(style: frame, title: model.frameTitle, imageSize: model.imageSize, zoom: zoom) { content }
                .shadow(color: .black.opacity(0.35), radius: 18 * zoom, y: 8 * zoom)
                .padding(model.outerPadding * zoom)
            if let style = model.backdrop { framed.background(style.gradient) } else { framed }
        } else if let style = model.backdrop {
            content
                .clipShape(RoundedRectangle(cornerRadius: 10 * zoom, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 18 * zoom, y: 8 * zoom)
                .padding(model.outerPadding * zoom)
                .background(style.gradient)
        } else {
            content
        }
    }
}

/// What gets exported: canvas at 100 %, no selection chrome.
struct ExportView: View {
    let model: EditorModel

    var body: some View {
        BackdropContainer(model: model, zoom: 1) {
            AnnotationCanvas(model: model, zoom: 1, interactive: false)
        }
        .frame(width: model.contentSize.width, height: model.contentSize.height)
    }
}

extension EditorModel {
    /// Final image with annotations (and backdrop) baked in, at the capture's native resolution.
    func renderedImage() -> CGImage {
        endTextEditing()
        if annotations.isEmpty && backdrop == nil && frame == nil { return baseImage }
        let renderer = ImageRenderer(content: ExportView(model: self))
        renderer.scale = scale
        renderer.isOpaque = false
        return renderer.cgImage ?? baseImage
    }
}
