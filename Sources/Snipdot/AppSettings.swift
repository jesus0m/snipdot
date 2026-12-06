import AppKit
import Observation
import UniformTypeIdentifiers

enum ImageFormat: String, CaseIterable, Identifiable {
    case png, jpeg
    var id: String { rawValue }
    var fileExtension: String { self == .png ? "png" : "jpg" }
    var utType: UTType { self == .png ? .png : .jpeg }
    var label: String { self == .png ? "PNG" : "JPEG" }
}

@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    @ObservationIgnored private let defaults = UserDefaults.standard

    private enum Key {
        static let openEditor = "openEditor"
        static let copyToClipboard = "copyToClipboard"
        static let saveToFolder = "saveToFolder"
        static let playSound = "playSound"
        static let closeAfterCopy = "closeAfterCopy"
        static let format = "imageFormat"
        static let folder = "saveFolder"
        static let shortcuts = "shortcuts"
    }

    var openEditor: Bool { didSet { defaults.set(openEditor, forKey: Key.openEditor) } }
    var copyToClipboard: Bool { didSet { defaults.set(copyToClipboard, forKey: Key.copyToClipboard) } }
    var saveToFolder: Bool { didSet { defaults.set(saveToFolder, forKey: Key.saveToFolder) } }
    var playSound: Bool { didSet { defaults.set(playSound, forKey: Key.playSound) } }
    var closeAfterCopy: Bool { didSet { defaults.set(closeAfterCopy, forKey: Key.closeAfterCopy) } }
    var format: ImageFormat { didSet { defaults.set(format.rawValue, forKey: Key.format) } }
    var saveFolderPath: String { didSet { defaults.set(saveFolderPath, forKey: Key.folder) } }
    var shortcuts: [HotKeyAction: Shortcut] {
        didSet {
            let dict = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
            defaults.set(try? JSONEncoder().encode(dict), forKey: Key.shortcuts)
        }
    }

    var saveFolder: URL {
        URL(fileURLWithPath: (saveFolderPath as NSString).expandingTildeInPath, isDirectory: true)
    }

    private init() {
        defaults.register(defaults: [
            Key.openEditor: true,
            Key.copyToClipboard: true,
            Key.saveToFolder: false,
            Key.playSound: true,
            Key.closeAfterCopy: false,
            Key.format: ImageFormat.png.rawValue,
            Key.folder: "~/Desktop",
        ])
        openEditor = defaults.bool(forKey: Key.openEditor)
        copyToClipboard = defaults.bool(forKey: Key.copyToClipboard)
        saveToFolder = defaults.bool(forKey: Key.saveToFolder)
        playSound = defaults.bool(forKey: Key.playSound)
        closeAfterCopy = defaults.bool(forKey: Key.closeAfterCopy)
        format = ImageFormat(rawValue: defaults.string(forKey: Key.format) ?? "") ?? .png
        saveFolderPath = defaults.string(forKey: Key.folder) ?? "~/Desktop"

        if let data = defaults.data(forKey: Key.shortcuts),
           let dict = try? JSONDecoder().decode([String: Shortcut].self, from: data) {
            shortcuts = Dictionary(uniqueKeysWithValues: dict.compactMap { key, value in
                HotKeyAction(rawValue: key).map { ($0, value) }
            })
        } else {
            shortcuts = HotKeyAction.defaultShortcuts
        }
    }
}
