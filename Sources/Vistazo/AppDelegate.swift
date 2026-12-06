import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Vistazo")
            image?.isTemplate = true
            button.image = image
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        HotKeyCenter.shared.handler = { CaptureCoordinator.shared.perform($0) }
        HotKeyCenter.shared.install()

        let defaults = UserDefaults.standard
        Task {
            let granted = await ScreenCapturer.checkPermission()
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
        menu.addItem(.separator())
        add(.reopenLast, #selector(reopenLast))
        menu.items.last?.isEnabled = CaptureCoordinator.shared.lastCapture != nil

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
        let about = NSMenuItem(title: String(localized: "About Vistazo"), action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Quit Vistazo"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func captureArea() { later { CaptureCoordinator.shared.captureArea(.edit) } }
    @objc private func captureScreen() { later { CaptureCoordinator.shared.captureScreen() } }
    @objc private func captureText() { later { CaptureCoordinator.shared.captureArea(.text) } }
    @objc private func pinArea() { later { CaptureCoordinator.shared.captureArea(.pin) } }
    @objc private func reopenLast() { CaptureCoordinator.shared.reopenLast() }
    @objc private func openImage() { CaptureCoordinator.shared.openImageFile() }
    @objc private func editClipboard() { CaptureCoordinator.shared.editClipboardImage() }
    @objc func openSettings() { SettingsWindowController.shared.show() }

    @objc func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: String(localized: "Free and open source screenshot tool.\ngithub.com/jesus0m/vistazo"),
                                         attributes: [.font: NSFont.systemFont(ofSize: 11),
                                                      .foregroundColor: NSColor.secondaryLabelColor]),
        ])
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
        appMenu.addItem(withTitle: String(localized: "About Vistazo"), action: #selector(AppDelegate.showAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "Settings…"), action: #selector(AppDelegate.openSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "Hide Vistazo"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: String(localized: "Quit Vistazo"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
