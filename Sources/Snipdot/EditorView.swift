import AppKit
import SwiftUI

struct EditorActions {
    var copy: () -> Void
    var save: () -> Void
    var saveAs: () -> Void
    var pin: () -> Void
    var recognizeText: () -> Void
    var dragItem: () -> NSItemProvider
}

struct EditorView: View {
    @Bindable var model: EditorModel
    let actions: EditorActions
    @Namespace private var toolNamespace

    var body: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)

            GeometryReader { geo in
                let content = model.contentSize
                let zoom = max(0.05, min(1, geo.size.width / content.width, geo.size.height / content.height))
                BackdropContainer(model: model, zoom: zoom) {
                    AnnotationCanvas(model: model, zoom: zoom, interactive: true)
                }
                .shadow(color: .black.opacity(model.backdrop == nil && model.frame == nil ? 0.22 : model.backdrop == nil ? 0 : 0.12), radius: 14, y: 5)
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .padding(EdgeInsets(top: 74, leading: 28, bottom: 86, trailing: 28))
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            VStack(spacing: 10) {
                toolBar
                if model.cropRect != nil { cropBar.transition(.move(edge: .top).combined(with: .opacity)) }
            }
            .padding(.top, 12)
            .animation(.snappy(duration: 0.25), value: model.cropRect != nil)
        }
        .overlay(alignment: .bottom) {
            bottomBar
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
    }

    // MARK: Tools

    private var toolBar: some View {
        HStack(spacing: 2) {
            ForEach(Array(Tool.groups.enumerated()), id: \.offset) { index, group in
                if index > 0 {
                    Divider().frame(height: 20).padding(.horizontal, 4)
                }
                ForEach(group) { tool in toolButton(tool) }
            }
        }
        .padding(5)
        .glassEffect(.regular, in: .capsule)
    }

    private func toolButton(_ tool: Tool) -> some View {
        let isOn = model.tool == tool
        return Button {
            withAnimation(.snappy(duration: 0.28)) { model.tool = tool }
        } label: {
            Image(systemName: tool.symbol)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 34, height: 34)
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .background {
                    if isOn {
                        Circle()
                            .fill(Color.accentColor.gradient)
                            .matchedGeometryEffect(id: "selectedTool", in: toolNamespace)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: "\(tool.title)  (\(String(tool.shortcutKey).uppercased()))"))
        .accessibilityLabel(Text(verbatim: tool.title))
    }

    private var cropBar: some View {
        HStack(spacing: 8) {
            Button("Cancel") { model.cancelCrop() }
                .buttonStyle(.glass)
            Button("Apply Crop") { model.applyCrop() }
                .buttonStyle(.glassProminent)
        }
        .controlSize(.large)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack(spacing: 10) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    if showsRedactStyles { redactPicker } else { palette }
                    widthPicker
                    frameMenu
                    backdropMenu
                }
            }
            Spacer(minLength: 8)
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 0) {
                        iconButton("arrow.uturn.backward", help: String(localized: "Undo (⌘Z)"), action: model.undo)
                            .disabled(!model.canUndo)
                        iconButton("arrow.uturn.forward", help: String(localized: "Redo (⇧⌘Z)"), action: model.redo)
                            .disabled(!model.canRedo)
                    }
                    .padding(.horizontal, 4)
                    .frame(height: 40)
                    .glassEffect(.regular, in: .capsule)

                    HStack(spacing: 0) {
                        iconButton("text.viewfinder", help: String(localized: "Copy text (OCR)"), action: actions.recognizeText)
                        iconButton("pin", help: String(localized: "Pin to screen (⌘P)"), action: actions.pin)
                        Menu {
                            Button("Save to Folder") { actions.save() }
                            Button("Save As…") { actions.saveAs() }
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 14, weight: .medium))
                                .frame(width: 34, height: 34)
                        } primaryAction: {
                            actions.save()
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help(Text("Save (⌘S) · Save As (⇧⌘S)"))
                        dragThumbnail
                    }
                    .padding(.horizontal, 4)
                    .frame(height: 40)
                    .glassEffect(.regular, in: .capsule)
                }
            }

            Button(action: actions.copy) {
                Label("Copy", systemImage: "doc.on.doc")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 6)
                    .frame(height: 28)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .help(Text("Copy to clipboard (⌘C)"))
        }
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: help))
    }

    private var dragThumbnail: some View {
        Image(decorative: model.baseImage, scale: model.scale)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: 30, height: 24)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
            .padding(.horizontal, 6)
            .onDrag { actions.dragItem() }
            .help(Text("Drag into any app"))
    }

    private var palette: some View {
        HStack(spacing: 7) {
            ForEach(Array(Palette.colors.enumerated()), id: \.offset) { _, color in
                let isOn = color == model.color
                Button {
                    model.color = color
                } label: {
                    Circle()
                        .fill(color)
                        .overlay(Circle().strokeBorder(.black.opacity(0.15), lineWidth: 0.5))
                        .frame(width: 18, height: 18)
                        .padding(3)
                        .overlay {
                            if isOn { Circle().strokeBorder(Color.primary.opacity(0.85), lineWidth: 2) }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
            Button {
                ColorPanelBridge.shared.open(initial: NSColor(model.color)) { model.color = Color(nsColor: $0) }
            } label: {
                Circle()
                    .fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .frame(width: 18, height: 18)
                    .padding(3)
                    .overlay {
                        if !Palette.colors.contains(model.color) {
                            Circle().strokeBorder(Color.primary.opacity(0.85), lineWidth: 2)
                        }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(Text("Custom color"))
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .glassEffect(.regular, in: .capsule)
    }

    private var showsRedactStyles: Bool {
        model.tool == .pixelate || model.tool == .blurBrush || (model.selected?.kind.isRedaction ?? false)
    }

    private var redactPicker: some View {
        HStack(spacing: 2) {
            ForEach(RedactStyle.allCases) { style in
                let isOn = model.redactStyle == style
                Button {
                    model.redactStyle = style
                } label: {
                    Label(style.title, systemImage: style.symbol)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background { if isOn { Capsule().fill(Color.accentColor.gradient) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 40)
        .glassEffect(.regular, in: .capsule)
    }

    private var widthPicker: some View {
        HStack(spacing: 2) {
            ForEach(Array(Palette.widths.enumerated()), id: \.offset) { index, width in
                let isOn = model.strokeWidth == width
                Button {
                    model.strokeWidth = width
                } label: {
                    Circle()
                        .fill(Color.primary)
                        .frame(width: CGFloat(5 + index * 4), height: CGFloat(5 + index * 4))
                        .frame(width: 28, height: 28)
                        .background { if isOn { Circle().fill(Color.primary.opacity(0.14)) } }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(Text(LocalizedStringKey(index == 0 ? "Thin" : index == 1 ? "Medium" : "Thick")))
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 40)
        .glassEffect(.regular, in: .capsule)
    }

    private var frameMenu: some View {
        Menu {
            Picker(selection: Binding(get: { model.frame }, set: { value in
                withAnimation(.snappy) { model.frame = value }
            })) {
                Text("No Frame").tag(FrameStyle?.none)
                Divider()
                ForEach(FrameStyle.allCases) { style in
                    Text(verbatim: style.title).tag(Optional(style))
                }
            } label: {
                Text("Frame")
            }
            .pickerStyle(.inline)
            if model.frame?.hasTitle == true {
                Divider()
                Button(model.frame?.isBrowser == true ? String(localized: "Edit Address…") : String(localized: "Edit Title…")) {
                    let browser = model.frame?.isBrowser == true
                    if let text = TextPrompt.ask(browser ? String(localized: "Address shown in the frame") : String(localized: "Title shown in the frame"),
                                                 initial: model.frameTitle,
                                                 placeholder: browser ? "example.com" : String(localized: "Untitled")) {
                        model.frameTitle = text
                    }
                }
            }
        } label: {
            Image(systemName: "macwindow")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 40, height: 40)
                .foregroundStyle(model.frame == nil ? Color.primary : Color.accentColor)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .glassEffect(.regular, in: .circle)
        .help(Text("Frame"))
    }

    private var backdropMenu: some View {
        Menu {
            Picker(selection: Binding(get: { model.backdrop }, set: { value in
                withAnimation(.snappy) { model.backdrop = value }
            })) {
                Text("No Background").tag(BackdropStyle?.none)
                Divider()
                ForEach(BackdropStyle.allCases) { style in
                    Text(verbatim: style.title).tag(Optional(style))
                }
            } label: {
                Text("Background")
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "photo.artframe")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 40, height: 40)
                .foregroundStyle(model.backdrop == nil ? Color.primary : Color.accentColor)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .glassEffect(.regular, in: .circle)
        .help(Text("Background"))
    }
}

/// Routes the shared system color panel to the editor's current color.
@MainActor
final class ColorPanelBridge: NSObject {
    static let shared = ColorPanelBridge()
    private var onChange: ((NSColor) -> Void)?

    func open(initial: NSColor, onChange: @escaping (NSColor) -> Void) {
        let panel = NSColorPanel.shared
        self.onChange = onChange
        panel.showsAlpha = false
        panel.color = initial
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        panel.orderFront(nil)
    }

    @objc private func colorChanged(_ sender: NSColorPanel) { onChange?(sender.color) }
}
