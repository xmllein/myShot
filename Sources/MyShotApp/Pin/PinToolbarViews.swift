import AppKit
import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// The pin hover bar and accessory (compare / annotate) bar, and the state they share with the pin window.

final class PinControlState: ObservableObject, AnnotationOptionsModel {
    /// Opacity of the pin window itself (the hover bar slider, Compare, ⌘-scroll).
    @Published var windowOpacity: Double
    @Published var zoomPercent: Int = 100
    @Published var isHovered: Bool = false
    @Published var isCompactWidth: Bool = false

    // Direct Annotation Mode
    @Published var isAnnotating: Bool = false
    @Published var activeTool: AnnotationToolKind = .arrow {
        didSet {
            // The options row under the tools changes with the tool, so the bar is resized.
            if oldValue != activeTool {
                applyRememberedToolStyle(activeTool)
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    @Published var annotationCount: Int = 0 {
        didSet {
            // The Clear button shows only while there is something to clear.
            if (oldValue == 0) != (annotationCount == 0) {
                DispatchQueue.main.async { [weak self] in
                    self?.onLayoutChange?()
                }
            }
        }
    }

    // Annotation style, the same options the capture toolbar offers (`AnnotationOptionsModel`).
    @Published var selectedColor: FfiRgbaColor = .red {
        didSet {
            if !isApplyingToolStyle { toolStyles.record(color: selectedColor, for: activeTool) }
        }
    }
    @Published var strokeWidth: Float = 4.0 {
        didSet {
            if !isApplyingToolStyle { toolStyles.record(strokeWidth: strokeWidth, for: activeTool) }
        }
    }
    @Published var fontSize: Float = 20.0
    @Published var opacity: Float = 1.0
    @Published var mosaicBlockSize: UInt32 = 10
    @Published var mosaicMode: MosaicMode = .pixelate
    @Published var mosaicOpacity: Float = 1.0
    @Published var curvedArrow: Bool = false
    @Published var roundedRect: Bool = false
    @Published var textBold: Bool = false
    @Published var textBackground: Bool = false
    @Published var filled: Bool = false
    @Published var textFont: AnnotationTextFont = .system
    @Published var textOutline: Bool = false
    @Published var spotlightDim: Float = AnnotationStyleMemory.defaultSpotlightDim
    @Published var magnifierZoom: Float = AnnotationStyleMemory.defaultMagnifierZoom
    @Published var stampSymbol: String = StampSymbols.defaultSymbol
    @Published var stampSize: Float = AnnotationStyleMemory.defaultStampSize

    /// Tools taken off the toolbars in Settings; their keys still pick them.
    var hiddenTools: Set<AnnotationToolKind> = []
    /// Each tool's own color and width, as in the capture toolbar. A pin starts from the Settings
    /// defaults (`baseColor`, `baseStrokeWidth`).
    private var toolStyles = ToolStyleMemory()
    /// Each tool's default from Settings, used until the tool is given a color or width here.
    private var toolDefaults = ToolStyleMemory.builtInDefaults
    private var baseColor: FfiRgbaColor = .red
    private var baseStrokeWidth: Float = 4.0
    private var isApplyingToolStyle = false

    private func applyRememberedToolStyle(_ tool: AnnotationToolKind) {
        guard tool != .select else { return }
        isApplyingToolStyle = true
        defer { isApplyingToolStyle = false }
        let layout = AnnotationOptionsLayout(tool: tool)
        if layout.showsPalette {
            selectedColor = toolStyles.color(for: tool, defaults: toolDefaults) ?? baseColor
        }
        if layout.showsStrokeWidth {
            strokeWidth = toolStyles.strokeWidth(for: tool, defaults: toolDefaults) ?? baseStrokeWidth
        }
    }

    // Translucent UI Comparison Mode
    @Published var isCompareMode: Bool = false
    @Published var isClickThrough: Bool = false
    @Published var showPixelGrid: Bool = false
    @Published var hoverImagePixel: CGPoint? = nil

    var savedOpacityBeforeCompare: Double

    /// Called when the accessory bar's size may have changed.
    var onLayoutChange: (() -> Void)?

    init(windowOpacity: Double, annotationDefaults: AnnotationDefaults? = nil) {
        self.windowOpacity = windowOpacity
        self.savedOpacityBeforeCompare = windowOpacity
        isApplyingToolStyle = true
        if let defaults = annotationDefaults {
            selectedColor = defaults.color
            strokeWidth = defaults.strokeWidth
            fontSize = defaults.fontSize
            mosaicMode = defaults.mosaicMode
            mosaicBlockSize = defaults.mosaicBlockSize
            toolDefaults = defaults.toolDefaults
        }
        baseColor = selectedColor
        baseStrokeWidth = strokeWidth
        isApplyingToolStyle = false
    }
}

/// What a key typed on a pin does. Tool keys are the capture toolbar's (V R E A L P M H X N U F Z K) and work
/// only while annotating, so A still starts annotating; once annotating, A picks the arrow and
/// Esc or the ✓ button ends it. C (Compare) and G (grid, in Compare) are not tool keys.
enum PinKeyAction: Equatable {
    case selectTool(AnnotationToolKind)
    case toggleAnnotate
    case toggleCompare
    case togglePixelGrid

    /// - Parameter key: the typed character, without modifiers. Keys held with ⌘, ⌥, or ⌃ do nothing here.
    static func forKey(_ key: String, isAnnotating: Bool, isCompareMode: Bool) -> PinKeyAction? {
        let key = key.lowercased()
        if isAnnotating, let tool = AnnotationToolKind(shortcutKey: key) {
            return .selectTool(tool)
        }
        switch key {
        case "a": return .toggleAnnotate
        case "c": return .toggleCompare
        case "g" where isCompareMode: return .togglePixelGrid
        default: return nil
        }
    }
}

// MARK: - Top Hover Bar (Shown on Pin Hover)

struct PinHoverBarView: View {
    @ObservedObject var state: PinControlState
    let onOpacityChange: (Double) -> Void
    let onToggleAnnotate: () -> Void
    let onToggleCompare: () -> Void
    let onCopy: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onToggleAnnotate) {
                Image(systemName: state.isAnnotating ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
                    .font(.system(size: 13))
                    .frame(width: 22, height: 22)
                    .background(state.isAnnotating ? Color.accentColor : Color.clear, in: Circle())
                    .foregroundStyle(state.isAnnotating ? .white : .primary)
            }
            .buttonStyle(.plain)
            .iconToggleHelp(L10n.t("标注 (A)", "Annotate (A)"), isOn: state.isAnnotating)

            Button(action: onToggleCompare) {
                Image(systemName: "square.on.square.intersection.dashed")
                    .font(.system(size: 12))
                    .frame(width: 22, height: 22)
                    .background(state.isCompareMode ? Color.cyan : Color.clear, in: Circle())
                    .foregroundStyle(state.isCompareMode ? .white : .primary)
            }
            .buttonStyle(.plain)
            .iconHelp(L10n.t("对比：半透明叠加 (C)", "Compare: Translucent Overlay (C)"))

            if !state.isCompactWidth {
                Divider().frame(height: 14)

                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { state.windowOpacity },
                        set: { newVal in
                            state.windowOpacity = newVal
                            onOpacityChange(newVal)
                        }
                    ),
                    in: 0.15...1.0
                )
                .controlSize(.mini)
                .frame(width: 68)
                .accessibilityLabel(L10n.t("贴图不透明度", "Pin opacity"))

                Text("\(state.zoomPercent)%")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 34, alignment: .trailing)
            }

            Button(action: onCopy) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 11))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .iconHelp(L10n.t("复制贴图（含标注）(⌘C)", "Copy Image with Annotations (⌘C)"))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.24), radius: 8, y: 3)
        .opacity(state.isHovered && !state.isClickThrough ? 1.0 : 0.0)
        .animation(.easeInOut(duration: 0.14), value: state.isHovered)
    }
}

// MARK: - Detached Floating Accessory Bar (Annotation Tools & UI Compare Controls)

struct PinAccessoryBarView: View {
    @ObservedObject var state: PinControlState
    let onOpacityChange: (Double) -> Void
    let onToggleClickThrough: () -> Void
    let onTogglePixelGrid: () -> Void
    let onExitCompare: () -> Void
    let onUndo: () -> Void
    let onRedo: () -> Void
    let onClearAnnotations: () -> Void
    let onCopy: () -> Void
    let onSave: () -> Void
    let onDoneAnnotating: () -> Void
    let onPickCustomColor: () -> Void

    /// The tools on the bar: Select, then every tool not taken off the toolbars in Settings.
    private var pinTools: [AnnotationToolKind] {
        AnnotationToolKind.allCases.filter { $0 == .select || !state.hiddenTools.contains($0) }
    }

    /// The pin's own tooltip for Select, which moves and deletes but does not resize here.
    private func toolTip(for kind: AnnotationToolKind) -> String {
        kind == .select ? L10n.t("选择：拖动移动，Delete 删除", "Select: drag to move, Delete removes") : kind.displayName
    }

    var body: some View {
        VStack(spacing: 5) {
            if state.isCompareMode {
                compareBar
            }
            if state.isAnnotating {
                annotationBar
                // The same options row as the capture toolbar, for the tool in use.
                if !AnnotationOptionsLayout(tool: state.activeTool).isEmpty {
                    AnnotationOptionsPanel(
                        model: state,
                        tool: state.activeTool,
                        onPickCustomColor: onPickCustomColor
                    )
                }
            }
        }
    }

    private var compareBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.on.square.intersection.dashed")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.cyan)

            Text(L10n.t("对比", "Compare"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(FloatingBarStyle.primaryText)

            ForEach([0.3, 0.5, 0.7], id: \.self) { preset in
                let isCurrent = abs(state.windowOpacity - preset) < 0.04
                Button {
                    state.windowOpacity = preset
                    onOpacityChange(preset)
                } label: {
                    Text("\(Int(preset * 100))%")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(isCurrent ? Color.cyan : FloatingBarStyle.primaryText.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .foregroundStyle(isCurrent ? Color.white : FloatingBarStyle.primaryText)
                }
                .buttonStyle(.plain)
            }

            Slider(
                value: Binding(
                    get: { state.windowOpacity },
                    set: { newVal in
                        state.windowOpacity = newVal
                        onOpacityChange(newVal)
                    }
                ),
                in: 0.15...0.95
            )
            .controlSize(.mini)
            .frame(width: 64)

            Divider().frame(height: 15)

            Button(action: onTogglePixelGrid) {
                HStack(spacing: 3) {
                    Image(systemName: "grid")
                        .font(.system(size: 11))
                    Text(L10n.t("网格", "Grid"))
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(state.showPixelGrid ? Color.cyan.opacity(0.85) : FloatingBarStyle.primaryText.opacity(0.12), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .foregroundStyle(state.showPixelGrid ? Color.white : FloatingBarStyle.primaryText)
            }
            .buttonStyle(.plain)
            .help(L10n.t("显示 16 px 对齐网格和像素十字线 (G)", "Show a 16 px alignment grid and pixel crosshair (G)"))

            Button(action: onToggleClickThrough) {
                HStack(spacing: 3) {
                    Image(systemName: state.isClickThrough ? "cursorarrow.click.badge.clock" : "hand.tap")
                        .font(.system(size: 11))
                    Text(state.isClickThrough ? L10n.t("点击穿透：开", "Click-Through: On") : L10n.t("点击穿透", "Click-Through"))
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(state.isClickThrough ? Color.orange : FloatingBarStyle.primaryText.opacity(0.12), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .foregroundStyle(state.isClickThrough ? Color.white : FloatingBarStyle.primaryText)
            }
            .buttonStyle(.plain)
            .help(L10n.t("点击会落到下方的窗口（方向键移动 1 px）", "Clicks go to the window below (arrow keys move 1 px)"))

            Button(action: onExitCompare) {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .frame(width: 20, height: 20)
                    .foregroundStyle(FloatingBarStyle.primaryText.opacity(0.85))
            }
            .buttonStyle(.plain)
            .iconHelp(L10n.t("退出对比模式", "Exit Compare Mode"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(FloatingBarStyle.background, in: Capsule())
        .overlay(Capsule().stroke(Color.cyan.opacity(0.55), lineWidth: 1))
        .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
    }

    private var annotationBar: some View {
        HStack(spacing: 5) {
            ForEach(pinTools) { kind in
                let selected = state.activeTool == kind
                let tipText = toolTip(for: kind)
                Button {
                    state.activeTool = kind
                } label: {
                    Image(systemName: kind.symbolName)
                        .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                        .frame(width: 26, height: 24)
                        .background(selected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .foregroundStyle(selected ? Color.white : FloatingBarStyle.primaryText.opacity(0.88))
                }
                .buttonStyle(.plain)
                .iconHelp("\(tipText) (\(kind.shortcutKey))", label: tipText)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }

            Divider().frame(height: 16)

            Button(action: onUndo) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 12))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(state.canUndo ? FloatingBarStyle.primaryText : FloatingBarStyle.primaryText.opacity(0.3))
            }
            .buttonStyle(.plain)
            .disabled(!state.canUndo)
            .iconHelp(L10n.t("撤销 (⌘Z)", "Undo (⌘Z)"))

            Button(action: onRedo) {
                Image(systemName: "arrow.uturn.forward")
                    .font(.system(size: 12))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(state.canRedo ? FloatingBarStyle.primaryText : FloatingBarStyle.primaryText.opacity(0.3))
            }
            .buttonStyle(.plain)
            .disabled(!state.canRedo)
            .iconHelp(L10n.t("重做 (⌘⇧Z)", "Redo (⌘⇧Z)"))

            if state.annotationCount > 0 {
                Button(action: onClearAnnotations) {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                        .frame(width: 22, height: 22)
                        .foregroundStyle(Color.red.opacity(0.9))
                }
                .buttonStyle(.plain)
                .iconHelp(L10n.t("清空所有标注", "Clear Annotations"))
            }

            Button(action: onSave) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 11.5))
                    .frame(width: 24, height: 22)
                    .background(FloatingBarStyle.primaryText.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .foregroundStyle(FloatingBarStyle.primaryText)
            }
            .buttonStyle(.plain)
            .iconHelp(L10n.t("保存图片（含标注）(⌘S)", "Save Image with Annotations (⌘S)"))

            Button(action: onCopy) {
                HStack(spacing: 3) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5))
                    Text(L10n.t("复制", "Copy"))
                        .font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            Button(action: onDoneAnnotating) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 22, height: 22)
                    .background(FloatingBarStyle.primaryText.opacity(0.16), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .foregroundStyle(FloatingBarStyle.primaryText)
            }
            .buttonStyle(.plain)
            .iconHelp(L10n.t("完成标注 (Esc)", "Done Annotating (Esc)"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(FloatingBarStyle.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(FloatingBarStyle.primaryText.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.34), radius: 12, y: 4)
    }
}
