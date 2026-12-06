import AppKit
import SwiftUI

/// Floating Liquid Glass thumbnail shown after a capture (bottom-left), with quick actions.
@MainActor
enum QuickPreview {
    private static var panels: [PreviewPanel] = []
    private static let lifetime: TimeInterval = 8

    static func show(_ capture: Capture) {
        let thumb = thumbnailSize(for: capture)
        let size = CGSize(width: thumb.width + 20, height: thumb.height + 20)
        let panel = PreviewPanel(contentRect: CGRect(origin: .zero, size: size),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = QuickPreviewView(capture: capture, thumbSize: thumb) { [weak panel] action in
            guard let panel else { return }
            handle(action, capture: capture, panel: panel)
        }
        panel.contentView = FirstMouseHostingView(rootView: view)
        panels.append(panel)
        layout(animated: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        scheduleDismiss(panel)

        // Keep at most 4 previews on screen.
        while panels.count > 4 { dismiss(panels[0]) }
    }

    private static func thumbnailSize(for capture: Capture) -> CGSize {
        let w = CGFloat(capture.image.width), h = CGFloat(capture.image.height)
        let scale = min(240 / w, 160 / h)
        return CGSize(width: max(120, (w * scale).rounded()), height: max(70, (h * scale).rounded()))
    }

    private static func layout(animated: Bool = true) {
        guard let screen = NSScreen.withMouse ?? NSScreen.main else { return }
        var y = screen.visibleFrame.minY + 16
        for panel in panels.reversed() {
            let origin = CGPoint(x: screen.visibleFrame.minX + 16, y: y)
            if animated {
                NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().setFrameOrigin(origin) }
            } else {
                panel.setFrameOrigin(origin)
            }
            y += panel.frame.height + 10
        }
    }

    private static func scheduleDismiss(_ panel: PreviewPanel) {
        panel.dismissWork?.cancel()
        let work = DispatchWorkItem { [weak panel] in
            guard let panel, !panel.isHovered else { return }
            dismiss(panel)
        }
        panel.dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + lifetime, execute: work)
    }

    static func dismiss(_ panel: PreviewPanel) {
        panel.dismissWork?.cancel()
        panels.removeAll { $0 === panel }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.18; panel.animator().alphaValue = 0 }) {
            Task { @MainActor in panel.orderOut(nil) }
        }
        layout()
    }

    private static func handle(_ action: QuickPreviewView.Action, capture: Capture, panel: PreviewPanel) {
        switch action {
        case .hover(let inside):
            panel.isHovered = inside
            if !inside { scheduleDismiss(panel) }
        case .copy:
            Exporter.copy(capture.image, scale: capture.scale)
            Toast.show(String(localized: "Copied to clipboard"), symbol: "doc.on.doc.fill")
            dismiss(panel)
        case .save:
            do {
                let url = try Exporter.saveToFolder(capture.image, scale: capture.scale)
                Toast.show(String(localized: "Saved to \(url.deletingLastPathComponent().lastPathComponent)"),
                           symbol: "checkmark.circle.fill")
            } catch {
                Toast.show(error.localizedDescription, symbol: "exclamationmark.triangle.fill")
            }
            dismiss(panel)
        case .edit:
            dismiss(panel)
            EditorWindowController.open(capture)
        case .pin:
            dismiss(panel)
            PinController.pin(capture)
        case .close:
            dismiss(panel)
        }
    }

    static func dragProvider(for capture: Capture) -> NSItemProvider {
        guard let url = try? Exporter.temporaryFile(capture.image, scale: capture.scale),
              let provider = NSItemProvider(contentsOf: url) else { return NSItemProvider() }
        return provider
    }
}

final class PreviewPanel: NSPanel {
    var dismissWork: DispatchWorkItem?
    var isHovered = false
    override var canBecomeKey: Bool { false }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct QuickPreviewView: View {
    enum Action { case hover(Bool), copy, save, edit, pin, close }

    let capture: Capture
    let thumbSize: CGSize
    let onAction: (Action) -> Void
    @State private var hovering = false

    var body: some View {
        ZStack {
            Image(decorative: capture.image, scale: capture.scale)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: thumbSize.width, height: thumbSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onTapGesture(count: 2) { onAction(.edit) }

            if hovering {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.black.opacity(0.32))
                    .allowsHitTesting(false)
                GlassEffectContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        action("doc.on.doc", String(localized: "Copy"), .copy)
                        action("square.and.arrow.down", String(localized: "Save"), .save)
                        action("pencil.tip.crop.circle", String(localized: "Edit"), .edit)
                        action("pin", String(localized: "Pin"), .pin)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .frame(width: thumbSize.width, height: thumbSize.height)
        .overlay(alignment: .topLeading) {
            if hovering {
                Button { onAction(.close) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .padding(5)
            }
        }
        .padding(10)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onHover { inside in
            withAnimation(.snappy(duration: 0.18)) { hovering = inside }
            onAction(.hover(inside))
        }
        .onDrag { QuickPreview.dragProvider(for: capture) }
    }

    private func action(_ symbol: String, _ help: String, _ action: Action) -> some View {
        Button { onAction(action) } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 32, height: 32)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .help(Text(verbatim: help))
    }
}
