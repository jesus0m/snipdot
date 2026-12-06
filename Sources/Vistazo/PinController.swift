import AppKit

/// Pins a capture as an always-on-top floating image.
@MainActor
enum PinController {
    private static var pins: [PinPanel] = []

    static func pin(_ capture: Capture) {
        let screen = NSScreen.withMouse ?? NSScreen.main
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        var size = CGSize(width: CGFloat(capture.image.width) / capture.scale,
                          height: CGFloat(capture.image.height) / capture.scale)
        let limit = min(1, visible.width * 0.6 / size.width, visible.height * 0.6 / size.height)
        size = CGSize(width: size.width * limit, height: size.height * limit)

        let mouse = NSEvent.mouseLocation
        var origin = CGPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height / 2)
        origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
        origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)

        let panel = PinPanel(contentRect: CGRect(origin: origin, size: size),
                             styleMask: [.borderless, .nonactivatingPanel, .resizable],
                             backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentAspectRatio = size
        panel.minSize = CGSize(width: 60, height: 60 * size.height / max(size.width, 1))
        let view = PinView(capture: capture)
        view.onClose = { [weak panel] in
            guard let panel else { return }
            panel.orderOut(nil)
            pins.removeAll { $0 === panel }
        }
        panel.contentView = view
        pins.append(panel)
        panel.orderFrontRegardless()
        panel.makeKey()
    }
}

final class PinPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class PinView: NSView {
    let capture: Capture
    var onClose: (() -> Void)?

    init(capture: Capture) {
        self.capture = capture
        super.init(frame: .zero)
        wantsLayer = true
        layer?.contents = capture.image
        layer?.contentsGravity = .resizeAspect
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
        toolTip = String(localized: "Drag to move · Scroll to resize · Double-click or Esc to close")
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onClose?(); return }
        window?.makeKey()
        window?.performDrag(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onClose?() }
        else if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "c" { copyImage() }
        else { super.keyDown(with: event) }
    }

    override func scrollWheel(with event: NSEvent) {
        guard let window else { return }
        let factor = 1 + event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.004 : 0.04)
        var frame = window.frame
        let newWidth = max(60, frame.width * factor)
        let newHeight = newWidth * frame.height / frame.width
        frame.origin.x += (frame.width - newWidth) / 2
        frame.origin.y += (frame.height - newHeight) / 2
        frame.size = CGSize(width: newWidth, height: newHeight)
        window.setFrame(frame, display: true)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Copy"), action: #selector(copyImage), keyEquivalent: "c").target = self
        menu.addItem(withTitle: String(localized: "Edit"), action: #selector(editImage), keyEquivalent: "").target = self
        let opacity = NSMenuItem(title: String(localized: "Opacity"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for value in [100, 75, 50, 25] {
            let item = sub.addItem(withTitle: "\(value) %", action: #selector(setOpacity(_:)), keyEquivalent: "")
            item.target = self
            item.tag = value
            item.state = Int(((window?.alphaValue ?? 1) * 100).rounded()) == value ? .on : .off
        }
        opacity.submenu = sub
        menu.addItem(opacity)
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Close"), action: #selector(closePin), keyEquivalent: "").target = self
        return menu
    }

    @objc private func copyImage() {
        Exporter.copy(capture.image, scale: capture.scale)
        Toast.show(String(localized: "Copied to clipboard"), symbol: "doc.on.doc.fill")
    }

    @objc private func editImage() {
        EditorWindowController.open(capture)
        onClose?()
    }

    @objc private func setOpacity(_ sender: NSMenuItem) {
        window?.alphaValue = CGFloat(sender.tag) / 100
    }

    @objc private func closePin() { onClose?() }
}
