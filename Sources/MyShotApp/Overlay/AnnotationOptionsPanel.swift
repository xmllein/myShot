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
    /// Rectangles and ellipses filled instead of outlined.
    var filled: Bool { get set }
    var textFont: AnnotationTextFont { get set }
    var textOutline: Bool { get set }
    /// How dark a spotlight makes everything around it.
    var spotlightDim: Float { get set }
    var magnifierZoom: Float { get set }
    var stampSymbol: String { get set }
    var stampSize: Float { get set }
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
            text_background: textBackground,
            filled: filled,
            text_font: textFont,
            text_outline: textOutline
        )
    }
}

/// The color and stroke width of each tool. Two uses: what each tool was last given, so picking a
/// tool again brings back its own instead of whatever the previous tool used; and each tool's
/// default in *Settings → Annotate* (`AppConfigModel.annotation_tool_defaults`). A tool with
/// neither starts from the base style (the Settings defaults, or the remembered style).
struct ToolStyleMemory: Codable, Equatable {
    var colors: [String: FfiRgbaColor] = [:]
    var strokeWidths: [String: Float] = [:]

    /// The tool defaults of a new install: highlights start yellow, and a magnifier's rim white.
    static let builtInDefaults = ToolStyleMemory(colors: [
        AnnotationToolKind.highlight.rawValue: .yellow,
        AnnotationToolKind.magnifier.rawValue: .white,
    ])

    /// The tools that have a color or a width to set, in toolbar order.
    static var styledTools: [AnnotationToolKind] {
        AnnotationToolKind.customizable.filter {
            let layout = AnnotationOptionsLayout(tool: $0)
            return layout.showsPalette || layout.showsStrokeWidth
        }
    }

    /// The color given to `tool` here, or else its default in `defaults`.
    func color(for tool: AnnotationToolKind, defaults: ToolStyleMemory = .builtInDefaults) -> FfiRgbaColor? {
        colors[tool.rawValue] ?? defaults.colors[tool.rawValue]
    }

    /// The width given to `tool` here, or else its default in `defaults`.
    func strokeWidth(for tool: AnnotationToolKind, defaults: ToolStyleMemory = .builtInDefaults) -> Float? {
        strokeWidths[tool.rawValue] ?? defaults.strokeWidths[tool.rawValue]
    }

    /// Takes `tool` back to the base style.
    mutating func clear(_ tool: AnnotationToolKind) {
        colors[tool.rawValue] = nil
        strokeWidths[tool.rawValue] = nil
    }

    mutating func record(color: FfiRgbaColor, for tool: AnnotationToolKind) {
        guard AnnotationOptionsLayout(tool: tool).showsPalette else { return }
        colors[tool.rawValue] = color
    }

    mutating func record(strokeWidth: Float, for tool: AnnotationToolKind) {
        guard AnnotationOptionsLayout(tool: tool).showsStrokeWidth else { return }
        strokeWidths[tool.rawValue] = strokeWidth
    }
}

/// Emoji offered by the stamp tool, in the order of its picker (two rows of six).
enum StampSymbols {
    static let all: [String] = ["✅", "❌", "⚠️", "❓", "❗️", "⭐️", "👍", "👎", "👉", "🔥", "💡", "❤️"]
    static let defaultSymbol = "✅"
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
    var showsFill = false
    var showsSpotlightDim = false
    var showsMagnifierZoom = false
    var showsStampSize = false
    var showsStampPicker = false

    /// Font size presets offered under the text size slider.
    static let textSizePresets: [Float] = [14, 20, 28, 40]
    /// How much a magnifier can enlarge.
    static let magnifierZoomLevels: [Float] = [1.5, 2, 3, 4]

    init(tool: AnnotationToolKind) {
        switch tool {
        case .select:
            break
        case .rect:
            showsStrokeWidth = true
            showsOpacity = true
            showsPalette = true
            showsRoundedRect = true
            showsFill = true
        case .ellipse:
            showsStrokeWidth = true
            showsOpacity = true
            showsPalette = true
            showsFill = true
        case .freehand, .line, .ruler:
            showsStrokeWidth = true
            showsOpacity = true
            showsPalette = true
        case .spotlight:
            showsSpotlightDim = true
        case .magnifier:
            showsStrokeWidth = true
            showsPalette = true
            showsMagnifierZoom = true
        case .stamp:
            showsStampSize = true
            showsStampPicker = true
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
            // Text is drawn with the opacity the other tools share, so it is shown and set here too.
            showsOpacity = true
            showsPalette = true
            showsTextStyle = true
        case .counter:
            showsOpacity = true
            showsPalette = true
        }
    }

    var showsSliders: Bool {
        showsFontSize || showsMosaicSliders || showsStrokeWidth || showsOpacity || showsSpotlightDim || showsStampSize
    }

    var showsToolOptions: Bool {
        showsMosaicMode || showsCurvedArrow || showsRoundedRect || showsTextStyle || showsFill
            || showsMagnifierZoom || showsStampPicker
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
        case .line: return "L"
        case .ruler: return "U"
        case .spotlight: return "F"
        case .magnifier: return "Z"
        case .stamp: return "K"
        }
    }

    /// SF Symbol shown for the tool in the toolbars and Settings.
    var symbolName: String {
        switch self {
        case .select: return "cursorarrow"
        case .rect: return "square"
        case .ellipse: return "circle"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .freehand: return "pencil.tip"
        case .mosaic: return "checkerboard.rectangle"
        case .highlight: return "highlighter"
        case .text: return "textformat"
        case .counter: return "1.circle"
        case .ruler: return "ruler"
        case .spotlight: return "flashlight.on.fill"
        case .magnifier: return "plus.magnifyingglass"
        case .stamp: return "face.smiling"
        }
    }

    /// The tool's name, for tooltips, the More Tools row, and Settings.
    var displayName: String {
        displayName(isEnglish: L10n.isEnglish)
    }

    /// The tool's name in the given language (Settings shows the language being picked).
    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .select: return L10n.t("选择", "Select", isEnglish: isEnglish)
        case .rect: return L10n.t("矩形", "Rectangle", isEnglish: isEnglish)
        case .ellipse: return L10n.t("椭圆", "Ellipse", isEnglish: isEnglish)
        case .arrow: return L10n.t("箭头", "Arrow", isEnglish: isEnglish)
        case .line: return L10n.t("直线", "Line", isEnglish: isEnglish)
        case .freehand: return L10n.t("画笔", "Pen", isEnglish: isEnglish)
        case .mosaic: return L10n.t("马赛克", "Mosaic", isEnglish: isEnglish)
        case .highlight: return L10n.t("高亮", "Highlight", isEnglish: isEnglish)
        case .text: return L10n.t("文字", "Text", isEnglish: isEnglish)
        case .counter: return L10n.t("序号", "Step Number", isEnglish: isEnglish)
        case .ruler: return L10n.t("标尺", "Ruler", isEnglish: isEnglish)
        case .spotlight: return L10n.t("聚光灯", "Spotlight", isEnglish: isEnglish)
        case .magnifier: return L10n.t("放大镜", "Magnifier", isEnglish: isEnglish)
        case .stamp: return L10n.t("表情", "Stamp", isEnglish: isEnglish)
        }
    }

    /// What the tool does, for its tooltip, with its key.
    var tooltip: String {
        let what: String
        switch self {
        case .select: what = L10n.t("选择：移动、缩放或修改标注", "Select: move, resize, or restyle annotations")
        case .ruler: what = L10n.t("标尺：量出两点间的像素距离", "Ruler: measure the distance in pixels")
        case .spotlight: what = L10n.t("聚光灯：其余部分变暗", "Spotlight: dim everything else")
        case .magnifier: what = L10n.t("放大镜：放大一处细节", "Magnifier: enlarge a detail")
        case .stamp: what = L10n.t("表情：盖上一个表情符号", "Stamp: place an emoji")
        default: what = displayName
        }
        return "\(what) (\(shortcutKey))"
    }

    /// The tools that can be taken off the toolbar (all but Select), in toolbar order.
    static var customizable: [AnnotationToolKind] {
        allCases.filter { $0 != .select }
    }

    /// Off the toolbar until turned on in Settings: the newer, less frequent tools. Their keys
    /// work either way, and the toolbar's More Tools button lists them.
    static let hiddenByDefault: [AnnotationToolKind] = [.ruler, .spotlight, .magnifier, .stamp]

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
                    if layout.showsSpotlightDim {
                        sliderRow(
                            title: L10n.t("变暗", "Dim"),
                            value: Binding(
                                get: { Double(model.spotlightDim) },
                                set: { model.spotlightDim = Float(($0 * 20).rounded() / 20) }
                            ),
                            range: Double(AnnotationStyleMemory.spotlightDimRange.lowerBound)...Double(AnnotationStyleMemory.spotlightDimRange.upperBound),
                            valueText: "\(Int((model.spotlightDim * 100).rounded()))%"
                        )
                    }
                    if layout.showsStampSize {
                        sliderRow(
                            title: L10n.t("大小", "Size"),
                            value: Binding(
                                get: { Double(model.stampSize) },
                                set: { model.stampSize = Float($0.rounded()) }
                            ),
                            range: Double(AnnotationStyleMemory.stampSizeRange.lowerBound)...Double(AnnotationStyleMemory.stampSizeRange.upperBound),
                            valueText: "\(Int(model.stampSize.rounded()))"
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
                .stroke(FloatingBarStyle.primaryText.opacity(0.15), lineWidth: 1)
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
        } else if layout.showsTextStyle {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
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
                    SubPanelOptionButton(
                        title: L10n.t("描边", "Outline"),
                        isSelected: model.textOutline,
                        isRadio: false
                    ) {
                        model.textOutline.toggle()
                    }
                }
                textFontChips
            }
        } else if layout.showsMagnifierZoom {
            HStack(spacing: 4) {
                ForEach(AnnotationOptionsLayout.magnifierZoomLevels, id: \.self) { level in
                    OptionChip(
                        title: Self.zoomLabel(level),
                        isSelected: abs(model.magnifierZoom - level) < 0.01,
                        help: L10n.t("放大 \(Self.zoomLabel(level))", "Enlarge \(Self.zoomLabel(level))")
                    ) {
                        model.magnifierZoom = level
                    }
                }
            }
        } else if layout.showsStampPicker {
            stampPicker
        } else if layout.showsRoundedRect || layout.showsFill {
            VStack(alignment: .leading, spacing: 4) {
                if layout.showsRoundedRect {
                    SubPanelOptionButton(
                        title: L10n.t("圆角", "Rounded"),
                        isSelected: model.roundedRect,
                        isRadio: false
                    ) {
                        model.roundedRect.toggle()
                    }
                }
                if layout.showsFill {
                    SubPanelOptionButton(
                        title: L10n.t("填充", "Filled"),
                        isSelected: model.filled,
                        isRadio: false
                    ) {
                        model.filled.toggle()
                    }
                }
            }
        }
    }

    static func zoomLabel(_ level: Float) -> String {
        level == level.rounded() ? "\(Int(level))×" : String(format: "%.1f×", level)
    }

    /// The four typefaces, each named in its own design, two by two.
    private var textFontChips: some View {
        let fonts = AnnotationTextFont.allCases
        return VStack(alignment: .leading, spacing: 4) {
            ForEach([Array(fonts.prefix(2)), Array(fonts.dropFirst(2))], id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(row) { font in
                        OptionChip(
                            title: font.displayName,
                            design: Self.swiftUIDesign(font),
                            isSelected: model.textFont == font,
                            help: L10n.t("字体：\(font.displayName)", "Font: \(font.displayName)")
                        ) {
                            model.textFont = font
                        }
                    }
                }
            }
        }
    }

    private static func swiftUIDesign(_ font: AnnotationTextFont) -> Font.Design {
        switch font {
        case .system: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .monospaced: return .monospaced
        }
    }

    /// The stamp tool's emoji, two rows of six.
    private var stampPicker: some View {
        let symbols = StampSymbols.all
        let half = symbols.count / 2
        return VStack(spacing: 2) {
            ForEach([Array(symbols.prefix(half)), Array(symbols.dropFirst(half))], id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(row, id: \.self) { symbol in
                        let isSelected = model.stampSymbol == symbol
                        Button {
                            model.stampSymbol = symbol
                        } label: {
                            Text(symbol)
                                .font(.system(size: 15))
                                .frame(width: 24, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.55) : Color.clear)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(symbol)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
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
                .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.75))
                .frame(width: sliderLabelWidth, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.mini)
                .frame(width: 96)
                .accessibilityLabel(title)
            Text(valueText)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(FloatingBarStyle.primaryText)
                .frame(width: 34, alignment: .trailing)
        }
    }

    private var fontSizePresets: some View {
        HStack(spacing: 4) {
            Text(L10n.t("预设", "Presets"))
                .font(.system(size: 10.5))
                .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.6))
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
                        .background(isCurrent ? Color.accentColor : FloatingBarStyle.primaryText.opacity(0.12))
                        .foregroundStyle(isCurrent ? Color.white : FloatingBarStyle.primaryText)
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
            .fill(FloatingBarStyle.primaryText.opacity(0.16))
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
                    .fill(isHovered && !isSelected ? FloatingBarStyle.primaryText.opacity(0.14) : Color.clear)
                    .frame(width: 22, height: 22)
                Circle()
                    .fill(Color(nsColor: color.nsColor))
                    .frame(width: 14.5, height: 14.5)
                    .overlay(
                        Circle()
                            .stroke(FloatingBarStyle.primaryText, lineWidth: isSelected ? 2 : 0.7)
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
                    .fill(isHovered ? FloatingBarStyle.primaryText.opacity(0.14) : Color.clear)
                    .frame(width: 26, height: 26)
                if let color {
                    Circle()
                        .fill(Color(nsColor: color.nsColor))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(FloatingBarStyle.primaryText, lineWidth: 2).padding(-2.2))
                } else {
                    Circle()
                        .fill(AngularGradient(
                            colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red],
                            center: .center
                        ))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(FloatingBarStyle.primaryText.opacity(0.8), lineWidth: 0.7))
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
                    .foregroundStyle(isSelected ? Color.accentColor : FloatingBarStyle.primaryText.opacity(0.65))
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(FloatingBarStyle.primaryText.opacity(isSelected ? 1.0 : 0.88))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isHovered ? FloatingBarStyle.primaryText.opacity(0.12) : Color.clear)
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

/// A small choice in the options row (a zoom level, a typeface), filled when chosen.
private struct OptionChip: View {
    let title: String
    var design: Font.Design = .default
    let isSelected: Bool
    let help: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold, design: design))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    isSelected
                        ? Color.accentColor
                        : FloatingBarStyle.primaryText.opacity(isHovered ? 0.2 : 0.12)
                )
                .foregroundStyle(isSelected ? Color.white : FloatingBarStyle.primaryText)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
