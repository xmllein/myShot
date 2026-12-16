import AppKit
import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

enum PinGeometry {
    /// Shorter side a pin can be zoomed down to, unless it starts out smaller than that.
    static let minimumShortSide: CGFloat = 24

    /// Window size for an image shown at `scale` points per pixel. Both sides scale together,
    /// so thin images are never stretched and annotations stay aligned with the pixels.
    static func size(imageWidth: Int, imageHeight: Int, scale: CGFloat) -> NSSize {
        NSSize(width: max(1, CGFloat(imageWidth) * scale), height: max(1, CGFloat(imageHeight) * scale))
    }

    /// Smallest zoom-out scale: a quarter of the base scale, but not so small that the shorter
    /// side drops under `minimumShortSide`, and never above the base scale itself.
    static func minimumScale(imageWidth: Int, imageHeight: Int, baseScale: CGFloat) -> CGFloat {
        let shorter = CGFloat(max(1, min(imageWidth, imageHeight)))
        return min(baseScale, max(baseScale * 0.25, minimumShortSide / shorter))
    }

    /// Frame for a new pin: centered on `anchor` (the captured area, in global AppKit coordinates)
    /// when there is one, else on the visible frame, and kept inside the visible frame.
    static func initialFrame(size: NSSize, anchor: NSRect?, visibleFrame vf: NSRect) -> NSRect {
        let center = anchor.map { NSPoint(x: $0.midX, y: $0.midY) } ?? NSPoint(x: vf.midX, y: vf.midY)
        var x = center.x - size.width * 0.5
        var y = center.y - size.height * 0.5
        x = size.width >= vf.width ? vf.minX : min(max(x, vf.minX), vf.maxX - size.width)
        y = size.height >= vf.height ? vf.maxY - size.height : min(max(y, vf.minY), vf.maxY - size.height)
        return NSRect(origin: NSPoint(x: x, y: y), size: size)
    }
}

final class PinPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class PinAccessoryPanel: NSPanel {
    var onForwardKeyDown: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        if onForwardKeyDown?(event) == true {
            return
        }
        super.keyDown(with: event)
    }

    /// Lets the pin's own ⌘C / ⌘S / ⌘Z win over the app's Edit menu.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), onForwardKeyDown?(event) == true {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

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
        (.rect, "square", L10n.t("矩形", "Rectangle")),
        (.ellipse, "circle", L10n.t("椭圆", "Ellipse")),
        (.arrow, "arrow.up.right", L10n.t("箭头", "Arrow")),
        (.freehand, "pencil.tip", L10n.t("画笔", "Pen")),
        (.mosaic, "checkerboard.rectangle", L10n.t("马赛克", "Mosaic")),
        (.highlight, "highlighter", L10n.t("高亮", "Highlight")),
        (.text, "textformat", L10n.t("文字", "Text"))
    ]

    private let colors: [FfiRgbaColor] = [.red, .orange, .yellow, .green, .cyan, .blue, .black, .white]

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

// MARK: - Pin Interactive Content View (Drawing + UI Pixel Compare)

final class PinContentView: NSView, NSTextFieldDelegate, NSDraggingSource {
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    /// Set by an ⌥-click: the next drag carries the image out (into Finder, Mail, a chat…) instead of moving the pin.
    private var imageDragStartEvent: NSEvent?

    let cgImage: CGImage
    let baseScale: CGFloat
    var currentScale: CGFloat
    let state: PinControlState
    let onClose: () -> Void
    /// New window size; the Bool asks to keep the point under the cursor in place (wheel zoom).
    let onResize: (NSSize, Bool) -> Void
    /// Saves the composited image to the configured folder; when nil, Save asks where to save.
    var onSaveImage: ((CGImage) -> Void)?
    /// Called after the composited image was copied, to confirm it on screen.
    var onCopied: (() -> Void)?
    let onNudge: (CGFloat, CGFloat) -> Void
    let onSyncAccessoryBar: () -> Void

    private struct PinMosaicCacheKey: Hashable {
        let x: Int
        let y: Int
        let w: Int
        let h: Int
        let blockSize: Int
        let mode: Int
    }

    private var hoverBarHost: NSHostingView<PinHoverBarView>?
    private var annotations: [AnnotationItem] = []
    private var undoSnapshots: [[AnnotationItem]] = []
    private var redoSnapshots: [[AnnotationItem]] = []
    private var mosaicPatchCache: [PinMosaicCacheKey: CGImage] = [:]

    private var isDrawing: Bool = false
    private var dragStartLogical: CGPoint = .zero
    private var dragCurrentLogical: CGPoint = .zero
    private var draftFreehand: [FfiPoint] = []
    private var activeTextField: NSTextField?
    private var activeTextLogicalOrigin: CGPoint?

    private var baseLogicalSize: CGSize {
        CGSize(width: CGFloat(cgImage.width) * baseScale, height: CGFloat(cgImage.height) * baseScale)
    }

    private var zoomRatio: CGFloat {
        max(0.05, currentScale / baseScale)
    }

    init(
        frame: NSRect,
        cgImage: CGImage,
        baseScale: CGFloat,
        state: PinControlState,
        onClose: @escaping () -> Void,
        onResize: @escaping (NSSize, Bool) -> Void,
        onNudge: @escaping (CGFloat, CGFloat) -> Void,
        onSyncAccessoryBar: @escaping () -> Void
    ) {
        self.cgImage = cgImage
        self.baseScale = baseScale
        self.currentScale = baseScale
        self.state = state
        self.onClose = onClose
        self.onResize = onResize
        self.onNudge = onNudge
        self.onSyncAccessoryBar = onSyncAccessoryBar
        super.init(frame: frame)

        let barView = PinHoverBarView(
            state: state,
            onOpacityChange: { [weak self] newOpacity in
                self?.window?.alphaValue = CGFloat(newOpacity)
            },
            onToggleAnnotate: { [weak self] in self?.toggleAnnotateMode() },
            onToggleCompare: { [weak self] in self?.toggleCompareMode() },
            onCopy: { [weak self] in self?.copyImage() }
        )
        let host = NSHostingView(rootView: barView)
        addSubview(host)
        self.hoverBarHost = host
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Mode Toggles & Annotation Actions

    func toggleAnnotateMode() {
        commitActiveTextField()
        state.isAnnotating.toggle()
        if state.isAnnotating && state.isClickThrough {
            state.isClickThrough = false
            window?.ignoresMouseEvents = false
        }
        if state.isAnnotating {
            window?.makeKey()
            window?.makeFirstResponder(self)
        }
        onSyncAccessoryBar()
        needsDisplay = true
    }

    func toggleCompareMode() {
        if state.isCompareMode {
            exitCompareMode()
        } else {
            state.savedOpacityBeforeCompare = state.opacity
            state.isCompareMode = true
            state.opacity = 0.50
            window?.alphaValue = 0.50
            window?.makeKey()
            window?.makeFirstResponder(self)
            onSyncAccessoryBar()
            needsDisplay = true
        }
    }

    func exitCompareMode() {
        state.isCompareMode = false
        state.isClickThrough = false
        state.showPixelGrid = false
        state.hoverImagePixel = nil
        window?.ignoresMouseEvents = false
        let restored = max(0.2, min(1.0, state.savedOpacityBeforeCompare))
        state.opacity = restored
        window?.alphaValue = CGFloat(restored)
        onSyncAccessoryBar()
        needsDisplay = true
    }

    func toggleClickThrough() {
        state.isClickThrough.toggle()
        if state.isClickThrough {
            commitActiveTextField()
            state.isAnnotating = false
        }
        window?.ignoresMouseEvents = state.isClickThrough
        onSyncAccessoryBar()
        needsDisplay = true
    }

    func togglePixelGrid() {
        state.showPixelGrid.toggle()
        needsDisplay = true
    }

    func performUndo() {
        guard let prev = undoSnapshots.popLast() else { return }
        redoSnapshots.append(annotations)
        annotations = prev
        syncUndoState()
        needsDisplay = true
    }

    func performRedo() {
        guard let next = redoSnapshots.popLast() else { return }
        undoSnapshots.append(annotations)
        annotations = next
        syncUndoState()
        needsDisplay = true
    }

    func clearAnnotations() {
        guard !annotations.isEmpty else { return }
        pushUndoSnapshot()
        annotations.removeAll()
        mosaicPatchCache.removeAll()
        syncUndoState()
        needsDisplay = true
    }

    private func pushUndoSnapshot() {
        undoSnapshots.append(annotations)
        if undoSnapshots.count > 50 { undoSnapshots.removeFirst() }
        redoSnapshots.removeAll()
        syncUndoState()
    }

    private func syncUndoState() {
        state.canUndo = !undoSnapshots.isEmpty
        state.canRedo = !redoSnapshots.isEmpty
        state.annotationCount = annotations.count
    }

    // MARK: - Layout & Tracking

    override func layout() {
        super.layout()
        guard let host = hoverBarHost else { return }
        let fit = host.fittingSize
        let x = (bounds.width - fit.width) * 0.5
        host.frame = CGRect(x: x, y: 8, width: fit.width, height: fit.height)
        // Thin pins are no longer stretched to 80pt, so hide the bar when it would not fit;
        // the right-click menu offers the same actions.
        host.isHidden = bounds.width < 92 || bounds.height < fit.height + 16
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        state.isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        state.isHovered = false
        if state.hoverImagePixel != nil {
            state.hoverImagePixel = nil
            needsDisplay = true
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if state.isCompareMode && state.showPixelGrid {
            let pxX = (pt.x / max(1, bounds.width)) * CGFloat(cgImage.width)
            let pxY = (pt.y / max(1, bounds.height)) * CGFloat(cgImage.height)
            state.hoverImagePixel = CGPoint(x: pxX.rounded(), y: pxY.rounded())
            needsDisplay = true
        }
        if state.isAnnotating {
            if let host = hoverBarHost, !host.isHidden, host.frame.contains(pt) {
                NSCursor.arrow.set()
            } else if state.activeTool == .text {
                NSCursor.iBeam.set()
            } else {
                NSCursor.crosshair.set()
            }
        } else {
            NSCursor.arrow.set()
        }
    }

    // MARK: - Coordinate Helpers

    private func viewToLogical(_ pt: CGPoint) -> CGPoint {
        let z = zoomRatio
        return CGPoint(
            x: max(0, min(baseLogicalSize.width, pt.x / z)),
            y: max(0, min(baseLogicalSize.height, pt.y / z))
        )
    }

    private func ffiRectFrom(_ a: CGPoint, _ b: CGPoint) -> FfiRect {
        FfiRect(
            min: FfiPoint(x: Float(min(a.x, b.x)), y: Float(min(a.y, b.y))),
            max: FfiPoint(x: Float(max(a.x, b.x)), y: Float(max(a.y, b.y)))
        )
    }

    private func currentStyle() -> FfiAnnotationStyle {
        FfiAnnotationStyle(
            color: state.selectedColor,
            stroke_width: state.strokeWidth,
            font_size: 18.0,
            opacity: 1.0,
            curved_arrow: false,
            text_bold: true,
            text_background: true
        )
    }

    // MARK: - Inline Text Annotation

    private func beginTextAnnotation(at logicalPt: CGPoint, viewPt: CGPoint) {
        commitActiveTextField()
        let tfWidth = min(180, max(72, bounds.width - 8))
        let tfHeight: CGFloat = 28
        let tfX = max(4, min(viewPt.x, bounds.width - tfWidth - 4))
        let tfY = max(4, min(viewPt.y - 12, bounds.height - tfHeight - 4))
        let tf = NSTextField(frame: NSRect(x: tfX, y: tfY, width: tfWidth, height: tfHeight))
        tf.font = NSFont.systemFont(ofSize: max(12, 18.0 * zoomRatio), weight: .bold)
        tf.textColor = state.selectedColor.nsColor
        tf.backgroundColor = NSColor(white: 0.08, alpha: 0.80)
        tf.drawsBackground = true
        tf.isBordered = true
        tf.focusRingType = .none
        tf.placeholderString = L10n.t("输入文字，回车确认", "Type & Enter")
        tf.delegate = self
        addSubview(tf)
        window?.makeFirstResponder(tf)
        activeTextField = tf
        activeTextLogicalOrigin = logicalPt
    }

    private func commitActiveTextField() {
        guard let tf = activeTextField, let origin = activeTextLogicalOrigin else { return }
        let text = tf.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        tf.removeFromSuperview()
        activeTextField = nil
        activeTextLogicalOrigin = nil
        window?.makeFirstResponder(self)
        if !text.isEmpty {
            pushUndoSnapshot()
            annotations.append(.text(
                position: FfiPoint(x: Float(origin.x), y: Float(origin.y)),
                content: text,
                style: currentStyle()
            ))
            syncUndoState()
            needsDisplay = true
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commitActiveTextField()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            activeTextField?.removeFromSuperview()
            activeTextField = nil
            activeTextLogicalOrigin = nil
            window?.makeFirstResponder(self)
            return true
        }
        return false
    }

    // MARK: - Rendering

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // 1. Draw base Retina image right-side up in flipped view
        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(cgImage, in: bounds)
        ctx.restoreGState()

        // 2. Render vector annotations scaled cleanly to current zoom
        let z = zoomRatio
        if !annotations.isEmpty || isDrawing {
            ctx.saveGState()
            for item in annotations {
                drawAnnotation(ctx: ctx, item: item, zoom: z)
            }
            if isDrawing {
                drawDraftAnnotation(ctx: ctx, zoom: z)
            }
            ctx.restoreGState()
        }

        // 3. Compare Mode visual aids: cyan dashed boundary + optional 16px alignment grid & pixel crosshair
        if state.isCompareMode {
            ctx.saveGState()
            if state.showPixelGrid {
                let step = max(6.0, 16.0 * z)
                ctx.setStrokeColor(NSColor.systemCyan.withAlphaComponent(0.24).cgColor)
                ctx.setLineWidth(0.75)
                var gx = step
                while gx < bounds.width {
                    ctx.move(to: CGPoint(x: gx, y: 0))
                    ctx.addLine(to: CGPoint(x: gx, y: bounds.height))
                    gx += step
                }
                var gy = step
                while gy < bounds.height {
                    ctx.move(to: CGPoint(x: 0, y: gy))
                    ctx.addLine(to: CGPoint(x: bounds.width, y: gy))
                    gy += step
                }
                ctx.strokePath()

                if let px = state.hoverImagePixel {
                    let vx = (px.x / max(1, CGFloat(cgImage.width))) * bounds.width
                    let vy = (px.y / max(1, CGFloat(cgImage.height))) * bounds.height
                    ctx.setStrokeColor(NSColor.systemCyan.withAlphaComponent(0.85).cgColor)
                    ctx.setLineWidth(1.0)
                    ctx.move(to: CGPoint(x: vx, y: 0))
                    ctx.addLine(to: CGPoint(x: vx, y: bounds.height))
                    ctx.move(to: CGPoint(x: 0, y: vy))
                    ctx.addLine(to: CGPoint(x: bounds.width, y: vy))
                    ctx.strokePath()

                    let label = "X:\(Int(px.x)) Y:\(Int(px.y)) (\(cgImage.width)×\(cgImage.height))"
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .semibold),
                        .foregroundColor: NSColor.white
                    ]
                    let sz = (label as NSString).size(withAttributes: attrs)
                    let pill = CGRect(
                        x: min(bounds.width - sz.width - 14, max(6, vx + 10)),
                        y: min(bounds.height - sz.height - 10, max(6, vy + 10)),
                        width: sz.width + 10,
                        height: sz.height + 5
                    )
                    ctx.setFillColor(NSColor(white: 0.08, alpha: 0.84).cgColor)
                    ctx.addPath(CGPath(roundedRect: pill, cornerWidth: 4, cornerHeight: 4, transform: nil))
                    ctx.fillPath()
                    (label as NSString).draw(at: CGPoint(x: pill.minX + 5, y: pill.minY + 2.5), withAttributes: attrs)
                }
            }

            let borderRect = bounds.insetBy(dx: 1, dy: 1)
            ctx.setStrokeColor((state.isClickThrough ? NSColor.systemOrange : NSColor.systemCyan).withAlphaComponent(0.9).cgColor)
            ctx.setLineWidth(1.8)
            ctx.setLineDash(phase: 0, lengths: [6, 4])
            ctx.stroke(borderRect)
            ctx.restoreGState()
        }
    }

    private func drawAnnotation(ctx: CGContext, item: AnnotationItem, zoom z: CGFloat) {
        let toViewPt: (FfiPoint) -> CGPoint = { CGPoint(x: CGFloat($0.x) * z, y: CGFloat($0.y) * z) }
        let toViewRect: (FfiRect) -> CGRect = { r in
            let p0 = toViewPt(r.min)
            let p1 = toViewPt(r.max)
            return CGRect(x: min(p0.x, p1.x), y: min(p0.y, p1.y), width: abs(p1.x - p0.x), height: abs(p1.y - p0.y))
        }

        switch item {
        case let .rect(r, style, _):
            ctx.setStrokeColor(style.color.nsColor(opacity: style.opacity).cgColor)
            ctx.setLineWidth(max(1.0, CGFloat(style.stroke_width) * z))
            ctx.stroke(toViewRect(r))
        case let .ellipse(r, style):
            ctx.setStrokeColor(style.color.nsColor(opacity: style.opacity).cgColor)
            ctx.setLineWidth(max(1.0, CGFloat(style.stroke_width) * z))
            ctx.strokeEllipse(in: toViewRect(r))
        case let .arrow(start, end, style):
            ImageExportEngine.drawTaperedArrow(
                ctx: ctx,
                start: toViewPt(start),
                end: toViewPt(end),
                strokeWidth: max(1.0, CGFloat(style.stroke_width) * z),
                color: style.color.nsColor(opacity: style.opacity),
                curved: style.curved_arrow
            )
        case let .freehand(points, style):
            guard points.count >= 2 else { return }
            ctx.setStrokeColor(style.color.nsColor(opacity: style.opacity).cgColor)
            ctx.setLineWidth(max(1.0, CGFloat(style.stroke_width) * z))
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: toViewPt(points[0]))
            for p in points.dropFirst() {
                ctx.addLine(to: toViewPt(p))
            }
            ctx.strokePath()
        case let .mosaic(r, blockSize, mode, opacity):
            let vr = toViewRect(r)
            let imgScaleX = CGFloat(cgImage.width) / max(1, bounds.width)
            let imgScaleY = CGFloat(cgImage.height) / max(1, bounds.height)
            let cropPx = CGRect(
                x: vr.minX * imgScaleX,
                y: vr.minY * imgScaleY,
                width: vr.width * imgScaleX,
                height: vr.height * imgScaleY
            ).intersection(CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
            if !cropPx.isNull, cropPx.width >= 2, cropPx.height >= 2 {
                let cacheKey = PinMosaicCacheKey(
                    x: Int(cropPx.origin.x.rounded()),
                    y: Int(cropPx.origin.y.rounded()),
                    w: Int(cropPx.width.rounded()),
                    h: Int(cropPx.height.rounded()),
                    blockSize: Int(blockSize),
                    mode: mode == .pixelate ? 0 : 1
                )
                let patch: CGImage?
                if let cached = mosaicPatchCache[cacheKey] {
                    patch = cached
                } else if let rendered = ImageExportEngine.renderMosaicPatch(
                    source: cgImage,
                    cropRectPx: cropPx,
                    blockSize: blockSize,
                    mode: mode,
                    scale: 1.0 / baseScale
                ) {
                    if mosaicPatchCache.count > 64 {
                        mosaicPatchCache.removeAll()
                    }
                    mosaicPatchCache[cacheKey] = rendered
                    patch = rendered
                } else {
                    patch = nil
                }
                if let patch {
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(opacity))
                    ctx.translateBy(x: 0, y: vr.minY + vr.maxY)
                    ctx.scaleBy(x: 1, y: -1)
                    ctx.draw(patch, in: vr)
                    ctx.restoreGState()
                }
            }
        case let .highlight(r, color):
            ctx.setFillColor(color.nsColor.withAlphaComponent(0.37).cgColor)
            ctx.fill(toViewRect(r))
        case let .text(pos, content, style):
            ImageExportEngine.drawStyledText(ctx: ctx, at: toViewPt(pos), content: content, style: style, scale: z)
        case .counter:
            break
        }
    }

    private func drawDraftAnnotation(ctx: CGContext, zoom z: CGFloat) {
        let style = currentStyle()
        let r = ffiRectFrom(dragStartLogical, dragCurrentLogical)
        switch state.activeTool {
        case .rect:
            drawAnnotation(ctx: ctx, item: .rect(rect: r, style: style, corner_radius: 0), zoom: z)
        case .ellipse:
            drawAnnotation(ctx: ctx, item: .ellipse(rect: r, style: style), zoom: z)
        case .arrow:
            drawAnnotation(ctx: ctx, item: .arrow(
                start: FfiPoint(x: Float(dragStartLogical.x), y: Float(dragStartLogical.y)),
                end: FfiPoint(x: Float(dragCurrentLogical.x), y: Float(dragCurrentLogical.y)),
                style: style
            ), zoom: z)
        case .freehand:
            drawAnnotation(ctx: ctx, item: .freehand(points: draftFreehand, style: style), zoom: z)
        case .mosaic:
            drawAnnotation(ctx: ctx, item: .mosaic(rect: r, block_size: 12, mode: .pixelate, opacity: 1.0), zoom: z)
        case .highlight:
            drawAnnotation(ctx: ctx, item: .highlight(rect: r, color: style.color), zoom: z)
        default:
            break
        }
    }

    // MARK: - Mouse & Keyboard Events

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        if state.isAnnotating {
            if activeTextField != nil {
                commitActiveTextField()
                return
            }
            let logical = viewToLogical(pt)
            if state.activeTool == .text {
                beginTextAnnotation(at: logical, viewPt: pt)
                return
            }
            isDrawing = true
            dragStartLogical = logical
            dragCurrentLogical = logical
            if state.activeTool == .freehand {
                draftFreehand = [FfiPoint(x: Float(logical.x), y: Float(logical.y))]
            }
            needsDisplay = true
            return
        }

        if event.clickCount == 2 {
            onClose()
            return
        }
        if event.modifierFlags.contains(.option) {
            imageDragStartEvent = event
            return
        }
        window?.performDrag(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        if let start = imageDragStartEvent {
            imageDragStartEvent = nil
            beginImageDrag(with: start)
            return
        }
        guard state.isAnnotating, isDrawing else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let logical = viewToLogical(pt)
        dragCurrentLogical = logical
        if state.activeTool == .freehand {
            draftFreehand.append(FfiPoint(x: Float(logical.x), y: Float(logical.y)))
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        imageDragStartEvent = nil
        guard state.isAnnotating, isDrawing else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let logical = viewToLogical(pt)
        dragCurrentLogical = logical
        isDrawing = false

        let w = abs(dragCurrentLogical.x - dragStartLogical.x)
        let h = abs(dragCurrentLogical.y - dragStartLogical.y)
        let r = ffiRectFrom(dragStartLogical, dragCurrentLogical)
        let style = currentStyle()

        var newItem: AnnotationItem?
        switch state.activeTool {
        case .rect where w >= 2 && h >= 2:
            newItem = .rect(rect: r, style: style, corner_radius: 0)
        case .ellipse where w >= 2 && h >= 2:
            newItem = .ellipse(rect: r, style: style)
        case .arrow where hypot(w, h) >= 3:
            newItem = .arrow(
                start: FfiPoint(x: Float(dragStartLogical.x), y: Float(dragStartLogical.y)),
                end: FfiPoint(x: Float(dragCurrentLogical.x), y: Float(dragCurrentLogical.y)),
                style: style
            )
        case .freehand where draftFreehand.count >= 2:
            newItem = .freehand(points: draftFreehand, style: style)
        case .mosaic where w >= 4 && h >= 4:
            newItem = .mosaic(rect: r, block_size: 12, mode: .pixelate, opacity: 1.0)
        case .highlight where w >= 2 && h >= 2:
            newItem = .highlight(rect: r, color: style.color)
        default:
            break
        }
        draftFreehand.removeAll()
        if let item = newItem {
            pushUndoSnapshot()
            annotations.append(item)
            syncUndoState()
        }
        needsDisplay = true
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()

        let annTitle = state.isAnnotating
            ? L10n.t("退出直接标注", "Exit Annotation Mode")
            : L10n.t("直接标注贴图 (A)", "Annotate Pin Directly (A)")
        let annItem = NSMenuItem(title: annTitle, action: #selector(menuToggleAnnotate), keyEquivalent: "")
        annItem.target = self
        menu.addItem(annItem)

        let cmpTitle = state.isCompareMode
            ? L10n.t("退出半透明对比模式", "Exit UI Compare Mode")
            : L10n.t("半透明 UI 像素对比模式 (C)", "Translucent UI Compare Mode (C)")
        let cmpItem = NSMenuItem(title: cmpTitle, action: #selector(menuToggleCompare), keyEquivalent: "")
        cmpItem.target = self
        menu.addItem(cmpItem)

        menu.addItem(.separator())

        let resetItem = NSMenuItem(title: L10n.t("重置 1:1 大小", "Reset to 100%"), action: #selector(resetSize), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        let copyItem = NSMenuItem(title: L10n.t("复制图片（含标注）", "Copy Image (with Annotations)"), action: #selector(copyImage), keyEquivalent: "")
        copyItem.target = self
        menu.addItem(copyItem)

        let saveItem = NSMenuItem(title: L10n.t("保存图片（含标注）(⌘S)", "Save Image (with Annotations) (⌘S)"), action: #selector(saveImage), keyEquivalent: "")
        saveItem.target = self
        menu.addItem(saveItem)

        let saveAsItem = NSMenuItem(title: L10n.t("另存为…", "Save As…"), action: #selector(saveImageAs), keyEquivalent: "")
        saveAsItem.target = self
        menu.addItem(saveAsItem)

        menu.addItem(.separator())

        let closeItem = NSMenuItem(title: L10n.t("关闭贴图 (双击 / Esc)", "Close Pin (Double-Click / Esc)"), action: #selector(closePin), keyEquivalent: "")
        closeItem.target = self
        menu.addItem(closeItem)

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func keyDown(with event: NSEvent) {
        if activeTextField != nil {
            super.keyDown(with: event)
            return
        }
        if !handleShortcutKeyDown(event) {
            super.keyDown(with: event)
        }
    }

    /// Lets the pin's own ⌘C / ⌘S / ⌘Z win over the app's Edit menu. While a text annotation is
    /// being typed, `handleShortcutKeyDown` declines and the Edit menu serves the field editor.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let responder = window?.firstResponder
        if event.modifierFlags.contains(.command),
           responder === self || responder === window,
           handleShortcutKeyDown(event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    @discardableResult
    func handleShortcutKeyDown(_ event: NSEvent) -> Bool {
        guard activeTextField == nil else { return false }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if event.keyCode == 53 { // Esc
            if state.isAnnotating {
                toggleAnnotateMode()
            } else if state.isCompareMode {
                exitCompareMode()
            } else {
                onClose()
            }
            return true
        }

        if mods.contains(.command) && chars == "c" {
            copyImage()
            return true
        }
        if mods.contains(.command) && chars == "s" {
            saveImage()
            return true
        }
        if mods.contains(.command) && chars == "z" {
            if mods.contains(.shift) { performRedo() } else { performUndo() }
            return true
        }

        // 1px / 10px keyboard nudging for pixel-perfect UI inspection
        let step: CGFloat = mods.contains(.shift) ? 10.0 : 1.0
        switch event.keyCode {
        case 123: onNudge(-step, 0); return true // Left
        case 124: onNudge(step, 0); return true  // Right
        case 125: onNudge(0, -step); return true // Down
        case 126: onNudge(0, step); return true  // Up
        default: break
        }

        if !mods.contains(.command) {
            if chars == "a" { toggleAnnotateMode(); return true }
            if chars == "c" { toggleCompareMode(); return true }
            if chars == "g", state.isCompareMode { togglePixelGrid(); return true }
        }

        return false
    }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.scrollingDeltaY
        guard abs(dy) > 0.2 else { return }

        if event.modifierFlags.contains(.command) {
            let next = max(0.15, min(1.0, state.opacity + Double(dy) * 0.004))
            state.opacity = next
            window?.alphaValue = CGFloat(next)
        } else {
            let factor = max(0.85, min(1.15, 1.0 + dy * 0.004))
            let minScale = PinGeometry.minimumScale(imageWidth: cgImage.width, imageHeight: cgImage.height, baseScale: baseScale)
            let nextScale = max(minScale, min(baseScale * 4.0, currentScale * factor))
            if abs(nextScale - currentScale) > 1e-4 {
                currentScale = nextScale
                state.zoomPercent = Int(((currentScale / baseScale) * 100.0).rounded())
                onResize(PinGeometry.size(imageWidth: cgImage.width, imageHeight: cgImage.height, scale: currentScale), true)
            }
        }
    }

    func renderCompositedImage() -> CGImage {
        commitActiveTextField()
        guard !annotations.isEmpty else { return cgImage }
        var plainConfig = AppConfigModel.defaultConfig()
        plainConfig.add_shadow = false
        plainConfig.auto_round_corners = false
        plainConfig.beautify_enabled = false
        plainConfig.watermark_enabled = false
        let fullCrop = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        return ImageExportEngine.renderExport(
            source: cgImage,
            cropPx: fullCrop,
            annotations: annotations,
            scale: Float(1.0 / baseScale),
            config: plainConfig,
            beautifyOverride: false,
            watermarkOverride: false
        ) ?? cgImage
    }

    @objc private func menuToggleAnnotate() { toggleAnnotateMode() }
    @objc private func menuToggleCompare() { toggleCompareMode() }

    @objc private func resetSize() {
        currentScale = baseScale
        state.zoomPercent = 100
        onResize(PinGeometry.size(imageWidth: cgImage.width, imageHeight: cgImage.height, scale: baseScale), false)
    }

    @objc func copyImage() {
        let finalImg = renderCompositedImage()
        ClipboardService.copyImage(finalImg, scaleFactor: 1.0 / baseScale)
        onCopied?()
    }

    /// Saves like any other capture: configured folder, format and file name, no dialog.
    @objc func saveImage() {
        guard let onSaveImage else {
            saveImageAs()
            return
        }
        onSaveImage(renderCompositedImage())
    }

    @objc func saveImageAs() {
        let finalImg = renderCompositedImage()
        NSApp.activate(ignoringOtherApps: true)
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png]
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        savePanel.nameFieldStringValue = "myShot_Pin_\(formatter.string(from: Date())).png"
        savePanel.level = .floating
        if savePanel.runModal() == .OK, let url = savePanel.url {
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, finalImg, nil)
                CGImageDestinationFinalize(dest)
            }
        }
    }

    @objc private func closePin() {
        onClose()
    }

    // MARK: - Dragging the image out

    /// Writes the pin (with its annotations) to a temporary PNG and drags that file, which every app accepts.
    private func beginImageDrag(with event: NSEvent) {
        let image = renderCompositedImage()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("myShot-drag", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = dir.appendingPathComponent("myShot_Pin_\(formatter.string(from: Date())).png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return }

        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let preview = NSImage(cgImage: image, size: bounds.size)
        item.setDraggingFrame(bounds, contents: preview)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
}

// MARK: - Pin Window Controller

final class PinWindowController: NSObject, NSWindowDelegate {
    let id: UUID = UUID()
    private let panel: PinPanel
    private let accessoryPanel: PinAccessoryPanel
    private let state: PinControlState
    private var contentView: PinContentView!

    /// - Parameters:
    ///   - anchorRectTopLeft: the captured area on `targetDisplayID`, in that display's top-left
    ///     coordinates. The pin opens centered on it, right where the content was; without it
    ///     (clipboard, history) the pin opens in the middle of the screen.
    ///   - onSave: saves the composited image the way captures are saved; nil asks where to save.
    ///   - onCopied: confirms a copy on screen.
    init(
        cgImage: CGImage,
        targetDisplayID: CGDirectDisplayID? = nil,
        anchorRectTopLeft: CGRect? = nil,
        defaultOpacity: Float,
        onSave: ((CGImage) -> Void)? = nil,
        onCopied: (() -> Void)? = nil,
        onClose: @escaping (UUID) -> Void
    ) {
        let screen: NSScreen?
        if let targetID = targetDisplayID {
            screen = NSScreen.screens.first(where: { ScreenCaptureService.displayID(for: $0) == targetID })
                ?? ScreenCaptureService.screenUnderCursor()
        } else {
            screen = ScreenCaptureService.screenUnderCursor()
        }
        let scale = screen?.backingScaleFactor ?? 2.0
        let baseScale = 1.0 / scale
        let logicalSize = PinGeometry.size(imageWidth: cgImage.width, imageHeight: cgImage.height, scale: baseScale)

        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let anchor: NSRect? = {
            guard let rect = anchorRectTopLeft, targetDisplayID != nil, let frame = screen?.frame else { return nil }
            return NSRect(x: frame.minX + rect.minX, y: frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        }()
        let initialFrame = PinGeometry.initialFrame(size: logicalSize, anchor: anchor, visibleFrame: visibleFrame)
        let origin = initialFrame.origin

        let panel = PinPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.alphaValue = CGFloat(max(0.2, min(1.0, defaultOpacity)))
        self.panel = panel

        let accPanel = PinAccessoryPanel(
            contentRect: NSRect(x: origin.x, y: origin.y - 44, width: 320, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        accPanel.level = .floating
        accPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        accPanel.isOpaque = false
        accPanel.backgroundColor = .clear
        accPanel.hasShadow = false
        self.accessoryPanel = accPanel

        let state = PinControlState(opacity: Double(max(0.2, min(1.0, defaultOpacity))))
        state.isCompactWidth = logicalSize.width < 230
        self.state = state

        super.init()
        panel.delegate = self

        let pinID = self.id
        let cView = PinContentView(
            frame: NSRect(origin: .zero, size: logicalSize),
            cgImage: cgImage,
            baseScale: baseScale,
            state: state,
            onClose: { [weak self] in
                self?.close()
                onClose(pinID)
            },
            onResize: { [weak self] newSize, anchorAtCursor in
                guard let self else { return }
                self.state.isCompactWidth = newSize.width < 230
                let old = self.panel.frame
                // Keep the pixel under the cursor in place while zooming with the wheel.
                let mouse = NSEvent.mouseLocation
                let fx = anchorAtCursor && old.contains(mouse) ? (mouse.x - old.minX) / max(1, old.width) : 0.5
                let fy = anchorAtCursor && old.contains(mouse) ? (mouse.y - old.minY) / max(1, old.height) : 0.5
                let pivot = NSPoint(x: old.minX + old.width * fx, y: old.minY + old.height * fy)
                let nextOrigin = NSPoint(
                    x: pivot.x - newSize.width * fx,
                    y: pivot.y - newSize.height * fy
                )
                self.panel.setFrame(NSRect(origin: nextOrigin, size: newSize), display: true)
                self.syncAccessoryBar()
            },
            onNudge: { [weak self] dx, dy in
                guard let self else { return }
                var frame = self.panel.frame
                frame.origin.x += dx
                frame.origin.y += dy
                self.panel.setFrameOrigin(frame.origin)
                self.syncAccessoryBar()
            },
            onSyncAccessoryBar: { [weak self] in
                self?.syncAccessoryBar()
            }
        )
        cView.onSaveImage = onSave
        cView.onCopied = onCopied
        self.contentView = cView
        panel.contentView = cView

        accPanel.onForwardKeyDown = { [weak cView] event in
            cView?.handleShortcutKeyDown(event) ?? false
        }

        let accView = PinAccessoryBarView(
            state: state,
            onOpacityChange: { [weak panel] newVal in
                panel?.alphaValue = CGFloat(newVal)
            },
            onToggleClickThrough: { [weak cView, weak accPanel] in
                cView?.toggleClickThrough()
                if cView?.state.isClickThrough == true {
                    accPanel?.makeKeyAndOrderFront(nil)
                }
            },
            onTogglePixelGrid: { [weak cView] in cView?.togglePixelGrid() },
            onExitCompare: { [weak cView] in cView?.exitCompareMode() },
            onUndo: { [weak cView] in cView?.performUndo() },
            onRedo: { [weak cView] in cView?.performRedo() },
            onClearAnnotations: { [weak cView] in cView?.clearAnnotations() },
            onCopy: { [weak cView] in cView?.copyImage() },
            onSave: { [weak cView] in cView?.saveImage() },
            onDoneAnnotating: { [weak cView] in cView?.toggleAnnotateMode() }
        )
        accPanel.contentView = NSHostingView(rootView: accView)

        panel.orderFrontRegardless()
    }

    func windowDidMove(_ notification: Notification) {
        syncAccessoryBar()
    }

    private func syncAccessoryBar() {
        let shouldShow = state.isAnnotating || state.isCompareMode
        guard shouldShow, let host = accessoryPanel.contentView else {
            accessoryPanel.orderOut(nil)
            return
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state.isAnnotating || self.state.isCompareMode else {
                self?.accessoryPanel.orderOut(nil)
                return
            }
            let fit = host.fittingSize
            let pf = self.panel.frame
            let sf = self.panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let x = max(sf.minX + 8, min(pf.midX - fit.width * 0.5, sf.maxX - fit.width - 8))
            let y: CGFloat
            if pf.minY - fit.height - 8 >= sf.minY + 8 {
                y = pf.minY - fit.height - 8
            } else {
                y = min(sf.maxY - fit.height - 8, pf.maxY + 8)
            }
            self.accessoryPanel.setFrame(NSRect(x: x, y: y, width: fit.width, height: fit.height), display: true)
            self.accessoryPanel.orderFrontRegardless()
        }
    }

    func close() {
        accessoryPanel.orderOut(nil)
        panel.orderOut(nil)
    }
}
