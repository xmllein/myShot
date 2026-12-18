import AppKit
import SwiftUI

// The row of annotation options (size, opacity, colors, and each tool's own choices) shared by the
// capture toolbar and the pin's annotation bar, so both offer the same options for every tool.

/// The annotation style a toolbar holds. The capture toolbar and the pin's bar both adopt it, so
/// `AnnotationOptionsPanel` can show and change either one.
protocol AnnotationOptionsModel: ObservableObject {
    var selectedColor: FfiRgbaColor { get set }
    var strokeWidth: Float { get set }
    var fontSize: Float { get set }
    /// Opacity of strokes, text, and step numbers.
    var opacity: Float { get set }
    var mosaicBlockSize: UInt32 { get set }
    var mosaicMode: MosaicMode { get set }
    var mosaicOpacity: Float { get set }
    var curvedArrow: Bool { get set }
    var roundedRect: Bool { get set }
    var textBold: Bool { get set }
    var textBackground: Bool { get set }
}

extension AnnotationOptionsModel {
    /// The selected color is one the user mixed, not one of the palette's.
    var isCustomColor: Bool {
        !FfiRgbaColor.annotationPalette.contains(selectedColor)
    }

    /// Corner radius for a new rectangle: rounded or square, as chosen in the options row.
    var rectCornerRadius: Float {
        roundedRect ? AnnotationStyleMemory.roundedRectRadius : 0
    }

    /// The style a new stroke, arrow, text, or step number is drawn with.
    var annotationStyle: FfiAnnotationStyle {
        FfiAnnotationStyle(
            color: selectedColor,
            stroke_width: strokeWidth,
            font_size: fontSize,
            opacity: opacity,
            curved_arrow: curvedArrow,
            text_bold: textBold,
            text_background: textBackground
        )
    }
}

/// Which controls the options row shows for a tool. A slider that changes nothing reads as broken,
/// so a step number (a fixed-size disc) has no size slider and a highlight (a fixed see-through
/// fill) has no sliders at all.
struct AnnotationOptionsLayout: Equatable {
    var showsFontSize = false
    var showsMosaicSliders = false
    var showsStrokeWidth = false
    var showsOpacity = false
    var showsPalette = false
    var showsMosaicMode = false
    var showsCurvedArrow = false
    var showsRoundedRect = false
    var showsTextStyle = false

    /// Font size presets offered under the text size slider.
    static let textSizePresets: [Float] = [14, 20, 28, 40]

    init(tool: AnnotationToolKind) {
        switch tool {
        case .select:
            break
        case .rect:
            showsStrokeWidth = true
            showsOpacity = true
            showsPalette = true
            showsRoundedRect = true
        case .ellipse, .freehand:
            showsStrokeWidth = true
            showsOpacity = true
            showsPalette = true
        case .arrow:
            showsStrokeWidth = true
            showsOpacity = true
            showsPalette = true
            showsCurvedArrow = true
        case .mosaic:
            showsMosaicSliders = true
            showsMosaicMode = true
        case .highlight:
            showsPalette = true
        case .text:
            showsFontSize = true
            showsPalette = true
            showsTextStyle = true
        case .counter:
            showsOpacity = true
            showsPalette = true
        }
    }

    var showsSliders: Bool {
        showsFontSize || showsMosaicSliders || showsStrokeWidth || showsOpacity
    }

    var showsToolOptions: Bool {
        showsMosaicMode || showsCurvedArrow || showsRoundedRect || showsTextStyle
    }

    /// Nothing to show, so the row stays closed.
    var isEmpty: Bool {
        !showsSliders && !showsPalette && !showsToolOptions
    }
}

extension AnnotationToolKind {
    /// The key that picks this tool while annotating, in the capture overlay and in a pin.
    var shortcutKey: String {
        switch self {
        case .select: return "V"
        case .rect: return "R"
        case .ellipse: return "E"
        case .arrow: return "A"
        case .freehand: return "P"
        case .mosaic: return "M"
        case .highlight: return "H"
        case .text: return "X"
        case .counter: return "N"
        }
    }

    /// The tool a typed key picks, ignoring case; nil for any other key.
    init?(shortcutKey: String) {
        let key = shortcutKey.uppercased()
        guard let tool = AnnotationToolKind.allCases.first(where: { $0.shortcutKey == key }) else { return nil }
        self = tool
    }
}

// MARK: - Options Row

struct AnnotationOptionsPanel<Model: AnnotationOptionsModel>: View {
    @ObservedObject var model: Model
    /// The tool whose options are shown.
    let tool: AnnotationToolKind
    let onPickCustomColor: () -> Void
    /// Deletes the selected annotation; the row shows a trash button when set.
    let onDelete: (() -> Void)?

    /// Width of the labels in front of the sliders, so the sliders line up.
    private let sliderLabelWidth: CGFloat = 50

    init(
        model: Model,
        tool: AnnotationToolKind,
        onPickCustomColor: @escaping () -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        _model = ObservedObject(wrappedValue: model)
        self.tool = tool
        self.onPickCustomColor = onPickCustomColor
        self.onDelete = onDelete
    }

    var body: some View {
        let layout = AnnotationOptionsLayout(tool: tool)
        return HStack(spacing: 12) {
            // 1. Sliders (Size / Font Size + Opacity)
            if layout.showsSliders {
                VStack(alignment: .leading, spacing: 6) {
                    if layout.showsFontSize {
                        sliderRow(
                            title: L10n.t("字号", "Size"),
                            value: Binding(
                                get: { Double(model.fontSize) },
                                set: { model.fontSize = Float($0.rounded()) }
                            ),
                            range: Double(AnnotationStyleMemory.fontSizeRange.lowerBound)...Double(AnnotationStyleMemory.fontSizeRange.upperBound),
                            valueText: "\(Int(model.fontSize.rounded()))"
                        )
                        fontSizePresets
                    }
                    if layout.showsMosaicSliders {
                        sliderRow(
                            title: L10n.t("大小", "Size"),
                            value: Binding(
                                get: { Double(model.mosaicBlockSize) },
                                set: { model.mosaicBlockSize = UInt32($0.rounded()) }
                            ),
                            range: Double(AnnotationStyleMemory.mosaicBlockSizeRange.lowerBound)...Double(AnnotationStyleMemory.mosaicBlockSizeRange.upperBound),
                            valueText: "\(model.mosaicBlockSize)"
                        )
                        sliderRow(
                            title: L10n.t("不透明度", "Opacity"),
                            value: Binding(
                                get: { Double(model.mosaicOpacity) },
                                set: { model.mosaicOpacity = Float($0) }
                            ),
                            range: 0.2...1.0,
                            valueText: "\(Int((model.mosaicOpacity * 100).rounded()))%"
                        )
                    }
                    if layout.showsStrokeWidth {
                        sliderRow(
                            title: L10n.t("大小", "Size"),
                            value: Binding(
                                get: { Double(model.strokeWidth) },
                                set: { model.strokeWidth = Float($0.rounded()) }
                            ),
                            range: Double(AnnotationStyleMemory.strokeWidthRange.lowerBound)...Double(AnnotationStyleMemory.strokeWidthRange.upperBound),
                            valueText: "\(Int(model.strokeWidth.rounded()))"
                        )
                    }
                    if layout.showsOpacity {
                        sliderRow(
                            title: L10n.t("不透明度", "Opacity"),
                            value: Binding(
                                get: { Double(model.opacity) },
                                set: { model.opacity = Float($0) }
                            ),
                            range: 0.2...1.0,
                            valueText: "\(Int((model.opacity * 100).rounded()))%"
                        )
                    }
                }
            }

            // 2. Compact 2x5 color palette and the custom color button (none for Mosaic)
            if layout.showsPalette {
                if layout.showsSliders {
                    divider
                }
                HStack(spacing: 4) {
                    VStack(spacing: 2) {
                        colorRow(Array(FfiRgbaColor.annotationPalette.prefix(5)))
                        colorRow(Array(FfiRgbaColor.annotationPalette.dropFirst(5)))
                    }
                    CustomColorButton(
                        color: model.isCustomColor ? model.selectedColor : nil,
                        action: onPickCustomColor
                    )
                }
            }

            // 3. Tool-specific options
            if layout.showsToolOptions {
                divider
                toolOptions(layout)
            }

            if let onDelete {
                divider
                ToolbarIconButton(
                    symbol: "trash",
                    isSelected: false,
                    activeColor: Color.red,
                    disabled: false,
                    help: L10n.t("删除标注 (Delete)", "Delete Annotation (Delete)"),
                    action: onDelete
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(FloatingBarStyle.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.34), radius: 12, y: 5)
    }

    @ViewBuilder
    private func toolOptions(_ layout: AnnotationOptionsLayout) -> some View {
        if layout.showsMosaicMode {
            VStack(alignment: .leading, spacing: 4) {
                SubPanelOptionButton(
                    title: L10n.t("马赛克", "Mosaic"),
                    isSelected: model.mosaicMode == .pixelate,
                    isRadio: true
                ) {
                    model.mosaicMode = .pixelate
                }
                SubPanelOptionButton(
                    title: L10n.t("毛玻璃", "Frosted"),
                    isSelected: model.mosaicMode == .frostedGlass,
                    isRadio: true
                ) {
                    model.mosaicMode = .frostedGlass
                }
            }
        } else if layout.showsCurvedArrow {
            SubPanelOptionButton(
                title: L10n.t("曲线箭头", "Curved Arrow"),
                isSelected: model.curvedArrow,
                isRadio: false
            ) {
                model.curvedArrow.toggle()
            }
        } else if layout.showsRoundedRect {
            SubPanelOptionButton(
                title: L10n.t("圆角", "Rounded"),
                isSelected: model.roundedRect,
                isRadio: false
            ) {
                model.roundedRect.toggle()
            }
        } else if layout.showsTextStyle {
            VStack(alignment: .leading, spacing: 4) {
                SubPanelOptionButton(
                    title: L10n.t("粗体", "Bold"),
                    isSelected: model.textBold,
                    isRadio: false
                ) {
                    model.textBold.toggle()
                }
                SubPanelOptionButton(
                    title: L10n.t("文字底色", "Background"),
                    isSelected: model.textBackground,
                    isRadio: false
                ) {
                    model.textBackground.toggle()
                }
            }
        }
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        valueText: String
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: sliderLabelWidth, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.mini)
                .frame(width: 96)
                .accessibilityLabel(title)
            Text(valueText)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 34, alignment: .trailing)
        }
    }

    private var fontSizePresets: some View {
        HStack(spacing: 4) {
            Text(L10n.t("预设", "Presets"))
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: sliderLabelWidth, alignment: .leading)
            ForEach(AnnotationOptionsLayout.textSizePresets, id: \.self) { preset in
                let isCurrent = Int(model.fontSize.rounded()) == Int(preset)
                Button {
                    model.fontSize = preset
                } label: {
                    Text("\(Int(preset))")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(isCurrent ? Color.accentColor : Color.white.opacity(0.12))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
    }

    private func colorRow(_ colors: [FfiRgbaColor]) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                ColorSwatchButton(
                    color: color,
                    name: color.paletteName ?? "",
                    isSelected: model.selectedColor == color
                ) {
                    model.selectedColor = color
                }
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(width: 1, height: 20)
    }
}

// MARK: - Custom Color

/// Receives the system color panel's changes for whichever toolbar opened it last.
final class ColorPanelTarget: NSObject {
    /// The target the shared color panel reports to now, so an older owner closing does not take
    /// the panel away from a newer one.
    private static weak var current: ColorPanelTarget?

    var onChange: ((FfiRgbaColor) -> Void)?

    @objc func colorChanged(_ sender: NSColorPanel) {
        guard let color = FfiRgbaColor(opaque: sender.color) else { return }
        onChange?(color)
    }

    /// Shows the system color panel at `level`, starting from `color`, reporting to this target.
    func present(color: FfiRgbaColor, level: NSWindow.Level) {
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = color.nsColor
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        panel.level = level
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.orderFrontRegardless()
        ColorPanelTarget.current = self
    }

    /// Closes the color panel and puts it back at its usual level, if this target still owns it.
    func dismiss() {
        guard ColorPanelTarget.current === self, NSColorPanel.sharedColorPanelExists else { return }
        ColorPanelTarget.current = nil
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.orderOut(nil)
        panel.level = .floating
    }
}

// MARK: - Controls

private struct ColorSwatchButton: View {
    let color: FfiRgbaColor
    let name: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(isHovered && !isSelected ? Color.white.opacity(0.14) : Color.clear)
                    .frame(width: 22, height: 22)
                Circle()
                    .fill(Color(nsColor: color.nsColor))
                    .frame(width: 14.5, height: 14.5)
                    .overlay(
                        Circle()
                            .stroke(Color.white, lineWidth: isSelected ? 2 : 0.7)
                            .padding(isSelected ? -2.2 : 0)
                    )
            }
            .frame(width: 22, height: 22)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Opens the system color panel. Shows the mixed color once one is in use, a color wheel before.
private struct CustomColorButton: View {
    let color: FfiRgbaColor?
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(isHovered ? Color.white.opacity(0.14) : Color.clear)
                    .frame(width: 26, height: 26)
                if let color {
                    Circle()
                        .fill(Color(nsColor: color.nsColor))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(Color.white, lineWidth: 2).padding(-2.2))
                } else {
                    Circle()
                        .fill(AngularGradient(
                            colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red],
                            center: .center
                        ))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 0.7))
                }
            }
            .frame(width: 26, height: 26)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .iconHelp(L10n.t("自定义颜色…", "Custom Color…"))
        .accessibilityAddTraits(color != nil ? .isSelected : [])
    }
}

private struct SubPanelOptionButton: View {
    let title: String
    let isSelected: Bool
    let isRadio: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.white.opacity(0.65))
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(.white.opacity(isSelected ? 1.0 : 0.88))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isHovered ? Color.white.opacity(0.12) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var iconName: String {
        if isRadio {
            return isSelected ? "largecircle.fill.circle" : "circle"
        }
        return isSelected ? "checkmark.square.fill" : "square"
    }
}
