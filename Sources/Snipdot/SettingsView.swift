import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView())
            let window = NSWindow(contentViewController: host)
            window.title = String(localized: "Snipdot Settings")
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.setContentSize(NSSize(width: 540, height: 660))
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        AppActivation.refresh()
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { AppActivation.refresh() }
    }
}

struct SettingsView: View {
    @Bindable private var settings = AppSettings.shared
    @State private var hasPermission = ScreenCapturer.hasPermission
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        Form {
            if !hasPermission { permissionSection }

            Section("Shortcuts") {
                ForEach(HotKeyAction.allCases) { action in
                    LabeledContent {
                        ShortcutRecorder(action: action)
                    } label: {
                        Label(action.title, systemImage: action.symbol)
                    }
                }
            }

            Section("After capturing") {
                Picker("Then show", selection: $settings.afterCapture) {
                    ForEach(AfterCaptureAction.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                Toggle("Copy to clipboard", isOn: $settings.copyToClipboard)
                Toggle("Save to folder", isOn: $settings.saveToFolder)
                Toggle("Play shutter sound", isOn: $settings.playSound)
                Toggle("Close the editor after copying", isOn: $settings.closeAfterCopy)
            }

            Section("Saving") {
                LabeledContent("Folder") {
                    HStack(spacing: 8) {
                        Text(verbatim: (settings.saveFolderPath as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Choose…", action: chooseFolder)
                    }
                }
                Picker("Format", selection: $settings.format) {
                    ForEach(ImageFormat.allCases) { Text(verbatim: $0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("General") {
                Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                LabeledContent {
                    Button("Check Now") { Task { await Updater.shared.check(userInitiated: true) } }
                } label: {
                    Toggle("Check for updates automatically", isOn: Binding(get: { settings.checkUpdates }, set: {
                        settings.checkUpdates = $0
                        Updater.shared.start()
                    }))
                }
            }

            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: "Snipdot \(version)").font(.headline)
                        Text("Free and open source. No accounts, no tracking.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            Link(destination: Links.github) { Text(verbatim: "GitHub") }
                            Link(destination: Links.kofi) { Text("Buy me a coffee on Ko-fi ☕️") }
                        }
                        .font(.callout)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 500, minHeight: 560)
        .onReceive(timer) { _ in
            // Only the silent check here: ScreenCaptureKit calls would re-open the system prompt in a loop.
            if !hasPermission { hasPermission = ScreenCapturer.hasPermission }
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private var permissionSection: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Screen Recording permission needed").font(.headline)
                    Text("Snipdot captures your screen locally. Nothing leaves your Mac. After enabling it, relaunch the app.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Grant Access") {
                            ScreenCapturer.requestPermission()
                            ScreenCapturer.openPrivacySettings()
                        }
                        .buttonStyle(.glassProminent)
                        Button("Relaunch", action: relaunch)
                            .buttonStyle(.glass)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = settings.saveFolder
        if panel.runModal() == .OK, let url = panel.url {
            settings.saveFolderPath = url.path
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Toast.show(error.localizedDescription, symbol: "exclamationmark.triangle.fill")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func relaunch() { AppRelauncher.relaunch() }
}

/// Click, then press the key combination you want.
struct ShortcutRecorder: View {
    let action: HotKeyAction
    @Bindable private var settings = AppSettings.shared
    @State private var recording = false
    @State private var monitor: Any?

    private var shortcut: Shortcut? { settings.shortcuts[action] }
    private var failed: Bool { HotKeyCenter.shared.failed.contains(action) }

    var body: some View {
        HStack(spacing: 6) {
            if failed && !recording {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help(Text("This shortcut is already used by another app"))
            }
            Button(action: toggle) {
                Group {
                    if recording {
                        Text("Press keys…").foregroundStyle(Color.accentColor)
                    } else if let shortcut {
                        Text(verbatim: shortcut.display).monospaced()
                    } else {
                        Text("Record Shortcut").foregroundStyle(.secondary)
                    }
                }
                .frame(minWidth: 110)
            }
            .buttonStyle(.glass)
            if shortcut != nil && !recording {
                Button {
                    settings.shortcuts[action] = nil
                    HotKeyCenter.shared.reload()
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(Text("Remove shortcut"))
            }
        }
        .onDisappear(perform: stop)
    }

    private func toggle() { recording ? stop() : start() }

    private func start() {
        recording = true
        HotKeyCenter.shared.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stop(); return nil }
            if event.keyCode == 51 || event.keyCode == 117 {
                settings.shortcuts[action] = nil
                stop()
                return nil
            }
            let candidate = Shortcut(event: event)
            guard candidate.isValidGlobalShortcut else { NSSound.beep(); return nil }
            for (other, value) in settings.shortcuts where value == candidate && other != action {
                settings.shortcuts[other] = nil
            }
            settings.shortcuts[action] = candidate
            stop()
            return nil
        }
    }

    private func stop() {
        guard recording else { return }
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        HotKeyCenter.shared.resume()
    }
}

@MainActor
enum AppRelauncher {
    static func relaunch() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", path]
        try? task.run()
        NSApp.terminate(nil)
    }
}
