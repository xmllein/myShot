import SwiftUI

/// Annotation style last used in this session, so the next capture starts with the same color
/// and sizes instead of the defaults. Kept in memory only. The stroke width is reused only while
/// the Preferences default it started from is unchanged, so editing that default still applies.
struct AnnotationStyleMemory {
    var color: FfiRgbaColor
    var strokeWidth: Float
    var strokeWidthDefault: Float
    var fontSize: Float
    var mosaicBlockSize: UInt32
    var mosaicMode: MosaicMode
    var textBold: Bool
    var textBackground: Bool
    var curvedArrow: Bool
    var roundedRect: Bool

    static var lastUsed: AnnotationStyleMemory?

    /// Ranges shared by the toolbar sliders and the scroll wheel.
    static let strokeWidthRange: ClosedRange<Float> = 1...16
    static let fontSizeRange: ClosedRange<Float> = 12...72
    static let mosaicBlockSizeRange: ClosedRange<UInt32> = 4...30
    /// Corner radius, in points, of a rectangle drawn with "Rounded" on.
    static let roundedRectRadius: Float = 10
}

final class OverlayToolbarState: ObservableObject {
    var isSyncingSelection: Bool = false

    @Published var activeTool: AnnotationToolKind = .select {
        didSet {
            if oldValue != activeTool {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    @Published var selectedAnnotationTool: AnnotationToolKind? = nil {
        didSet {
            if oldValue != selectedAnnotationTool {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    @Published var selectedColor: FfiRgbaColor = .red {
        didSet {
            onTextStyleChange?()
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var strokeWidth: Float = 4.0 {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var fontSize: Float = 20.0 {
        didSet {
            onTextStyleChange?()
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var mosaicBlockSize: UInt32 = 10 {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var mosaicMode: MosaicMode = .pixelate {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var mosaicOpacity: Float = 1.0 {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var opacity: Float = 1.0 {
        didSet {
            onTextStyleChange?()
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var curvedArrow: Bool = false {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var textBold: Bool = false {
        didSet {
            onTextStyleChange?()
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var textBackground: Bool = false {
        didSet {
            onTextStyleChange?()
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var roundedRect: Bool = false {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    /// Device frame and backdrop used when "Beautify" is on; changed from the beautify bar.
    @Published var frameStyle: DeviceFrameStyle = .macBookPro14 {
        didSet { if oldValue != frameStyle { onBeautifyChange?() } }
    }
    @Published var beautifyPreset: BeautifyPreset = .ocean {
        didSet { if oldValue != beautifyPreset { onBeautifyChange?() } }
    }
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    @Published var beautifyEnabled: Bool = false
    @Published var editOnlyMode: Bool = false
    @Published var isSmartRedacting: Bool = false
    @Published var isDraggingToolbar: Bool = false
    @Published var statusToast: String? = nil {
        didSet {
            if oldValue != statusToast {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    @Published var detectedBarcodes: [DetectedBarcode] = [] {
        didSet {
            if oldValue != detectedBarcodes {
                if selectedBarcodeIndex >= detectedBarcodes.count {
                    selectedBarcodeIndex = 0
                }
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    @Published var selectedBarcodeIndex: Int = 0 {
        didSet {
            if oldValue != selectedBarcodeIndex {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }

    var onLayoutChange: (() -> Void)?
    var onTextStyleChange: (() -> Void)?
    var onStyleChange: (() -> Void)?
    var onBeautifyChange: (() -> Void)?

    func remember(strokeWidthDefault: Float) {
        AnnotationStyleMemory.lastUsed = AnnotationStyleMemory(
            color: selectedColor,
            strokeWidth: strokeWidth,
            strokeWidthDefault: strokeWidthDefault,
            fontSize: fontSize,
            mosaicBlockSize: mosaicBlockSize,
            mosaicMode: mosaicMode,
            textBold: textBold,
            textBackground: textBackground,
            curvedArrow: curvedArrow,
            roundedRect: roundedRect
        )
    }

    /// Restores the last-used style without touching any annotation (nothing is selected yet).
    func restoreRemembered(strokeWidthDefault: Float) {
        isSyncingSelection = true
        defer { isSyncingSelection = false }
        strokeWidth = strokeWidthDefault
        guard let memory = AnnotationStyleMemory.lastUsed else { return }
        selectedColor = memory.color
        if memory.strokeWidthDefault == strokeWidthDefault {
            strokeWidth = memory.strokeWidth
        }
        fontSize = memory.fontSize
        mosaicBlockSize = memory.mosaicBlockSize
        mosaicMode = memory.mosaicMode
        textBold = memory.textBold
        textBackground = memory.textBackground
        curvedArrow = memory.curvedArrow
        roundedRect = memory.roundedRect
    }

    /// The selected color is one the user mixed, not one of the palette's.
    var isCustomColor: Bool {
        !FfiRgbaColor.annotationPalette.contains(selectedColor)
    }

    var effectiveSubPanelTool: AnnotationToolKind {
        if activeTool != .select {
            return activeTool
        }
        return selectedAnnotationTool ?? .select
    }

    var showsSubPanel: Bool {
        activeTool != .select || selectedAnnotationTool != nil
    }
}

struct OverlayToolbarView: View {
    @ObservedObject var state: OverlayToolbarState
    let onUndo: () -> Void
    let onRedo: () -> Void
    let onDeleteSelected: () -> Void
    let onSmartRedact: () -> Void
    let onPickCustomColor: () -> Void
    let onCopyBarcode: (DetectedBarcode) -> Void
    let onOpenBarcodeURL: (URL) -> Void
    let onStartScrollCapture: () -> Void
    let onStartRecord: () -> Void
    let onOCR: () -> Void
    let onPin: () -> Void
    let onSave: () -> Void
    let onCancel: () -> Void
    let onCopy: () -> Void

    @State private var isCopyHovered = false

    /// Tool, SF Symbol, tooltip, and the key that picks it (shown in the button's corner).
    private var tools: [(AnnotationToolKind, String, String, String)] {
        [
            (.select, "cursorarrow", L10n.t("选择 / 移动编辑标注 (V)", "Select & Edit Annotations (V)"), "V"),
            (.rect, "square", L10n.t("矩形 (R)", "Rectangle (R)"), "R"),
            (.ellipse, "circle", L10n.t("椭圆 (E)", "Ellipse (E)"), "E"),
            (.arrow, "arrow.up.right", L10n.t("箭头 / 曲线箭头 (A)", "Arrow / Curved Arrow (A)"), "A"),
            (.freehand, "pencil.tip", L10n.t("画笔 (P)", "Freehand (P)"), "P"),
            (.mosaic, "checkerboard.rectangle", L10n.t("马赛克 / 毛玻璃 (M)", "Mosaic / Frosted Glass (M)"), "M"),
            (.highlight, "highlighter", L10n.t("高亮 (H)", "Highlight (H)"), "H"),
            (.text, "textformat", L10n.t("文本工具 (X)", "Text Tool (X)"), "X"),
            (.counter, "1.circle", L10n.t("序号标注 (N)", "Step Counter (N)"), "N")
        ]
    }

    private let paletteRow1 = Array(FfiRgbaColor.annotationPalette.prefix(5))
    private let paletteRow2 = Array(FfiRgbaColor.annotationPalette.dropFirst(5))
    private let textSizePresets: [Float] = [14, 20, 28, 40]
    /// Width of the labels in front of the sub-panel sliders, so the sliders line up.
    private let sliderLabelWidth: CGFloat = 50

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            primaryBar

            if let toast = state.statusToast, !toast.isEmpty {
                HStack(spacing: 6) {
                    // Every overlay message comes through here (redaction results, why an action
                    // could not start), so the icon is a neutral one rather than the redaction wand.
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.cyan)
                    Text(toast)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(nsColor: NSColor(white: 0.11, alpha: 0.93)), in: Capsule())
                .overlay(Capsule().stroke(Color.cyan.opacity(0.45), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.28), radius: 8, y: 3)
                .transition(.opacity)
            }

            if !state.detectedBarcodes.isEmpty {
                barcodeRecognitionBar
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if state.beautifyEnabled {
                beautifyBar
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if state.showsSubPanel {
                contextualSubPanel
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeOut(duration: 0.14), value: state.showsSubPanel)
        .animation(.easeOut(duration: 0.14), value: state.beautifyEnabled)
        .animation(.easeOut(duration: 0.14), value: state.detectedBarcodes)
        .animation(.easeOut(duration: 0.14), value: state.statusToast)
    }

    private var barcodeRecognitionBar: some View {
        let count = state.detectedBarcodes.count
        let safeIdx = min(max(0, state.selectedBarcodeIndex), max(0, count - 1))
        let barcode = state.detectedBarcodes[safeIdx]

        return HStack(spacing: 8) {
            Image(systemName: barcode.symbologyName == "QR Code" ? "qrcode.viewfinder" : "barcode.viewfinder")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Color.green)

            Text(barcode.symbologyName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.green.opacity(0.25), in: Capsule())

            Text(barcode.payload)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 260, alignment: .leading)

            if count > 1 {
                HStack(spacing: 2) {
                    Button {
                        state.selectedBarcodeIndex = (safeIdx - 1 + count) % count
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 18, height: 20)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(0.85))
                    .iconHelp(L10n.t("上一个码", "Previous code"))

                    Text("\(safeIdx + 1)/\(count)")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.75))

                    Button {
                        state.selectedBarcodeIndex = (safeIdx + 1) % count
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 18, height: 20)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(0.85))
                    .iconHelp(L10n.t("下一个码", "Next code"))
                }
            }

            barDivider

            Button {
                onCopyBarcode(barcode)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11))
                    Text(L10n.t("复制内容", "Copy"))
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            if let url = barcode.webURL {
                Button {
                    onOpenBarcodeURL(url)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "safari")
                            .font(.system(size: 11))
                        Text(L10n.t("打开链接", "Open"))
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.85), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: NSColor(white: 0.11, alpha: 0.94)), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.green.opacity(0.45), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.32), radius: 10, y: 4)
    }

    // MARK: - Primary Top Toolbar

    private var primaryBar: some View {
        HStack(spacing: 6) {
            // Cancel sits at the far end from Copy, so a slightly missed click on Copy never
            // throws the capture away.
            ToolbarIconButton(
                symbol: "xmark",
                isSelected: false,
                activeColor: Color.accentColor,
                disabled: false,
                help: L10n.t("取消 (Esc)", "Cancel (Esc)"),
                action: onCancel
            )

            barDivider

            // Annotation tools
            HStack(spacing: 2) {
                ForEach(tools, id: \.0) { kind, symbol, tooltip, key in
                    let isSelected = state.activeTool == kind
                    ToolbarIconButton(
                        symbol: symbol,
                        isSelected: isSelected,
                        activeColor: Color.accentColor,
                        disabled: false,
                        help: tooltip,
                        keyHint: key
                    ) {
                        state.activeTool = isSelected ? .select : kind
                    }
                }
            }

            barDivider

            // History & Beautify
            HStack(spacing: 2) {
                ToolbarIconButton(
                    symbol: "arrow.uturn.backward",
                    isSelected: false,
                    activeColor: Color.accentColor,
                    disabled: !state.canUndo,
                    help: L10n.t("撤销 (⌘Z)", "Undo (⌘Z)"),
                    action: onUndo
                )
                ToolbarIconButton(
                    symbol: "arrow.uturn.forward",
                    isSelected: false,
                    activeColor: Color.accentColor,
                    disabled: !state.canRedo,
                    help: L10n.t("重做 (⌘⇧Z)", "Redo (⌘⇧Z)"),
                    action: onRedo
                )
                ToolbarIconButton(
                    symbol: "sparkles",
                    isSelected: state.beautifyEnabled,
                    activeColor: Color.indigo,
                    disabled: false,
                    help: L10n.t("美化：加设备外壳和背景", "Beautify: Device Frame & Background")
                ) {
                    state.beautifyEnabled.toggle()
                }
            }

            barDivider

            // Capture modes & Output actions
            HStack(spacing: 2) {
                if !state.editOnlyMode {
                    ToolbarIconButton(
                        symbol: "arrow.up.and.down.square",
                        isSelected: false,
                        activeColor: Color.accentColor,
                        disabled: false,
                        help: L10n.t("滚动长截图 (S)", "Scrolling Capture (S)"),
                        action: onStartScrollCapture
                    )
                    ToolbarIconButton(
                        symbol: "video.fill",
                        isSelected: false,
                        activeColor: Color.accentColor,
                        disabled: false,
                        help: L10n.t("区域录屏 / GIF (W)", "Screen Record / GIF (W)"),
                        action: onStartRecord
                    )
                }
                ToolbarIconButton(
                    symbol: "text.viewfinder",
                    isSelected: false,
                    activeColor: Color.accentColor,
                    disabled: false,
                    help: L10n.t("识别文字 (O)", "Recognize Text (O)"),
                    action: onOCR
                )
                ToolbarIconButton(
                    symbol: state.isSmartRedacting ? "hourglass" : "wand.and.stars",
                    isSelected: state.isSmartRedacting,
                    activeColor: Color.cyan,
                    disabled: state.isSmartRedacting,
                    help: L10n.t("自动打码邮箱、手机号和 Token，本机识别 (I)", "Auto-Redact Emails, Phones & Tokens on this Mac (I)"),
                    action: onSmartRedact
                )
                ToolbarIconButton(
                    symbol: "pin",
                    isSelected: false,
                    activeColor: Color.accentColor,
                    disabled: false,
                    help: L10n.t("置顶贴图 (T)", "Pin Floating Window (T)"),
                    action: onPin
                )
                ToolbarIconButton(
                    symbol: "square.and.arrow.down",
                    isSelected: false,
                    activeColor: Color.accentColor,
                    disabled: false,
                    help: L10n.t("保存文件 (Space / ⌘S)", "Save Image (Space / ⌘S)"),
                    action: onSave
                )

                Button(action: onCopy) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                        Text(L10n.t("复制", "Copy"))
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Color.accentColor.opacity(isCopyHovered ? 1.0 : 0.90))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { isCopyHovered = $0 }
                .padding(.leading, 3)
                .help(L10n.t("复制到剪贴板 (Enter)", "Copy to Clipboard (Enter)"))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color(nsColor: NSColor(white: 0.12, alpha: 0.92)), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.white.opacity(state.isDraggingToolbar ? 0.34 : 0.16), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.38), radius: 14, y: 6)
    }

    // MARK: - Secondary Contextual Sub-Panel (Size, Opacity, 2x4 Colors, Tool Options)

    private var contextualSubPanel: some View {
        let tool = state.effectiveSubPanelTool
        return HStack(spacing: 12) {
            // 1. Sliders (Size / Font Size + Opacity)
            VStack(alignment: .leading, spacing: 6) {
                if tool == .text {
                    // Font size slider (12 - 72pt)
                    HStack(spacing: 6) {
                        Text(L10n.t("字号", "Size"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: sliderLabelWidth, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(state.fontSize) },
                                set: { state.fontSize = Float($0.rounded()) }
                            ),
                            in: Double(AnnotationStyleMemory.fontSizeRange.lowerBound)...Double(AnnotationStyleMemory.fontSizeRange.upperBound)
                        )
                        .controlSize(.mini)
                        .frame(width: 96)
                        Text("\(Int(state.fontSize.rounded()))")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 26, alignment: .trailing)
                    }

                    // Quick font size presets
                    HStack(spacing: 4) {
                        Text(L10n.t("预设", "Presets"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(width: sliderLabelWidth, alignment: .leading)
                        ForEach(textSizePresets, id: \.self) { preset in
                            let isCurrent = Int(state.fontSize.rounded()) == Int(preset)
                            Button {
                                state.fontSize = preset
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
                        }
                    }
                } else if tool == .mosaic {
                    // Mosaic / Frosted Glass strength slider
                    HStack(spacing: 6) {
                        Text(L10n.t("大小", "Size"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: sliderLabelWidth, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(state.mosaicBlockSize) },
                                set: { state.mosaicBlockSize = UInt32($0.rounded()) }
                            ),
                            in: Double(AnnotationStyleMemory.mosaicBlockSizeRange.lowerBound)...Double(AnnotationStyleMemory.mosaicBlockSizeRange.upperBound)
                        )
                        .controlSize(.mini)
                        .frame(width: 96)
                        Text("\(state.mosaicBlockSize)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 26, alignment: .trailing)
                    }

                    // Mosaic / Frosted Glass opacity slider
                    HStack(spacing: 6) {
                        Text(L10n.t("不透明度", "Opacity"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: sliderLabelWidth, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(state.mosaicOpacity) },
                                set: { state.mosaicOpacity = Float($0) }
                            ),
                            in: 0.2...1.0
                        )
                        .controlSize(.mini)
                        .frame(width: 96)
                        Text("\(Int((state.mosaicOpacity * 100).rounded()))")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 26, alignment: .trailing)
                    }
                } else {
                    // Stroke / arrow size slider
                    HStack(spacing: 6) {
                        Text(L10n.t("大小", "Size"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: sliderLabelWidth, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(state.strokeWidth) },
                                set: { state.strokeWidth = Float($0.rounded()) }
                            ),
                            in: Double(AnnotationStyleMemory.strokeWidthRange.lowerBound)...Double(AnnotationStyleMemory.strokeWidthRange.upperBound)
                        )
                        .controlSize(.mini)
                        .frame(width: 96)
                        Text("\(Int(state.strokeWidth.rounded()))")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 26, alignment: .trailing)
                    }

                    // Opacity slider
                    HStack(spacing: 6) {
                        Text(L10n.t("不透明度", "Opacity"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: sliderLabelWidth, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(state.opacity) },
                                set: { state.opacity = Float($0) }
                            ),
                            in: 0.2...1.0
                        )
                        .controlSize(.mini)
                        .frame(width: 96)
                        Text("\(Int((state.opacity * 100).rounded()))")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 26, alignment: .trailing)
                    }
                }
            }

            // 2. Compact 2x5 Color Palette (hidden for Mosaic)
            if tool != .mosaic {
                barDivider

                HStack(spacing: 4) {
                    VStack(spacing: 2) {
                        colorRow(paletteRow1)
                        colorRow(paletteRow2)
                    }
                    CustomColorButton(
                        color: state.isCustomColor ? state.selectedColor : nil,
                        action: onPickCustomColor
                    )
                }
            }

            // 3. Tool-specific controls
            if tool == .mosaic {
                barDivider

                VStack(alignment: .leading, spacing: 4) {
                    SubPanelOptionButton(
                        title: L10n.t("马赛克", "Mosaic"),
                        isSelected: state.mosaicMode == .pixelate,
                        isRadio: true
                    ) {
                        state.mosaicMode = .pixelate
                    }

                    SubPanelOptionButton(
                        title: L10n.t("毛玻璃", "Frosted"),
                        isSelected: state.mosaicMode == .frostedGlass,
                        isRadio: true
                    ) {
                        state.mosaicMode = .frostedGlass
                    }
                }

            } else if tool == .arrow {
                barDivider

                SubPanelOptionButton(
                    title: L10n.t("曲线箭头", "Curved Arrow"),
                    isSelected: state.curvedArrow,
                    isRadio: false
                ) {
                    state.curvedArrow.toggle()
                }
            } else if tool == .rect {
                barDivider

                SubPanelOptionButton(
                    title: L10n.t("圆角", "Rounded"),
                    isSelected: state.roundedRect,
                    isRadio: false
                ) {
                    state.roundedRect.toggle()
                }
            } else if tool == .text {
                barDivider

                VStack(alignment: .leading, spacing: 4) {
                    SubPanelOptionButton(
                        title: L10n.t("粗体", "Bold"),
                        isSelected: state.textBold,
                        isRadio: false
                    ) {
                        state.textBold.toggle()
                    }

                    SubPanelOptionButton(
                        title: L10n.t("文字底色", "Background"),
                        isSelected: state.textBackground,
                        isRadio: false
                    ) {
                        state.textBackground.toggle()
                    }
                }
            }

            if state.selectedAnnotationTool != nil {
                barDivider

                ToolbarIconButton(
                    symbol: "trash",
                    isSelected: false,
                    activeColor: Color.red,
                    disabled: false,
                    help: L10n.t("删除选中标注 (Delete)", "Delete Selected Annotation (Delete)"),
                    action: onDeleteSelected
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(nsColor: NSColor(white: 0.11, alpha: 0.93)), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.34), radius: 12, y: 5)
    }

    // MARK: - Beautify Bar (frame and backdrop, shown while Beautify is on)

    private var beautifyBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.indigo.opacity(0.95))
                .accessibilityHidden(true)

            HStack(spacing: 3) {
                ForEach(DeviceFrameStyle.allCases) { style in
                    let selected = state.frameStyle == style
                    Button {
                        state.frameStyle = style
                    } label: {
                        DeviceMockupThumbnail(style: style)
                            .scaleEffect(0.4)
                            .frame(width: 42, height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(selected ? Color.white.opacity(0.22) : Color.white.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .iconHelp(style.displayName)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }

            barDivider

            HStack(spacing: 4) {
                ForEach(BeautifyPreset.allCases) { preset in
                    let selected = state.beautifyPreset == preset
                    Button {
                        state.beautifyPreset = preset
                    } label: {
                        Group {
                            if preset.isTransparent {
                                Circle()
                                    .fill(Color.white.opacity(0.12))
                                    .overlay(
                                        Image(systemName: "circle.slash")
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.75))
                                    )
                            } else {
                                Circle()
                                    .fill(LinearGradient(colors: preset.swiftUIColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                        }
                        .frame(width: 17, height: 17)
                        .overlay(
                            Circle()
                                .stroke(Color.white, lineWidth: selected ? 2 : 0.6)
                                .padding(selected ? -2.2 : 0)
                        )
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .iconHelp(preset.displayName)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(nsColor: NSColor(white: 0.11, alpha: 0.94)), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.indigo.opacity(0.5), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.32), radius: 10, y: 4)
    }

    private func colorRow(_ colors: [FfiRgbaColor]) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                ColorSwatchButton(
                    color: color,
                    name: color.paletteName ?? "",
                    isSelected: state.selectedColor == color
                ) {
                    state.selectedColor = color
                }
            }
        }
    }

    private var barDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(width: 1, height: 20)
    }
}

// MARK: - High-Responsiveness Toolbar Controls (Large Hit Targets + Hover Feedback)

private struct ToolbarIconButton: View {
    let symbol: String
    let isSelected: Bool
    let activeColor: Color
    let disabled: Bool
    let help: String
    /// The key that triggers this button, drawn small in the corner so it can be learned without hovering.
    var keyHint: String? = nil
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14.5, weight: isSelected ? .semibold : .medium))
                .frame(width: 34, height: 32)
                .overlay(alignment: .bottomTrailing) {
                    if let keyHint {
                        Text(keyHint)
                            .font(.system(size: 7.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(foregroundColor.opacity(0.55))
                            .padding(.trailing, 3)
                            .padding(.bottom, 1.5)
                            .accessibilityHidden(true)
                    }
                }
                .background(backgroundColor)
                .foregroundStyle(foregroundColor)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(isSelected ? Color.white.opacity(0.24) : Color.clear, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(.easeOut(duration: 0.10), value: isHovered)
        .help(help)
        .accessibilityLabel(help)
    }

    private var backgroundColor: Color {
        if disabled { return Color.clear }
        if isSelected { return activeColor }
        if isHovered { return Color.white.opacity(0.15) }
        return Color.clear
    }

    private var foregroundColor: Color {
        if disabled { return Color.white.opacity(0.28) }
        if isSelected { return Color.white }
        return Color.white.opacity(isHovered ? 1.0 : 0.90)
    }
}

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
    }

    private var iconName: String {
        if isRadio {
            return isSelected ? "largecircle.fill.circle" : "circle"
        }
        return isSelected ? "checkmark.square.fill" : "square"
    }
}
