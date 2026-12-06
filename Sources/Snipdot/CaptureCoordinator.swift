import AppKit
import Vision

@MainActor
final class CaptureCoordinator {
    static let shared = CaptureCoordinator()

    enum Purpose { case edit, text, pin }

    private var session: SelectionSession?
    private var busy = false
    private var previousApp: NSRunningApplication?
    private(set) var lastCapture: Capture?
    private var lastArea: (displayID: CGDirectDisplayID, rect: CGRect)?

    func perform(_ action: HotKeyAction) {
        switch action {
        case .captureArea: captureArea(.edit)
        case .captureScreen: captureScreen()
        case .captureText: captureArea(.text)
        case .pinArea: captureArea(.pin)
        case .capturePreviousArea: capturePreviousArea()
        case .pickColor: pickColor()
        case .reopenLast: reopenLast()
        }
    }

    // MARK: Capture flows

    func captureArea(_ purpose: Purpose) {
        guard !busy else { return }
        busy = true
        rememberFrontApp()
        Task {
            guard await ensurePermission() else { busy = false; return }
            do {
                let windows = ScreenCapturer.windowList()
                let frozen = try await ScreenCapturer.captureDisplays()
                let session = SelectionSession(frozen: frozen, windows: windows) { [weak self] result in
                    self?.selectionFinished(result, purpose: purpose)
                }
                self.session = session
                session.begin()
            } catch {
                busy = false
                report(error)
            }
        }
    }

    func captureScreen() {
        guard !busy else { return }
        busy = true
        rememberFrontApp()
        Task {
            defer { busy = false }
            guard await ensurePermission() else { return }
            do {
                let screen = NSScreen.withMouse ?? NSScreen.screens[0]
                guard let frozen = try await ScreenCapturer.captureDisplays(only: [screen]).first else { return }
                deliver(Capture(image: frozen.image, scale: frozen.scale), purpose: .edit)
            } catch {
                report(error)
            }
        }
    }

    /// Captures the same rectangle as last time, without showing the overlay.
    func capturePreviousArea() {
        guard let area = lastArea else { captureArea(.edit); return }
        guard !busy else { return }
        busy = true
        rememberFrontApp()
        Task {
            defer { busy = false }
            guard await ensurePermission() else { return }
            do {
                let screen = NSScreen.screens.first { $0.displayID == area.displayID } ?? NSScreen.screens[0]
                guard let frozen = try await ScreenCapturer.captureDisplays(only: [screen]).first else { return }
                let s = frozen.scale
                let px = CGRect(x: area.rect.minX * s, y: area.rect.minY * s,
                                width: area.rect.width * s, height: area.rect.height * s).integral
                guard let image = frozen.image.cropping(to: px) else { return }
                deliver(Capture(image: image, scale: s), purpose: .edit)
            } catch {
                report(error)
            }
        }
    }

    /// Eyedropper: click any pixel on screen to copy its hex color.
    func pickColor() {
        guard !busy else { return }
        busy = true
        rememberFrontApp()
        Task {
            guard await ensurePermission() else { busy = false; return }
            do {
                let frozen = try await ScreenCapturer.captureDisplays()
                let session = SelectionSession(frozen: frozen, windows: [], mode: .colorPicker) { [weak self] result in
                    guard let self else { return }
                    self.session = nil
                    self.busy = false
                    self.restoreFrontApp()
                    if case .color(let color) = result {
                        let hex = color.hexString
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(hex, forType: .string)
                        Toast.show(String(localized: "Color copied"), detail: hex, symbol: "eyedropper.full")
                    }
                }
                self.session = session
                session.begin()
            } catch {
                busy = false
                report(error)
            }
        }
    }

    func reopenLast() {
        guard let lastCapture else {
            Toast.show(String(localized: "No capture yet"), symbol: "photo.badge.exclamationmark")
            return
        }
        EditorWindowController.open(lastCapture)
    }

    func openImageFile() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let capture = Self.loadImage(at: url) else {
            Toast.show(String(localized: "Could not open the image"), symbol: "exclamationmark.triangle.fill")
            return
        }
        EditorWindowController.open(capture)
    }

    func editClipboardImage() {
        let pasteboard = NSPasteboard.general
        guard let image = NSImage(pasteboard: pasteboard),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            Toast.show(String(localized: "No image on the clipboard"), symbol: "doc.on.clipboard")
            return
        }
        let scale = image.size.width > 0 ? max(1, CGFloat(cg.width) / image.size.width) : 1
        EditorWindowController.open(Capture(image: cg, scale: scale))
    }

    static func loadImage(at url: URL) -> Capture? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let dpi = (props?[kCGImagePropertyDPIWidth] as? Double) ?? 72
        return Capture(image: image, scale: max(1, CGFloat(dpi / 72).rounded()))
    }

    // MARK: Results

    private func selectionFinished(_ result: SelectionResult, purpose: Purpose) {
        session = nil
        switch result {
        case .cancelled:
            busy = false
            restoreFrontApp()
        case .image(let capture):
            busy = false
            deliver(capture, purpose: purpose)
        case .area(let capture, let displayID, let rect):
            busy = false
            lastArea = (displayID, rect)
            deliver(capture, purpose: purpose)
        case .color:
            busy = false
        case .window(let id, let fallback):
            Task {
                let capture = (try? await ScreenCapturer.captureWindow(id)) ?? fallback
                busy = false
                deliver(capture, purpose: purpose)
            }
        }
    }

    private func deliver(_ capture: Capture, purpose: Purpose) {
        let settings = AppSettings.shared
        switch purpose {
        case .text:
            restoreFrontApp()
            Task { await copyRecognizedText(from: capture.image) }
        case .pin:
            lastCapture = capture
            CaptureHistory.shared.add(capture)
            playShutter()
            PinController.pin(capture)
            restoreFrontApp()
        case .edit:
            lastCapture = capture
            CaptureHistory.shared.add(capture)
            playShutter()
            var messages: [String] = []
            if settings.copyToClipboard {
                Exporter.copy(capture.image, scale: capture.scale)
                messages.append(String(localized: "Copied to clipboard"))
            }
            if settings.saveToFolder {
                do {
                    try Exporter.saveToFolder(capture.image, scale: capture.scale)
                    messages.append(String(localized: "Saved"))
                } catch {
                    report(error)
                }
            }
            switch settings.afterCapture {
            case .editor:
                EditorWindowController.open(capture)
            case .preview:
                restoreFrontApp()
                QuickPreview.show(capture)
            case .nothing:
                restoreFrontApp()
                if !messages.isEmpty { Toast.show(messages.joined(separator: " · "), symbol: "checkmark.circle.fill") }
            }
        }
    }

    func copyRecognizedText(from image: CGImage) async {
        // QR codes and barcodes win over plain text.
        if let codes = try? await DetectBarcodesRequest().perform(on: image),
           let payload = codes.compactMap(\.payloadString).first, !payload.isEmpty {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(payload, forType: .string)
            Toast.show(String(localized: "QR code copied"), detail: payload, symbol: "qrcode.viewfinder")
            return
        }
        do {
            var request = RecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            let observations = try await request.perform(on: image)
            let text = observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            guard !text.isEmpty else {
                Toast.show(String(localized: "No text found"), symbol: "text.magnifyingglass")
                return
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            let preview = text.count > 60 ? String(text.prefix(60)) + "…" : text
            Toast.show(String(localized: "Text copied"), detail: preview.replacingOccurrences(of: "\n", with: " "),
                       symbol: "text.viewfinder")
        } catch {
            report(error)
        }
    }

    // MARK: Helpers

    private func playShutter() {
        guard AppSettings.shared.playSound else { return }
        let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        let sound = NSSound(contentsOfFile: path, byReference: true) ?? NSSound(named: "Pop")
        sound?.play()
    }

    private func rememberFrontApp() {
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == getpid() ? nil : front
    }

    private func restoreFrontApp() {
        guard EditorWindowController.openEditors.isEmpty, !SettingsWindowController.shared.isVisible else { return }
        previousApp?.activate()
        previousApp = nil
    }

    private func ensurePermission() async -> Bool {
        // checkPermission already makes macOS show its own prompt once if access is missing.
        if await ScreenCapturer.checkPermission() { return true }
        showPermissionAlert()
        return false
    }

    private func showPermissionAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = String(localized: "Snipdot needs Screen Recording permission")
        alert.informativeText = String(localized: "Enable Snipdot in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen the app.")
        alert.addButton(withTitle: String(localized: "Open System Settings"))
        alert.addButton(withTitle: String(localized: "Relaunch"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: ScreenCapturer.openPrivacySettings()
        case .alertSecondButtonReturn: AppRelauncher.relaunch()
        default: break
        }
    }

    private func report(_ error: Error) {
        if ScreenCapturer.isPermissionError(error) { showPermissionAlert(); return }
        Toast.show(error.localizedDescription, symbol: "exclamationmark.triangle.fill")
    }
}
