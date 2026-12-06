import AppKit
import Carbon.HIToolbox
import Observation
import SwiftUI

/// A global keyboard shortcut stored with Carbon key code and modifier flags.
struct Shortcut: Codable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init(event: NSEvent) {
        keyCode = UInt32(event.keyCode)
        modifiers = Shortcut.carbonModifiers(from: event.modifierFlags)
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.control) { m |= UInt32(controlKey) }
        return m
    }

    var nsModifiers: NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        if modifiers & UInt32(cmdKey) != 0 { f.insert(.command) }
        if modifiers & UInt32(shiftKey) != 0 { f.insert(.shift) }
        if modifiers & UInt32(optionKey) != 0 { f.insert(.option) }
        if modifiers & UInt32(controlKey) != 0 { f.insert(.control) }
        return f
    }

    var modifierSymbols: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s
    }

    var keyName: String { KeyNames.name(for: UInt16(keyCode)) }
    var display: String { modifierSymbols + keyName }

    /// Key equivalent usable in an NSMenuItem (empty when the key has no simple character).
    var menuKeyEquivalent: String {
        let name = keyName
        return name.count == 1 ? name.lowercased() : ""
    }

    var isValidGlobalShortcut: Bool {
        let hasModifier = modifiers & UInt32(cmdKey | optionKey | controlKey) != 0
        return hasModifier || KeyNames.isFunctionKey(UInt16(keyCode))
    }
}

enum KeyNames {
    private static let special: [UInt16: String] = [
        UInt16(kVK_Return): "↩", UInt16(kVK_Tab): "⇥", UInt16(kVK_Space): "Space",
        UInt16(kVK_Delete): "⌫", UInt16(kVK_Escape): "⎋", UInt16(kVK_ForwardDelete): "⌦",
        UInt16(kVK_LeftArrow): "←", UInt16(kVK_RightArrow): "→", UInt16(kVK_DownArrow): "↓",
        UInt16(kVK_UpArrow): "↑", UInt16(kVK_Home): "↖", UInt16(kVK_End): "↘",
        UInt16(kVK_PageUp): "⇞", UInt16(kVK_PageDown): "⇟",
        UInt16(kVK_F1): "F1", UInt16(kVK_F2): "F2", UInt16(kVK_F3): "F3", UInt16(kVK_F4): "F4",
        UInt16(kVK_F5): "F5", UInt16(kVK_F6): "F6", UInt16(kVK_F7): "F7", UInt16(kVK_F8): "F8",
        UInt16(kVK_F9): "F9", UInt16(kVK_F10): "F10", UInt16(kVK_F11): "F11", UInt16(kVK_F12): "F12",
        UInt16(kVK_F13): "F13", UInt16(kVK_F14): "F14", UInt16(kVK_F15): "F15", UInt16(kVK_F16): "F16",
        UInt16(kVK_F17): "F17", UInt16(kVK_F18): "F18", UInt16(kVK_F19): "F19", UInt16(kVK_F20): "F20",
    ]

    static func isFunctionKey(_ code: UInt16) -> Bool {
        special[code]?.hasPrefix("F") == true && special[code]!.count > 1
    }

    static func name(for code: UInt16) -> String {
        if let s = special[code] { return s }
        return translate(code) ?? "#\(code)"
    }

    private static func translate(_ code: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        return data.withUnsafeBytes { raw -> String? in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            var deadKeys: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var length = 0
            let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, 4, &length, &chars)
            guard status == noErr, length > 0 else { return nil }
            return String(utf16CodeUnits: chars, count: length).uppercased()
        }
    }
}

enum HotKeyAction: String, CaseIterable, Identifiable, Codable {
    case captureArea, captureScreen, captureText, pinArea, capturePreviousArea, pickColor, reopenLast

    var id: String { rawValue }

    var title: String {
        switch self {
        case .captureArea: String(localized: "Capture Area")
        case .captureScreen: String(localized: "Capture Screen")
        case .captureText: String(localized: "Capture Text (OCR)")
        case .pinArea: String(localized: "Capture & Pin")
        case .capturePreviousArea: String(localized: "Capture Previous Area")
        case .pickColor: String(localized: "Pick Color")
        case .reopenLast: String(localized: "Reopen Last Capture")
        }
    }

    var symbol: String {
        switch self {
        case .captureArea: "viewfinder"
        case .captureScreen: "display"
        case .captureText: "text.viewfinder"
        case .pinArea: "pin"
        case .capturePreviousArea: "arrow.counterclockwise.square"
        case .pickColor: "eyedropper"
        case .reopenLast: "clock.arrow.circlepath"
        }
    }

    var carbonID: UInt32 { UInt32((HotKeyAction.allCases.firstIndex(of: self) ?? 0) + 1) }

    static let defaultShortcuts: [HotKeyAction: Shortcut] = [
        .captureArea: Shortcut(keyCode: UInt32(kVK_ANSI_2), modifiers: UInt32(cmdKey | shiftKey)),
        .captureScreen: Shortcut(keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(cmdKey | shiftKey)),
        .captureText: Shortcut(keyCode: UInt32(kVK_ANSI_7), modifiers: UInt32(cmdKey | shiftKey)),
    ]
}

/// Registers system-wide hot keys through Carbon (no Accessibility permission needed).
@MainActor
@Observable
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private(set) var failed: Set<HotKeyAction> = []
    @ObservationIgnored var handler: ((HotKeyAction) -> Void)?
    @ObservationIgnored private var refs: [EventHotKeyRef] = []
    @ObservationIgnored private var installed = false
    @ObservationIgnored private var suspendCount = 0
    private let signature: OSType = 0x534E_5044 // "SNPD"

    func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            if status == noErr {
                let id = hotKeyID.id
                DispatchQueue.main.async { HotKeyCenter.shared.fire(id) }
            }
            return noErr
        }, 1, &spec, nil, nil)
        reload()
    }

    private func fire(_ id: UInt32) {
        guard let action = HotKeyAction.allCases.first(where: { $0.carbonID == id }) else { return }
        handler?(action)
    }

    /// Temporarily disables hot keys (used while recording a new shortcut).
    func suspend() { suspendCount += 1; reload() }
    func resume() { suspendCount = max(0, suspendCount - 1); reload() }

    func reload() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        var failures: Set<HotKeyAction> = []
        guard suspendCount == 0 else { return }
        for (action, shortcut) in AppSettings.shared.shortcuts {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
                                             EventHotKeyID(signature: signature, id: action.carbonID),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { failures.insert(action) }
        }
        failed = failures
    }
}
