import AppKit
import SwiftUI

@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    private(set) static var openEditors: [EditorWindowController] = []

    let model: EditorModel
    private var keyMonitor: Any?

    static func open(_ capture: Capture) {
        let controller = EditorWindowController(capture: capture)
        openEditors.append(controller)
        controller.present()
    }

    private init(capture: Capture) {
        model = EditorModel(capture: capture)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Snipdot"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 820, height: 480)
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self

        let actions = EditorActions(
            copy: { [weak self] in self?.copyImage() },
            save: { [weak self] in self?.save() },
            saveAs: { [weak self] in self?.saveAs() },
            pin: { [weak self] in self?.pin() },
            recognizeText: { [weak self] in self?.recognizeText() },
            dragItem: { [weak self] in self?.dragItem() ?? NSItemProvider() }
        )
        let host = NSHostingView(rootView: EditorView(model: model, actions: actions))
        host.sizingOptions = []
        window.contentView = host

        let visible = (NSScreen.withMouse ?? NSScreen.main)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let content = model.contentSize
        let width = min(max(820, content.width + 56), visible.width * 0.9)
        let height = min(max(480, content.height + 160), visible.height * 0.9)
        window.setFrame(CGRect(x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height),
                        display: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func present() {
        AppActivation.refresh()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window else { return event }
            return self.handleKey(event) ? nil : event
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        Self.openEditors.removeAll { $0 === self }
        DispatchQueue.main.async { AppActivation.refresh() }
    }

    // MARK: Keyboard

    private var isEditingText: Bool {
        (window?.firstResponder as? NSTextView)?.isFieldEditor == true
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if isEditingText {
            if event.keyCode == 53 { model.endTextEditing(); window?.makeFirstResponder(nil); return true }
            return false
        }
        // A text box is open but its field is not focused yet: never treat typing as tool shortcuts.
        if model.editingTextID != nil, flags.isEmpty || flags == .shift, event.keyCode != 53 { return false }

        if flags == .command {
            switch key {
            case "c": copyImage(); return true
            case "s": save(); return true
            case "z": model.undo(); return true
            case "p": pin(); return true
            default: return false
            }
        }
        if flags == [.command, .shift] {
            switch key {
            case "z": model.redo(); return true
            case "s": saveAs(); return true
            default: return false
            }
        }

        let plain = flags.isEmpty || flags == .shift
        guard plain else { return false }
        let step: CGFloat = flags.contains(.shift) ? 10 : 1

        switch event.keyCode {
        case 51, 117: model.deleteSelected(); return true
        case 53:
            if model.cropRect != nil { model.cancelCrop() }
            else if model.selectedID != nil { model.selectedID = nil }
            else { window?.performClose(nil) }
            return true
        case 36, 76:
            if model.cropRect != nil { model.applyCrop(); return true }
            return false
        case 123: model.nudgeSelected(dx: -step, dy: 0); return true
        case 124: model.nudgeSelected(dx: step, dy: 0); return true
        case 125: model.nudgeSelected(dx: 0, dy: step); return true
        case 126: model.nudgeSelected(dx: 0, dy: -step); return true
        default: break
        }

        if flags.isEmpty, key == "f" {
            // Cycle: no frame → each frame style → no frame.
            let all = FrameStyle.allCases
            let next: FrameStyle? = model.frame.flatMap { all.firstIndex(of: $0) }.map { $0 + 1 < all.count ? all[$0 + 1] : nil } ?? all.first
            withAnimation(.snappy(duration: 0.28)) { model.frame = next }
            return true
        }
        if flags.isEmpty, let char = key.first, let tool = Tool.allCases.first(where: { $0.shortcutKey == char }) {
            withAnimation(.snappy(duration: 0.28)) { model.tool = tool }
            return true
        }
        return false
    }

    // MARK: Actions

    private func copyImage() {
        let image = model.renderedImage()
        Exporter.copy(image, scale: model.scale)
        Toast.show(String(localized: "Copied to clipboard"), symbol: "doc.on.doc.fill")
        if AppSettings.shared.closeAfterCopy { window?.performClose(nil) }
    }

    private func save() {
        let image = model.renderedImage()
        do {
            let url = try Exporter.saveToFolder(image, scale: model.scale)
            Toast.show(String(localized: "Saved to \(url.deletingLastPathComponent().lastPathComponent)"),
                       symbol: "checkmark.circle.fill")
        } catch {
            Toast.show(error.localizedDescription, symbol: "exclamationmark.triangle.fill")
        }
    }

    private func saveAs() {
        guard let window else { return }
        let image = model.renderedImage()
        let settings = AppSettings.shared
        let panel = NSSavePanel()
        panel.allowedContentTypes = [settings.format.utType]
        panel.nameFieldStringValue = Exporter.fileName(format: settings.format)
        panel.directoryURL = settings.saveFolder
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try Exporter.write(image, scale: self.model.scale, format: settings.format, to: url)
                Toast.show(String(localized: "Saved"), symbol: "checkmark.circle.fill")
            } catch {
                Toast.show(error.localizedDescription, symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    private func pin() {
        PinController.pin(Capture(image: model.renderedImage(), scale: model.scale))
    }

    private func recognizeText() {
        let image = model.baseImage
        Task {
            await CaptureCoordinator.shared.copyRecognizedText(from: image)
        }
    }

    private func dragItem() -> NSItemProvider {
        let image = model.renderedImage()
        guard let url = try? Exporter.temporaryFile(image, scale: model.scale),
              let provider = NSItemProvider(contentsOf: url) else { return NSItemProvider() }
        return provider
    }
}

@MainActor
enum AppActivation {
    static func refresh() {
        let needsDock = !EditorWindowController.openEditors.isEmpty || SettingsWindowController.shared.isVisible
        let policy: NSApplication.ActivationPolicy = needsDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
            if policy == .regular { NSApp.activate(ignoringOtherApps: true) }
        }
    }
}
