import AppKit
import SwiftUI

/// Mockup frames drawn around a capture: a macOS-style window, a generic browser, or a generic phone.
/// Everything is drawn in code (no third-party artwork).
enum FrameStyle: String, CaseIterable, Identifiable {
    case window, windowDark, browser, browserDark, phone

    var id: String { rawValue }

    var title: String {
        switch self {
        case .window: String(localized: "Window")
        case .windowDark: String(localized: "Window (Dark)")
        case .browser: String(localized: "Browser")
        case .browserDark: String(localized: "Browser (Dark)")
        case .phone: String(localized: "Phone")
        }
    }

    var isDark: Bool { self == .windowDark || self == .browserDark }
    var isBrowser: Bool { self == .browser || self == .browserDark }
    var hasTitle: Bool { self != .phone }

    static let windowBar: CGFloat = 28
    static let browserBar: CGFloat = 44

    static func phoneBezel(for size: CGSize) -> CGFloat {
        (max(10, min(size.width, size.height) * 0.035)).rounded()
    }

    /// Space the frame adds around the image, in points at 100 % zoom.
    func insets(for imageSize: CGSize) -> EdgeInsets {
        switch self {
        case .window, .windowDark: return EdgeInsets(top: Self.windowBar, leading: 0, bottom: 0, trailing: 0)
        case .browser, .browserDark: return EdgeInsets(top: Self.browserBar, leading: 0, bottom: 0, trailing: 0)
        case .phone:
            let b = Self.phoneBezel(for: imageSize)
            return EdgeInsets(top: b, leading: b, bottom: b, trailing: b)
        }
    }
}

/// Wraps the canvas in the chosen frame. `zoom` scales the chrome together with the image.
struct FrameChrome<Content: View>: View {
    let style: FrameStyle
    let title: String
    let imageSize: CGSize
    let zoom: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        switch style {
        case .phone: phone
        default: window
        }
    }

    // MARK: Window / browser

    private var barColor: Color { style.isDark ? Color(white: 0.17) : Color(white: 0.93) }
    private var textColor: Color { style.isDark ? Color(white: 0.85) : Color(white: 0.25) }

    private var window: some View {
        VStack(spacing: 0) {
            Group {
                if style.isBrowser { browserBar } else { windowBar }
            }
            .frame(width: imageSize.width * zoom)
            content
        }
        .background(barColor)
        .clipShape(RoundedRectangle(cornerRadius: 11 * zoom, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11 * zoom, style: .continuous)
                .strokeBorder(style.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.12), lineWidth: max(0.5, zoom))
        }
    }

    private var trafficLights: some View {
        HStack(spacing: 8 * zoom) {
            ForEach([Color(red: 1, green: 0.37, blue: 0.34),
                     Color(red: 1, green: 0.74, blue: 0.18),
                     Color(red: 0.16, green: 0.78, blue: 0.25)], id: \.self) { color in
                Circle()
                    .fill(color)
                    .overlay(Circle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5 * zoom))
                    .frame(width: 12 * zoom, height: 12 * zoom)
            }
        }
    }

    private var windowBar: some View {
        ZStack {
            Text(verbatim: title)
                .font(.system(size: 13 * zoom, weight: .semibold))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .padding(.horizontal, 80 * zoom)
            HStack {
                trafficLights
                Spacer()
            }
            .padding(.leading, 12 * zoom)
        }
        .frame(height: FrameStyle.windowBar * zoom)
    }

    private var browserBar: some View {
        let fieldWidth = min(imageSize.width * 0.55, 520) * zoom
        return ZStack {
            HStack(spacing: 14 * zoom) {
                trafficLights
                HStack(spacing: 10 * zoom) {
                    Image(systemName: "chevron.left")
                    Image(systemName: "chevron.right").opacity(0.4)
                }
                .font(.system(size: 13 * zoom, weight: .semibold))
                .foregroundStyle(textColor.opacity(0.7))
                Spacer()
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12 * zoom, weight: .semibold))
                    .foregroundStyle(textColor.opacity(0.6))
            }
            .padding(.horizontal, 14 * zoom)
            HStack(spacing: 6 * zoom) {
                Image(systemName: "lock.fill").font(.system(size: 10 * zoom, weight: .semibold))
                Text(verbatim: title).font(.system(size: 12.5 * zoom)).lineLimit(1)
            }
            .foregroundStyle(textColor)
            .padding(.horizontal, 12 * zoom)
            .frame(width: fieldWidth, height: 28 * zoom)
            .background(style.isDark ? Color(white: 0.26) : Color.white, in: Capsule())
            .overlay(Capsule().strokeBorder(.black.opacity(style.isDark ? 0 : 0.06), lineWidth: 0.5 * zoom))
            // Only drawn when it fits without overlapping the buttons.
            .opacity(imageSize.width >= 360 ? 1 : 0)
        }
        .frame(height: FrameStyle.browserBar * zoom)
    }

    // MARK: Phone

    private var phone: some View {
        let bezel = FrameStyle.phoneBezel(for: imageSize) * zoom
        let w = imageSize.width * zoom
        let screenRadius = min(imageSize.width, imageSize.height) * 0.11 * zoom
        let outerRadius = screenRadius + bezel
        return content
            .clipShape(RoundedRectangle(cornerRadius: screenRadius, style: .continuous))
            .overlay(alignment: .top) {
                Capsule()
                    .fill(.black)
                    .frame(width: w * 0.3, height: max(8 * zoom, w * 0.085))
                    .padding(.top, w * 0.03)
            }
            .padding(bezel)
            .background {
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.06)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color(white: 0.55), Color(white: 0.25), Color(white: 0.5)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: max(1, bezel * 0.18))
            }
    }
}

/// Small modal prompt used to edit a frame's title or address.
@MainActor
enum TextPrompt {
    static func ask(_ message: String, initial: String, placeholder: String) -> String? {
        let alert = NSAlert()
        alert.messageText = message
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = initial
        field.placeholderString = placeholder
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "OK"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }
}
