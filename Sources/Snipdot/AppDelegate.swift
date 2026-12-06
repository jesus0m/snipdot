import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Snipdot")
            image?.isTemplate = true
            button.image = image
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        HotKeyCenter.shared.handler = { CaptureCoordinator.shared.perform($0) }
        HotKeyCenter.shared.install()
        Updater.shared.start()

        let defaults = UserDefaults.standard
        Task {
            let granted = ScreenCapturer.hasPermission
            if !defaults.bool(forKey: "didOnboard") || !granted {
                defaults.set(true, forKey: "didOnboard")
                SettingsWindowController.shared.show()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { SettingsWindowController.shared.show() }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if let capture = CaptureCoordinator.loadImage(at: url) { EditorWindowController.open(capture) }
        }
    }

    // MARK: Status menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let shortcuts = AppSettings.shared.shortcuts

        func add(_ action: HotKeyAction, _ selector: Selector) {
            let item = NSMenuItem(title: action.title, action: selector, keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil)
            if let shortcut = shortcuts[action], !shortcut.menuKeyEquivalent.isEmpty {
                item.keyEquivalent = shortcut.menuKeyEquivalent
                item.keyEquivalentModifierMask = shortcut.nsModifiers
            }
            menu.addItem(item)
        }

        add(.captureArea, #selector(captureArea))
        add(.captureScreen, #selector(captureScreen))
        add(.captureText, #selector(captureText))
        add(.pinArea, #selector(pinArea))
        add(.capturePreviousArea, #selector(capturePreviousArea))
        add(.pickColor, #selector(pickColor))
        menu.addItem(.separator())
        add(.reopenLast, #selector(reopenLast))
        menu.items.last?.isEnabled = CaptureCoordinator.shared.lastCapture != nil

        let recentItem = NSMenuItem(title: String(localized: "Recent Captures"), action: nil, keyEquivalent: "")
        recentItem.image = NSImage(systemSymbolName: "photo.stack", accessibilityDescription: nil)
        let recentMenu = NSMenu()
        let recent = CaptureHistory.shared.items(limit: 10)
        let timeFormatter = DateFormatter()
        timeFormatter.dateStyle = .short
        timeFormatter.timeStyle = .short
        for url in recent {
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .now
            let item = NSMenuItem(title: timeFormatter.string(from: date), action: #selector(openRecent(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = url
            item.image = CaptureHistory.shared.thumbnail(for: url)
            recentMenu.addItem(item)
        }
        if recent.isEmpty {
            recentMenu.addItem(NSMenuItem(title: String(localized: "No captures yet"), action: nil, keyEquivalent: ""))
        } else {
            recentMenu.addItem(.separator())
            let reveal = recentMenu.addItem(withTitle: String(localized: "Show in Finder"), action: #selector(revealHistory), keyEquivalent: "")
            reveal.target = self
            let clear = recentMenu.addItem(withTitle: String(localized: "Clear History"), action: #selector(clearHistory), keyEquivalent: "")
            clear.target = self
        }
        recentItem.submenu = recentMenu
        menu.addItem(recentItem)

        let open = NSMenuItem(title: String(localized: "Open Image…"), action: #selector(openImage), keyEquivalent: "")
        open.target = self
        open.image = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)
        menu.addItem(open)
        let paste = NSMenuItem(title: String(localized: "Edit Clipboard Image"), action: #selector(editClipboard), keyEquivalent: "")
        paste.target = self
        paste.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil)
        menu.addItem(paste)

        menu.addItem(.separator())
        let settings = NSMenuItem(title: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let updates = NSMenuItem(title: String(localized: "Check for Updates…"), action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        menu.addItem(updates)
        let about = NSMenuItem(title: String(localized: "About Snipdot"), action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        let support = NSMenuItem(title: String(localized: "Support Snipdot on Ko-fi ☕️"), action: #selector(openKofi), keyEquivalent: "")
        support.target = self
        menu.addItem(support)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Quit Snipdot"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func captureArea() { later { CaptureCoordinator.shared.captureArea(.edit) } }
    @objc private func captureScreen() { later { CaptureCoordinator.shared.captureScreen() } }
    @objc private func captureText() { later { CaptureCoordinator.shared.captureArea(.text) } }
    @objc private func pinArea() { later { CaptureCoordinator.shared.captureArea(.pin) } }
    @objc private func capturePreviousArea() { later { CaptureCoordinator.shared.capturePreviousArea() } }
    @objc private func pickColor() { later { CaptureCoordinator.shared.pickColor() } }
    @objc private func checkForUpdates() { Task { await Updater.shared.check(userInitiated: true) } }
    @objc func openKofi() { NSWorkspace.shared.open(Links.kofi) }
    @objc private func revealHistory() { NSWorkspace.shared.open(CaptureHistory.shared.folder) }
    @objc private func clearHistory() { CaptureHistory.shared.clear() }
    @objc private func openRecent(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL, let capture = CaptureCoordinator.loadImage(at: url) else { return }
        EditorWindowController.open(capture)
    }
    @objc private func reopenLast() { CaptureCoordinator.shared.reopenLast() }
    @objc private func openImage() { CaptureCoordinator.shared.openImageFile() }
    @objc private func editClipboard() { CaptureCoordinator.shared.editClipboardImage() }
    @objc func openSettings() { SettingsWindowController.shared.show() }

    @objc func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: Self.aboutCredits,
        ])
    }

    private static var aboutCredits: NSAttributedString {
        let body: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]
        let text = NSMutableAttributedString(string: String(localized: "Free and open source screenshot tool.") + "\n", attributes: body)
        text.append(NSAttributedString(string: "GitHub", attributes: body.merging([.link: Links.github]) { $1 }))
        text.append(NSAttributedString(string: "  ·  ", attributes: body))
        text.append(NSAttributedString(string: String(localized: "Buy me a coffee on Ko-fi ☕️"),
                                       attributes: body.merging([.link: Links.kofi]) { $1 }))
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: text.length))
        return text
    }

    /// Let the status menu close before the screen is frozen.
    private func later(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { work() }
    }
}

@MainActor
enum MainMenu {
    static func install() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: String(localized: "About Snipdot"), action: #selector(AppDelegate.showAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "Settings…"), action: #selector(AppDelegate.openSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "Hide Snipdot"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: String(localized: "Quit Snipdot"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: String(localized: "Edit"))
        editMenu.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: String(localized: "Window"))
        windowMenu.addItem(withTitle: String(localized: "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: String(localized: "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }
}

enum Links {
    static let github = URL(string: "https://github.com/jesus0m/snipdot")!
    static let kofi = URL(string: "https://ko-fi.com/olivathedev")!
}
