import AppKit
import SwiftUI

/// The annotation style Preferences sets for a new capture (*Preferences → Annotate*).
struct AnnotationDefaults: Codable, Equatable {
    var color: FfiRgbaColor
    var strokeWidth: Float
    var fontSize: Float
    var mosaicMode: MosaicMode
    var mosaicBlockSize: UInt32
    /// Each tool's own default color and width; nil while they are the built-in ones, so a style
    /// remembered before tools had defaults (none stored) still matches.
    var tools: ToolStyleMemory?

    /// Each tool's own default color and width.
    var toolDefaults: ToolStyleMemory { tools ?? .builtInDefaults }

    init(config: AppConfigModel) {
        color = config.default_annotation_color
        strokeWidth = min(max(config.default_stroke_width, AnnotationStyleMemory.strokeWidthRange.lowerBound), AnnotationStyleMemory.strokeWidthRange.upperBound)
        fontSize = min(max(config.default_font_size, AnnotationStyleMemory.fontSizeRange.lowerBound), AnnotationStyleMemory.fontSizeRange.upperBound)
        mosaicMode = config.default_mosaic_mode
        mosaicBlockSize = min(max(config.default_mosaic_block_size, AnnotationStyleMemory.mosaicBlockSizeRange.lowerBound), AnnotationStyleMemory.mosaicBlockSizeRange.upperBound)
        tools = config.annotation_tool_defaults == .builtInDefaults ? nil : config.annotation_tool_defaults
    }
}

/// Annotation style last used, so the next capture starts with the same color and sizes instead
/// of the defaults. Kept across launches in UserDefaults while *Remember last style* is on.
/// It is used only while the Preferences defaults it started from are unchanged, so editing a
/// default still applies to the next capture.
struct AnnotationStyleMemory: Codable, Equatable {
    var color: FfiRgbaColor
    var strokeWidth: Float
    var fontSize: Float
    var mosaicBlockSize: UInt32
    var mosaicMode: MosaicMode
    var textBold: Bool
    var textBackground: Bool
    var curvedArrow: Bool
    var roundedRect: Bool
    /// The Preferences defaults when this style was remembered.
    var defaults: AnnotationDefaults
    // Added later, so optional: a style remembered by an earlier version still reads.
    var filled: Bool?
    var textFont: AnnotationTextFont?
    var textOutline: Bool?
    var spotlightDim: Float?
    var magnifierZoom: Float?
    var stampSymbol: String?
    var stampSize: Float?
    var toolStyles: ToolStyleMemory?

    static let storageKey = "annotationStyleLastUsed"
    private static var cached: AnnotationStyleMemory?
    private static var didLoad = false

    static var lastUsed: AnnotationStyleMemory? {
        get {
            if !didLoad {
                didLoad = true
                cached = UserDefaults.standard.data(forKey: storageKey)
                    .flatMap { try? JSONDecoder().decode(AnnotationStyleMemory.self, from: $0) }
            }
            return cached
        }
        set {
            didLoad = true
            cached = newValue
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: storageKey)
            }
        }
    }

    /// Ranges shared by the toolbar sliders and the scroll wheel.
    static let strokeWidthRange: ClosedRange<Float> = 1...16
    static let fontSizeRange: ClosedRange<Float> = 12...72
    static let mosaicBlockSizeRange: ClosedRange<UInt32> = 4...30
    /// Corner radius, in points, of a rectangle drawn with "Rounded" on.
    static let roundedRectRadius: Float = 10
    static let spotlightDimRange: ClosedRange<Float> = 0.2...0.85
    static let defaultSpotlightDim: Float = 0.55
    static let stampSizeRange: ClosedRange<Float> = 20...120
    static let defaultStampSize: Float = 40
    static let defaultMagnifierZoom: Float = 2

    /// `current` changed by `change` within `range`. A size outside it, as on an image shown
    /// smaller, goes on from where it is instead of jumping to the nearest limit.
    static func stepped(_ current: Float, by change: Float, in range: ClosedRange<Float>) -> Float {
        min(max(range.upperBound, current), max(min(range.lowerBound, current), current + change))
    }
}

/// The kind of message shown under the capture toolbar.
enum OverlayToastKind: Equatable {
    case info
    case success
    case warning

    var symbol: String {
        switch self {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .info: return .cyan
        case .success: return .green
        case .warning: return .orange
        }
    }
}

final class OverlayToolbarState: ObservableObject, AnnotationOptionsModel {
    var isSyncingSelection: Bool = false

    @Published var activeTool: AnnotationToolKind = .select {
        didSet {
            if oldValue != activeTool {
                applyRememberedToolStyle(activeTool)
                if showsMoreTools { showsMoreTools = false }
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
            if !isSyncingSelection {
                recordToolColor()
                onStyleChange?()
            }
        }
    }
    @Published var strokeWidth: Float = 4.0 {
        didSet {
            if !isSyncingSelection {
                recordToolStrokeWidth()
                onStyleChange?()
            }
        }
    }
    @Published var fontSize: Float = 20.0 {
        didSet {
            onTextStyleChange?()
            if !isSyncingSelection {
                baseFontSize = fontSize
                onStyleChange?()
            }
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
    @Published var filled: Bool = false {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var textFont: AnnotationTextFont = .system {
        didSet {
            onTextStyleChange?()
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var textOutline: Bool = false {
        didSet {
            onTextStyleChange?()
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var spotlightDim: Float = AnnotationStyleMemory.defaultSpotlightDim {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var magnifierZoom: Float = AnnotationStyleMemory.defaultMagnifierZoom {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var stampSymbol: String = StampSymbols.defaultSymbol {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    @Published var stampSize: Float = AnnotationStyleMemory.defaultStampSize {
        didSet {
            if !isSyncingSelection { onStyleChange?() }
        }
    }
    /// Windows were picked with ⇧-click. They are exported as they are, so what needs one area
    /// (drawing, Beautify, the size row) is turned off instead of doing nothing.
    @Published var hasSeveralWindows: Bool = false {
        didSet {
            if oldValue != hasSeveralWindows {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    /// Tools taken off the toolbar in Settings; they are listed in the More Tools row instead.
    @Published var hiddenTools: Set<AnnotationToolKind> = []
    /// The row of tools that are not on the toolbar, opened with the More Tools button.
    @Published var showsMoreTools: Bool = false {
        didSet {
            if oldValue != showsMoreTools {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }

    /// The color and width each tool was last given, and the style a tool not given one starts from.
    private(set) var toolStyles = ToolStyleMemory()
    /// Each tool's default from Settings, used until the tool is given a color or width of its own.
    private var toolDefaults = ToolStyleMemory.builtInDefaults
    private var baseColor: FfiRgbaColor = .red
    private var baseStrokeWidth: Float = 4.0
    /// The text size last chosen. `fontSize` also follows the selected text, whose size on an image
    /// shown smaller than it is can be a few points; that must not become the size of new text.
    private var baseFontSize: Float = 20.0

    /// A color picked by the user belongs to the tool it was picked for: the tool in use, or the
    /// selected annotation's. Picked with neither, it is the base color new tools start from.
    private func recordToolColor() {
        let tool = effectiveSubPanelTool
        if tool == .select {
            baseColor = selectedColor
        } else {
            toolStyles.record(color: selectedColor, for: tool)
        }
    }

    private func recordToolStrokeWidth() {
        let tool = effectiveSubPanelTool
        if tool == .select {
            baseStrokeWidth = strokeWidth
        } else {
            toolStyles.record(strokeWidth: strokeWidth, for: tool)
        }
    }

    /// Shows the color and width `tool` was last used with (or the base style). Nothing selected
    /// is restyled by it.
    private func applyRememberedToolStyle(_ tool: AnnotationToolKind) {
        // A selected annotation of this kind keeps showing its own style.
        guard tool != .select, selectedAnnotationTool != tool else { return }
        let wasSyncing = isSyncingSelection
        isSyncingSelection = true
        defer { isSyncingSelection = wasSyncing }
        let layout = AnnotationOptionsLayout(tool: tool)
        if layout.showsPalette {
            selectedColor = toolStyles.color(for: tool, defaults: toolDefaults) ?? baseColor
        }
        if layout.showsStrokeWidth {
            strokeWidth = toolStyles.strokeWidth(for: tool, defaults: toolDefaults) ?? baseStrokeWidth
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
    @Published var beautifyEnabled: Bool = false {
        didSet {
            // The beautify bar appears or goes away under the toolbar, so the toolbar is resized.
            if oldValue != beautifyEnabled {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    /// The row of less frequent actions (scrolling capture, recording, text recognition,
    /// auto-redact) under the toolbar, opened with the "More" button. Their keys work either way.
    @Published var showsMoreActions: Bool = false {
        didSet {
            if oldValue != showsMoreActions {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    /// The row for setting the selection's size: an exact size, a ratio, or a common size.
    /// Opened from "More" or by clicking the size shown above the selection.
    @Published var showsSizeBar: Bool = false {
        didSet {
            if !showsSizeBar { isEnteringSize = false }
            if oldValue != showsSizeBar {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    /// Whether the size row holds the width and height fields instead of its chips. The fields
    /// sit in the row itself: a modal dialog would open under the overlay, out of sight, and
    /// block every click and key until it was answered.
    @Published var isEnteringSize: Bool = false {
        didSet {
            if !isEnteringSize { sizeEntryFocus = nil }
            if oldValue != isEnteringSize {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    /// The typed width and height, in pixels, as text.
    @Published var sizeEntryWidth: String = ""
    @Published var sizeEntryHeight: String = ""
    /// Which size field should hold the keyboard; nil leaves it where it is.
    @Published var sizeEntryFocus: SizeEntryFieldKind? = nil
    @Published var editOnlyMode: Bool = false
    /// Whether the panels (More, size, sub-panel, …) are stacked over the primary bar instead of
    /// under it. Set by the canvas, which places the bar, so they open away from the selection.
    @Published var panelsAbove: Bool = false
    @Published var isSmartRedacting: Bool = false
    @Published var isDraggingToolbar: Bool = false
    /// How `statusToast` looks: a confirmation, a reason something could not be done, or a note.
    @Published var statusToastKind: OverlayToastKind = .info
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
                // Codes found in a new selection start as the small badge again.
                if detectedBarcodes.isEmpty || oldValue.isEmpty {
                    barcodeBarExpanded = false
                }
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    /// A code in the selection first shows as a small badge; clicking it opens the full bar
    /// (payload, copy, open), so a capture that merely contains a QR code stays quiet.
    @Published var barcodeBarExpanded = false {
        didSet {
            if oldValue != barcodeBarExpanded {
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

    /// Keeps the current style for the next capture, or forgets it when that is turned off.
    func remember(config: AppConfigModel) {
        guard config.remember_annotation_style else {
            AnnotationStyleMemory.lastUsed = nil
            return
        }
        AnnotationStyleMemory.lastUsed = AnnotationStyleMemory(
            color: baseColor,
            strokeWidth: baseStrokeWidth,
            fontSize: baseFontSize,
            mosaicBlockSize: mosaicBlockSize,
            mosaicMode: mosaicMode,
            textBold: textBold,
            textBackground: textBackground,
            curvedArrow: curvedArrow,
            roundedRect: roundedRect,
            defaults: AnnotationDefaults(config: config),
            filled: filled,
            textFont: textFont,
            textOutline: textOutline,
            spotlightDim: spotlightDim,
            magnifierZoom: magnifierZoom,
            stampSymbol: stampSymbol,
            stampSize: stampSize,
            toolStyles: toolStyles
        )
    }

    /// Starts from the Preferences defaults, then the last-used style when it is remembered and
    /// those defaults have not changed since. Touches no annotation (nothing is selected yet).
    func restoreRemembered(config: AppConfigModel) {
        isSyncingSelection = true
        defer { isSyncingSelection = false }
        let defaults = AnnotationDefaults(config: config)
        selectedColor = defaults.color
        strokeWidth = defaults.strokeWidth
        fontSize = defaults.fontSize
        baseFontSize = defaults.fontSize
        mosaicMode = defaults.mosaicMode
        mosaicBlockSize = defaults.mosaicBlockSize
        baseColor = defaults.color
        baseStrokeWidth = defaults.strokeWidth
        toolDefaults = defaults.toolDefaults
        toolStyles = ToolStyleMemory()
        guard config.remember_annotation_style,
              let memory = AnnotationStyleMemory.lastUsed,
              memory.defaults == defaults else { return }
        selectedColor = memory.color
        strokeWidth = memory.strokeWidth
        baseColor = memory.color
        baseStrokeWidth = memory.strokeWidth
        // Earlier versions could remember a size below what the slider offers.
        fontSize = min(max(memory.fontSize, AnnotationStyleMemory.fontSizeRange.lowerBound), AnnotationStyleMemory.fontSizeRange.upperBound)
        baseFontSize = fontSize
        mosaicBlockSize = memory.mosaicBlockSize
        mosaicMode = memory.mosaicMode
        textBold = memory.textBold
        textBackground = memory.textBackground
        curvedArrow = memory.curvedArrow
        roundedRect = memory.roundedRect
        filled = memory.filled ?? false
        textFont = memory.textFont ?? .system
        textOutline = memory.textOutline ?? false
        if let dim = memory.spotlightDim {
            spotlightDim = min(max(dim, AnnotationStyleMemory.spotlightDimRange.lowerBound), AnnotationStyleMemory.spotlightDimRange.upperBound)
        }
        if let zoom = memory.magnifierZoom, AnnotationOptionsLayout.magnifierZoomLevels.contains(zoom) {
            magnifierZoom = zoom
        }
        if let symbol = memory.stampSymbol, StampSymbols.all.contains(symbol) {
            stampSymbol = symbol
        }
        if let size = memory.stampSize {
            stampSize = min(max(size, AnnotationStyleMemory.stampSizeRange.lowerBound), AnnotationStyleMemory.stampSizeRange.upperBound)
        }
        toolStyles = memory.toolStyles ?? ToolStyleMemory()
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

/// Sizes the capture canvas needs to place the toolbar. Kept outside the view, so they can be read
/// from anywhere without the view's main-actor isolation.
enum OverlayToolbarMetrics {
    /// Height of the primary bar. Fixed, so the canvas can place the bar itself (not the whole
    /// stack of panels) next to the selection, and keep it there while panels open and close.
    static let primaryBarHeight: CGFloat = 42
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
    let onSaveAs: () -> Void
    let onCancel: () -> Void
    let onCopy: () -> Void
    /// Reshapes the selection to a width-to-height ratio, keeping its center.
    let onApplyAspectRatio: (CGFloat) -> Void
    /// Resizes the selection to a size in pixels, keeping its center.
    let onApplyPixelSize: (Int, Int) -> Void
    /// Opens the width and height fields in the size row, filled with the selection's size.
    let onEnterSize: () -> Void
    /// Applies the typed width and height.
    let onCommitSize: () -> Void
    /// Leaves the size fields without changing the selection.
    let onCancelSizeEntry: () -> Void

    @State private var isCopyHovered = false

    /// The tools on the toolbar: Select, then every tool not taken off it in Settings.
    private var toolbarTools: [AnnotationToolKind] {
        AnnotationToolKind.allCases.filter { !state.hiddenTools.contains($0) || $0 == .select }
    }

    /// The tools taken off the toolbar, listed in the More Tools row.
    private var hiddenTools: [AnnotationToolKind] {
        AnnotationToolKind.customizable.filter { state.hiddenTools.contains($0) }
    }

    /// The rows that open under the primary bar (or over it, when the bar sits above the
    /// selection), nearest the bar first.
    private enum Panel: Hashable {
        case toast, moreTools, moreActions, sizeBar, barcode, beautify, subPanel
    }

    private var visiblePanels: [Panel] {
        var panels: [Panel] = []
        if let toast = state.statusToast, !toast.isEmpty { panels.append(.toast) }
        if state.showsMoreTools && !hiddenTools.isEmpty && !state.hasSeveralWindows { panels.append(.moreTools) }
        if state.showsMoreActions { panels.append(.moreActions) }
        if state.showsSizeBar && !state.editOnlyMode && !state.hasSeveralWindows { panels.append(.sizeBar) }
        if !state.detectedBarcodes.isEmpty { panels.append(.barcode) }
        if state.beautifyEnabled && !state.hasSeveralWindows { panels.append(.beautify) }
        if state.showsSubPanel { panels.append(.subPanel) }
        // Stacked upward, the nearest row is the last one in the column.
        return state.panelsAbove ? panels.reversed() : panels
    }

    var body: some View {
        let panelTransition = AnyTransition.opacity.combined(with: .move(edge: state.panelsAbove ? .bottom : .top))
        VStack(alignment: .leading, spacing: 6) {
            if state.panelsAbove {
                ForEach(visiblePanels, id: \.self) { panel in
                    panelView(panel).transition(panelTransition)
                }
                primaryBar
            } else {
                primaryBar
                ForEach(visiblePanels, id: \.self) { panel in
                    panelView(panel).transition(panelTransition)
                }
            }
        }
        .animation(.easeOut(duration: 0.14), value: state.showsSubPanel)
        .animation(.easeOut(duration: 0.14), value: state.beautifyEnabled)
        .animation(.easeOut(duration: 0.14), value: state.showsMoreActions)
        .animation(.easeOut(duration: 0.14), value: state.showsMoreTools)
        .animation(.easeOut(duration: 0.14), value: state.showsSizeBar)
        .animation(.easeOut(duration: 0.14), value: state.detectedBarcodes)
        .animation(.easeOut(duration: 0.14), value: state.barcodeBarExpanded)
        .animation(.easeOut(duration: 0.14), value: state.statusToast)
    }

    @ViewBuilder
    private func panelView(_ panel: Panel) -> some View {
        switch panel {
        case .toast:
            if let toast = state.statusToast {
                toastView(toast)
            }
        case .moreTools:
            moreToolsBar
        case .moreActions:
            moreActionsBar
        case .sizeBar:
            sizeBar
        case .barcode:
            if state.barcodeBarExpanded {
                barcodeRecognitionBar
            } else {
                barcodeBadge
            }
        case .beautify:
            beautifyBar
        case .subPanel:
            contextualSubPanel
        }
    }

    /// Every overlay message comes through here: what was done, why an action could not start,
    /// or a note. The icon and outline tell them apart at a glance.
    private func toastView(_ toast: String) -> some View {
        let kind = state.statusToastKind
        return HStack(spacing: 6) {
            Image(systemName: kind.symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(kind.tint)
            Text(toast)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(FloatingBarStyle.primaryText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(FloatingBarStyle.background, in: Capsule())
        .overlay(Capsule().stroke(kind.tint.opacity(0.45), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.28), radius: 8, y: 3)
    }

    /// The tools taken off the toolbar, with their names and keys; picking one closes the row.
    private var moreToolsBar: some View {
        HStack(spacing: 4) {
            ForEach(hiddenTools) { tool in
                MoreActionButton(
                    symbol: tool.symbolName,
                    title: tool.displayName,
                    key: tool.shortcutKey,
                    disabled: false,
                    isSelected: state.activeTool == tool,
                    action: {
                        state.activeTool = state.activeTool == tool ? .select : tool
                        state.showsMoreTools = false
                    }
                )
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(FloatingBarStyle.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(FloatingBarStyle.primaryText.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.34), radius: 12, y: 5)
    }

    /// The less frequent actions, with their names and keys spelled out.
    private var moreActionsBar: some View {
        // Three groups: other capture modes, changes to this capture, and other ways to finish it.
        HStack(spacing: 4) {
            if !state.editOnlyMode {
                MoreActionButton(
                    symbol: "arrow.up.and.down.square",
                    title: L10n.t("长截图", "Scrolling Capture"),
                    key: "S",
                    disabled: false,
                    action: onStartScrollCapture
                )
                MoreActionButton(
                    symbol: "video.fill",
                    title: L10n.t("录屏", "Record"),
                    key: "W",
                    disabled: false,
                    action: onStartRecord
                )
                barDivider
                MoreActionButton(
                    symbol: "aspectratio",
                    title: L10n.t("尺寸", "Size"),
                    key: "",
                    disabled: state.hasSeveralWindows,
                    help: L10n.t("输入宽高，或选比例、常用尺寸（也可点击选区上方的尺寸）", "Enter a size, or pick a ratio or a common size (or click the size above the selection)"),
                    action: {
                        state.showsSizeBar.toggle()
                        state.showsMoreActions = false
                    }
                )
            }
            MoreActionButton(
                symbol: state.isSmartRedacting ? "hourglass" : "wand.and.stars",
                title: L10n.t("自动打码", "Auto-Redact"),
                key: "I",
                disabled: state.isSmartRedacting,
                help: L10n.t("在本机识别并打码邮箱、手机号和 Token", "Find and redact emails, phone numbers, and tokens, on this Mac"),
                action: onSmartRedact
            )
            barDivider
            MoreActionButton(
                symbol: "text.viewfinder",
                title: L10n.t("识别文字", "Recognize Text"),
                key: "O",
                disabled: false,
                action: onOCR
            )
            MoreActionButton(
                symbol: "square.and.arrow.down.on.square",
                title: L10n.t("另存为…", "Save As…"),
                key: "⌘⇧S",
                disabled: false,
                action: onSaveAs
            )
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(FloatingBarStyle.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(FloatingBarStyle.primaryText.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.34), radius: 12, y: 5)
    }

    /// The collapsed form of the code bar: what was found, and a click to see it.
    private var barcodeBadge: some View {
        let count = state.detectedBarcodes.count
        let isQR = state.detectedBarcodes.first?.symbologyName == "QR Code"
        let label = count > 1
            ? L10n.t("发现 \(count) 个码", "\(count) codes found")
            : (isQR ? L10n.t("发现二维码", "QR code found") : L10n.t("发现条形码", "Barcode found"))
        return Button {
            state.barcodeBarExpanded = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: isQR ? "qrcode.viewfinder" : "barcode.viewfinder")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.green)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.92))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.6))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(FloatingBarStyle.background, in: Capsule())
            .overlay(Capsule().stroke(Color.green.opacity(0.45), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.28), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .iconHelp(L10n.t("显示内容、复制或打开链接", "Show the content, copy it, or open the link"))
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
                .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.9))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.green.opacity(0.25), in: Capsule())

            Text(barcode.payload)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.95))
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
                    .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.85))
                    .iconHelp(L10n.t("上一个码", "Previous code"))

                    Text("\(safeIdx + 1)/\(count)")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.75))

                    Button {
                        state.selectedBarcodeIndex = (safeIdx + 1) % count
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 18, height: 20)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.85))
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
                .background(FloatingBarStyle.primaryText.opacity(0.16), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .foregroundStyle(FloatingBarStyle.primaryText)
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

            Button {
                state.barcodeBarExpanded = false
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 18, height: 20)
            }
            .buttonStyle(.plain)
            .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.7))
            .iconHelp(L10n.t("收起", "Collapse"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(FloatingBarStyle.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                ForEach(toolbarTools) { kind in
                    let isSelected = state.activeTool == kind
                    ToolbarIconButton(
                        symbol: kind.symbolName,
                        isSelected: isSelected,
                        activeColor: Color.accentColor,
                        disabled: state.hasSeveralWindows && kind != .select,
                        help: kind.tooltip,
                        keyHint: kind.shortcutKey
                    ) {
                        state.activeTool = isSelected ? .select : kind
                    }
                }
                if !hiddenTools.isEmpty {
                    // Shows the tool in use when it is one of these, so the toolbar always says
                    // which tool is drawing.
                    let activeHidden = hiddenTools.first { $0 == state.activeTool }
                    ToolbarIconButton(
                        symbol: activeHidden?.symbolName ?? "chevron.down",
                        isSelected: activeHidden != nil || state.showsMoreTools,
                        activeColor: Color.accentColor,
                        disabled: state.hasSeveralWindows,
                        help: L10n.t("更多工具：", "More Tools: ") + hiddenTools.map(\.displayName).joined(separator: L10n.t("、", ", "))
                    ) {
                        state.showsMoreTools.toggle()
                        if state.showsMoreTools { state.showsMoreActions = false }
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
                    isSelected: state.beautifyEnabled && !state.hasSeveralWindows,
                    activeColor: Color.indigo,
                    disabled: state.hasSeveralWindows,
                    help: state.hasSeveralWindows
                        ? L10n.t("美化只用于一个区域或一个窗口", "Beautify works with one area or one window")
                        : L10n.t("美化：加设备外壳和背景", "Beautify: Device Frame & Backdrop")
                ) {
                    state.beautifyEnabled.toggle()
                }
            }

            barDivider

            // Output actions. Scrolling capture, recording, text recognition, and auto-redact are
            // behind "More" so the toolbar fits over small selections and small screens.
            HStack(spacing: 2) {
                ToolbarIconButton(
                    // Auto-redact can be started with I while the row is closed; its progress shows here.
                    symbol: state.isSmartRedacting ? "hourglass" : "ellipsis.circle",
                    isSelected: state.showsMoreActions,
                    activeColor: Color.accentColor,
                    disabled: false,
                    help: state.editOnlyMode
                        ? L10n.t("更多：识别文字、自动打码", "More: Recognize Text, Auto-Redact")
                        : L10n.t("更多：长截图、录屏、识别文字、自动打码", "More: Scrolling Capture, Record, Recognize Text, Auto-Redact")
                ) {
                    state.showsMoreActions.toggle()
                }
                ToolbarIconButton(
                    symbol: "pin",
                    isSelected: false,
                    activeColor: Color.accentColor,
                    disabled: false,
                    help: L10n.t("贴图 (T)", "Pin (T)"),
                    action: onPin
                )
                ToolbarIconButton(
                    symbol: "square.and.arrow.down",
                    isSelected: false,
                    activeColor: Color.accentColor,
                    disabled: false,
                    help: L10n.t("保存 (Space / ⌘S)", "Save (Space / ⌘S)"),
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
                .help(L10n.t("复制 (Enter)", "Copy (Enter)"))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: OverlayToolbarMetrics.primaryBarHeight)
        .background(FloatingBarStyle.background, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(FloatingBarStyle.primaryText.opacity(state.isDraggingToolbar ? 0.34 : 0.16), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.38), radius: 14, y: 6)
    }

    // MARK: - Secondary Contextual Sub-Panel (Size, Opacity, Colors, Tool Options)

    /// The options for the tool in use, or for the selected annotation; pins show the same row.
    private var contextualSubPanel: some View {
        AnnotationOptionsPanel(
            model: state,
            tool: state.effectiveSubPanelTool,
            onPickCustomColor: onPickCustomColor,
            onDelete: state.selectedAnnotationTool != nil ? onDeleteSelected : nil
        )
    }

    // MARK: - Size Bar (exact size, ratios, common sizes)

    private static let aspectRatios: [(label: String, ratio: CGFloat)] = [
        ("1:1", 1), ("4:3", 4.0 / 3.0), ("3:2", 3.0 / 2.0), ("16:9", 16.0 / 9.0), ("9:16", 9.0 / 16.0)
    ]
    private static let commonSizes: [(width: Int, height: Int)] = [
        (1280, 720), (1920, 1080), (1080, 1080)
    ]

    private var sizeBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "aspectratio")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.75))
                .accessibilityHidden(true)

            if state.isEnteringSize {
                sizeEntryRow
            } else {
                sizePresetChips
            }

            Button {
                state.showsSizeBar = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .frame(width: 18, height: 20)
            }
            .buttonStyle(.plain)
            .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.7))
            .iconHelp(L10n.t("收起", "Close"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(FloatingBarStyle.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(FloatingBarStyle.primaryText.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.32), radius: 10, y: 4)
    }

    /// Width × height fields, in pixels. Return applies, Esc goes back to the chips, Tab moves
    /// between the two fields.
    private var sizeEntryRow: some View {
        HStack(spacing: 6) {
            SizeEntryField(
                kind: .width,
                text: $state.sizeEntryWidth,
                focus: $state.sizeEntryFocus,
                placeholder: L10n.t("宽", "Width"),
                onSubmit: onCommitSize,
                onCancel: onCancelSizeEntry
            )
            .frame(width: 64, height: 22)
            .accessibilityLabel(L10n.t("宽（像素）", "Width in pixels"))

            Text("×")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.7))
                .accessibilityHidden(true)

            SizeEntryField(
                kind: .height,
                text: $state.sizeEntryHeight,
                focus: $state.sizeEntryFocus,
                placeholder: L10n.t("高", "Height"),
                onSubmit: onCommitSize,
                onCancel: onCancelSizeEntry
            )
            .frame(width: 64, height: 22)
            .accessibilityLabel(L10n.t("高（像素）", "Height in pixels"))

            Text("px")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.6))

            barDivider

            sizeChip(L10n.t("应用", "Apply"), help: L10n.t("改成这个尺寸，保持中心（回车）", "Use this size, keeping the center (Return)"), action: onCommitSize)
            sizeChip(L10n.t("返回", "Back"), help: L10n.t("不改尺寸，回到比例和常用尺寸（Esc）", "Keep the size and go back to ratios and common sizes (Esc)"), action: onCancelSizeEntry)
        }
    }

    private var sizePresetChips: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Self.aspectRatios, id: \.label) { item in
                    sizeChip(item.label, help: L10n.t("改成 \(item.label)，保持中心", "Make it \(item.label), keeping the center")) {
                        onApplyAspectRatio(item.ratio)
                    }
                }
            }

            barDivider

            HStack(spacing: 4) {
                ForEach(Self.commonSizes, id: \.width) { size in
                    let label = "\(size.width)×\(size.height)"
                    sizeChip(label, help: L10n.t("改成 \(label) 像素，保持中心", "Make it \(label) pixels, keeping the center")) {
                        onApplyPixelSize(size.width, size.height)
                    }
                }
            }

            barDivider

            sizeChip(L10n.t("输入尺寸…", "Enter Size…"), help: L10n.t("输入宽和高（像素）", "Type a width and height in pixels"), action: onEnterSize)
        }
    }

    private func sizeChip(_ title: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(FloatingBarStyle.primaryText.opacity(0.12))
                .foregroundStyle(FloatingBarStyle.primaryText)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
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
                                    .fill(selected ? FloatingBarStyle.primaryText.opacity(0.22) : FloatingBarStyle.primaryText.opacity(0.06))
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
                                    .fill(FloatingBarStyle.primaryText.opacity(0.12))
                                    .overlay(
                                        Image(systemName: "circle.slash")
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.75))
                                    )
                            } else {
                                Circle()
                                    .fill(LinearGradient(colors: preset.swiftUIColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                        }
                        .frame(width: 17, height: 17)
                        .overlay(
                            Circle()
                                .stroke(FloatingBarStyle.primaryText, lineWidth: selected ? 2 : 0.6)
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
        .background(FloatingBarStyle.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.indigo.opacity(0.5), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.32), radius: 10, y: 4)
    }

    private var barDivider: some View {
        Rectangle()
            .fill(FloatingBarStyle.primaryText.opacity(0.16))
            .frame(width: 1, height: 20)
    }
}

// MARK: - High-Responsiveness Toolbar Controls (Large Hit Targets + Hover Feedback)

/// Shared with the annotation options row, which uses it for its delete button.
struct ToolbarIconButton: View {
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
        // The tool in use, Beautify on, or the More row open.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var backgroundColor: Color {
        if disabled { return Color.clear }
        if isSelected { return activeColor }
        if isHovered { return FloatingBarStyle.primaryText.opacity(0.15) }
        return Color.clear
    }

    private var foregroundColor: Color {
        if disabled { return FloatingBarStyle.primaryText.opacity(0.28) }
        if isSelected { return Color.white }
        return FloatingBarStyle.primaryText.opacity(isHovered ? 1.0 : 0.90)
    }
}

/// A labelled button in the "More" row: icon, name, and the key that does the same.
private struct MoreActionButton: View {
    let symbol: String
    let title: String
    let key: String
    let disabled: Bool
    /// The tool in use, for the More Tools row.
    var isSelected: Bool = false
    var help: String? = nil
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .medium))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                if !key.isEmpty {
                    Text(key)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(textColor.opacity(0.6))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(textColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .foregroundStyle(textColor.opacity(disabled ? 0.35 : (isHovered || isSelected ? 1.0 : 0.9)))
            .background(
                isSelected ? Color.accentColor
                    : (isHovered && !disabled ? FloatingBarStyle.primaryText.opacity(0.15) : Color.clear)
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { isHovered = $0 }
        .help(key.isEmpty ? (help ?? title) : (help.map { "\($0) (\(key))" } ?? "\(title) (\(key))"))
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// White on the accent fill of the tool in use; the bar's own text color otherwise.
    private var textColor: Color {
        isSelected ? Color.white : FloatingBarStyle.primaryText
    }
}

// MARK: - Size Entry Field

enum SizeEntryFieldKind: Hashable {
    case width, height

    var other: SizeEntryFieldKind { self == .width ? .height : .width }
}

/// A width or height field for the size row. AppKit's text field, so Return, Esc, and Tab are
/// answered here, by the field's delegate, before they can reach the canvas (where Esc would end
/// the capture).
struct SizeEntryField: NSViewRepresentable {
    let kind: SizeEntryFieldKind
    @Binding var text: String
    /// A request to move the keyboard to a field; the field asked for clears it once it has it.
    @Binding var focus: SizeEntryFieldKind?
    let placeholder: String
    let onSubmit: () -> Void
    let onCancel: () -> Void

    /// Pixel sizes past five digits are no screen's.
    private static let maxDigits = 5

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.delegate = context.coordinator
        field.alignment = .right
        field.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        field.placeholderString = placeholder
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.cell?.isScrollable = true
        field.appearance = NSAppearance(named: .darkAqua)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
        }
        if focus == kind {
            // After this update, once the field is in its window.
            DispatchQueue.main.async {
                let coordinator = context.coordinator
                guard coordinator.parent.focus == kind, let window = field.window else { return }
                window.makeKey()
                window.makeFirstResponder(field)  // selects the whole value, so typing replaces it
                coordinator.parent.focus = nil
            }
        }
    }

    /// Keeps ASCII digits, and full-width ones (typed with a Chinese input method) as ASCII.
    static func digits(in string: String) -> String {
        var result = ""
        for scalar in string.unicodeScalars {
            switch scalar.value {
            case 0x30...0x39:
                result.unicodeScalars.append(scalar)
            case 0xFF10...0xFF19:
                result.unicodeScalars.append(Unicode.Scalar(scalar.value - 0xFF10 + 0x30)!)
            default:
                continue
            }
        }
        return String(result.prefix(maxDigits))
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SizeEntryField

        init(_ parent: SizeEntryField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let digits = SizeEntryField.digits(in: field.stringValue)
            if digits != field.stringValue {
                field.stringValue = digits
            }
            parent.text = digits
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                parent.text = SizeEntryField.digits(in: textView.string)
                parent.onSubmit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
                parent.focus = parent.kind.other
                return true
            default:
                return false
            }
        }
    }
}
