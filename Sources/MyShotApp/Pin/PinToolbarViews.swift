import AppKit
import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// The pin hover bar and accessory (compare / annotate) bar, and the state they share with the pin window.

final class PinControlState: ObservableObject {
    @Published var opacity: Double
    @Published var zoomPercent: Int = 100
    @Published var isHovered: Bool = false
    @Published var isCompactWidth: Bool = false

    // Direct Annotation Mode
    @Published var isAnnotating: Bool = false
    @Published var activeTool: AnnotationToolKind = .arrow
    @Published var selectedColor: FfiRgbaColor = .red
    @Published var strokeWidth: Float = 3.0
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    @Published var annotationCount: Int = 0

    // Translucent UI Comparison Mode
    @Published var isCompareMode: Bool = false
    @Published var isClickThrough: Bool = false
    @Published var showPixelGrid: Bool = false
    @Published var hoverImagePixel: CGPoint? = nil

    var savedOpacityBeforeCompare: Double

    init(opacity: Double) {
        self.opacity = opacity
        self.savedOpacityBeforeCompare = opacity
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
            .iconToggleHelp(L10n.t("直接标注贴图 (A)", "Annotate Pin Directly (A)"), isOn: state.isAnnotating)

            Button(action: onToggleCompare) {
                Image(systemName: "square.on.square.intersection.dashed")
                    .font(.system(size: 12))
                    .frame(width: 22, height: 22)
                    .background(state.isCompareMode ? Color.cyan : Color.clear, in: Circle())
                    .foregroundStyle(state.isCompareMode ? .white : .primary)
            }
            .buttonStyle(.plain)
            .iconHelp(L10n.t("半透明 UI 像素对比模式 (C)", "Translucent UI Pixel Compare Mode (C)"))

            if !state.isCompactWidth {
                Divider().frame(height: 14)

                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { state.opacity },
                        set: { newVal in
                            state.opacity = newVal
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

    private let pinTools: [(AnnotationToolKind, String, String)] = [
        (.select, "cursorarrow", L10n.t("选择：拖动移动，Delete 删除", "Select: drag to move, Delete removes")),
        (.rect, "square", L10n.t("矩形", "Rectangle")),
        (.ellipse, "circle", L10n.t("椭圆", "Ellipse")),
        (.arrow, "arrow.up.right", L10n.t("箭头", "Arrow")),
        (.freehand, "pencil.tip", L10n.t("画笔", "Pen")),
        (.mosaic, "checkerboard.rectangle", L10n.t("马赛克", "Mosaic")),
        (.highlight, "highlighter", L10n.t("高亮", "Highlight")),
        (.text, "textformat", L10n.t("文字", "Text")),
        (.counter, "1.circle", L10n.t("序号", "Step Number"))
    ]

    /// The same colors as the capture editor's palette.
    private let colors: [FfiRgbaColor] = FfiRgbaColor.annotationPalette

    var body: some View {
        VStack(spacing: 5) {
            if state.isCompareMode {
                compareBar
            }
            if state.isAnnotating {
                annotationBar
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
                .foregroundStyle(.white)

            ForEach([0.3, 0.5, 0.7], id: \.self) { preset in
                let isCurrent = abs(state.opacity - preset) < 0.04
                Button {
                    state.opacity = preset
                    onOpacityChange(preset)
                } label: {
                    Text("\(Int(preset * 100))%")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(isCurrent ? Color.cyan : Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }

            Slider(
                value: Binding(
                    get: { state.opacity },
                    set: { newVal in
                        state.opacity = newVal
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
                .background(state.showPixelGrid ? Color.cyan.opacity(0.85) : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .help(L10n.t("显示 16px 对齐网格与像素标尺", "Toggle 16px alignment grid & pixel crosshair"))

            Button(action: onToggleClickThrough) {
                HStack(spacing: 3) {
                    Image(systemName: state.isClickThrough ? "cursorarrow.click.badge.clock" : "hand.tap")
                        .font(.system(size: 11))
                    Text(state.isClickThrough ? L10n.t("穿透中", "Pass-Through") : L10n.t("鼠标穿透", "Click-Through"))
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(state.isClickThrough ? Color.orange : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .help(L10n.t("点击穿透到下方窗口（方向键微调 1px）", "Click through to the window below (arrow keys nudge 1px)"))

            Button(action: onExitCompare) {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .frame(width: 20, height: 20)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .buttonStyle(.plain)
            .iconHelp(L10n.t("退出对比模式", "Exit Compare Mode"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: NSColor(white: 0.11, alpha: 0.94)), in: Capsule())
        .overlay(Capsule().stroke(Color.cyan.opacity(0.55), lineWidth: 1))
        .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
    }

    private var annotationBar: some View {
        HStack(spacing: 5) {
            ForEach(pinTools, id: \.0) { kind, symbol, tip in
                let selected = state.activeTool == kind
                Button {
                    state.activeTool = kind
                } label: {
                    Image(systemName: symbol)
                        .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                        .frame(width: 26, height: 24)
                        .background(selected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .foregroundStyle(selected ? .white : .white.opacity(0.88))
                }
                .buttonStyle(.plain)
                .iconHelp(tip)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }

            Divider().frame(height: 16)

            HStack(spacing: 4) {
                ForEach([Float(2.0), Float(3.5), Float(6.0)], id: \.self) { w in
                    let isSelected = abs(state.strokeWidth - w) < 0.4
                    Button {
                        state.strokeWidth = w
                    } label: {
                        Circle()
                            .fill(isSelected ? Color.accentColor : Color.white.opacity(0.75))
                            .frame(width: CGFloat(w + 4), height: CGFloat(w + 4))
                            .frame(width: 18, height: 18)
                            .background(isSelected ? Color.white.opacity(0.16) : Color.clear, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .iconHelp(L10n.t("线宽 \(Int(w.rounded()))px", "Stroke Width \(Int(w.rounded()))px"))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            Divider().frame(height: 16)

            HStack(spacing: 3) {
                ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                    Button {
                        state.selectedColor = color
                    } label: {
                        Circle()
                            .fill(Color(nsColor: color.nsColor))
                            .frame(width: 13, height: 13)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: state.selectedColor == color ? 2 : 0.6)
                                    .padding(state.selectedColor == color ? -2 : 0)
                            )
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    .iconHelp(color.paletteName ?? L10n.t("颜色", "Color"))
                    .accessibilityAddTraits(state.selectedColor == color ? .isSelected : [])
                }
            }

            Divider().frame(height: 16)

            Button(action: onUndo) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 12))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(state.canUndo ? .white : .white.opacity(0.3))
            }
            .buttonStyle(.plain)
            .disabled(!state.canUndo)
            .iconHelp(L10n.t("撤销 (⌘Z)", "Undo (⌘Z)"))

            Button(action: onRedo) {
                Image(systemName: "arrow.uturn.forward")
                    .font(.system(size: 12))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(state.canRedo ? .white : .white.opacity(0.3))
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
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .foregroundStyle(.white)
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
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .iconHelp(L10n.t("完成标注", "Done Annotating"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: NSColor(white: 0.11, alpha: 0.94)), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.34), radius: 12, y: 4)
    }
}
