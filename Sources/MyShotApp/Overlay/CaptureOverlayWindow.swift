import AppKit
import CoreGraphics
import SwiftUI
import UniformTypeIdentifiers

struct CaptureExportPayload {
    let image: CGImage
    let rawCroppedImage: CGImage?
    let annotationsLocal: [AnnotationItem]
    let selection: CGRect
    let displayID: CGDirectDisplayID
    let scaleFactor: CGFloat
    let sourceAppName: String?
}

enum CaptureOverlayResult {
    case cancel
    case copy(CaptureExportPayload)
    case pin(CaptureExportPayload)
    case save(CaptureExportPayload)
    /// Save to a file the user chose with ⌘⇧S.
    case saveAs(CaptureExportPayload, URL)
    /// The image to read, and its pixels per point.
    case ocr(CGImage, CGFloat)
    case startScrollCapture(CGRect, CGDirectDisplayID, CGFloat)
    case startRecord(CGRect, CGDirectDisplayID, CGFloat)
    case copyBarcode(String)
    case openBarcodeURL(URL)
}

final class CaptureOverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    /// Prevent AppKit from clamping secondary-display panels to the primary screen or below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override func sendEvent(_ event: NSEvent) {
        if let canvas = contentView as? CaptureCanvasView {
            if canvas.handleToolbarWindowEvent(event, replay: { super.sendEvent($0) }) {
                return
            }
            if event.type == .leftMouseDown,
               event.clickCount == 2,
               canvas.handleDoubleClickInEmptyNewTextField(event) {
                return
            }
        }
        super.sendEvent(event)
        if let canvas = contentView as? CaptureCanvasView,
           event.type == .mouseMoved || event.type == .cursorUpdate {
            canvas.enforceToolbarCursorIfNeeded(for: event)
        }
    }
}

final class CaptureOverlayController {
    let displayID: CGDirectDisplayID
    /// The display's CoreGraphics bounds when it was captured, to notice it being resized or removed.
    let cgBounds: CGRect
    private let screenFrame: NSRect
    private let panel: CaptureOverlayPanel
    private let canvasView: CaptureCanvasView

    init(
        capture: DisplayCaptureResult,
        windows: [DetectedWindow],
        config: AppConfigModel,
        initialSelection: CGRect?,
        initialAnnotations: [AnnotationItem] = [],
        ocrMode: Bool = false,
        recordMode: Bool = false,
        scrollMode: Bool = false,
        beautifyMode: Bool = false,
        editOnlyMode: Bool = false,
        onBeautifyChoice: ((DeviceFrameStyle, BeautifyPreset) -> Void)? = nil,
        onSelectionStarted: @escaping (CGDirectDisplayID) -> Void,
        onFinish: @escaping (CaptureOverlayResult) -> Void
    ) {
        self.displayID = capture.displayID
        self.cgBounds = capture.cgBounds
        self.screenFrame = capture.screenFrame
        let panel = CaptureOverlayPanel(
            contentRect: capture.screenFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.animationBehavior = .none
        panel.hasShadow = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true

        self.panel = panel
        self.canvasView = CaptureCanvasView(
            frame: NSRect(origin: .zero, size: capture.screenFrame.size),
            capture: capture,
            windows: windows,
            config: config,
            initialSelection: initialSelection,
            initialAnnotations: initialAnnotations,
            ocrMode: ocrMode,
            recordMode: recordMode,
            scrollMode: scrollMode,
            beautifyMode: beautifyMode,
            editOnlyMode: editOnlyMode,
            onBeautifyChoice: onBeautifyChoice,
            onSelectionStarted: onSelectionStarted
        ) { result in
            onFinish(result)
        }
        panel.contentView = canvasView
    }

    func show(makeKey: Bool) {
        panel.setFrame(screenFrame, display: false)
        panel.display()
        panel.orderFrontRegardless()
        if makeKey {
            panel.makeKey()
            panel.makeFirstResponder(canvasView)
        }
    }

    func clearSelection() {
        canvasView.clearSelection()
    }

    /// Whether the user has selected an area or windows on this display.
    var hasSelection: Bool { canvasView.hasSelection }
    var hasAnnotations: Bool { canvasView.hasAnnotations }

    /// The overlay on another display that holds a selection, if any; set by the app.
    var selectionElsewhere: () -> CaptureOverlayController? {
        get { canvasView.selectionElsewhere }
        set { canvasView.selectionElsewhere = newValue }
    }

    func showAnnotationsKeepSelectionWarning() {
        canvasView.showAnnotationsKeepSelectionWarning()
    }

    /// See `CaptureCanvasView.confirmsDiscard(_:)`.
    func confirmsDiscard(_ reason: DiscardReason) -> Bool {
        canvasView.confirmsDiscard(reason)
    }

    func close() {
        canvasView.dismissColorPanel()
        panel.orderOut(nil)
    }
}

/// The "drag to select…" line is for learning: it shows during a user's first captures only.
enum OverlayHint {
    static let maxSessions = 12
    private static let countKey = "overlaySelectionHintSessions"
    private static var lastCountedAt: Date?

    /// Counts one capture session (each display's overlay asks, so calls close together count once).
    static func shouldShow(defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        // Another display's overlay in a session already counted shows the hint too,
        // even when that session was the last one counted.
        if let last = lastCountedAt, abs(now.timeIntervalSince(last)) < 2 {
            return true
        }
        let count = defaults.integer(forKey: countKey)
        guard count < maxSessions else { return false }
        lastCountedAt = now
        defaults.set(count + 1, forKey: countKey)
        return true
    }
}

/// The keys of the capture overlay, shown over it with `?`.
enum OverlayShortcutSheet {
    struct Section {
        let title: String
        let rows: [(key: String, text: String)]
    }

    /// Left column first (before selecting, finishing), then the right one (annotating).
    static func columns() -> [[Section]] {
        let selecting = Section(title: L10n.t("框选前", "Before selecting"), rows: [
            (L10n.t("拖拽", "Drag"), L10n.t("框选区域", "Select an area")),
            (L10n.t("单击", "Click"), L10n.t("选择窗口", "Pick a window")),
            (L10n.t("⇧ 单击", "⇧ Click"), L10n.t("选择多个窗口", "Pick several windows")),
            (L10n.t("⇧ 拖拽", "⇧ Drag"), L10n.t("正方形选区", "Square selection")),
            ("H ⇧H R", L10n.t("复制颜色：#HEX、HEX、rgb()", "Copy the color: #HEX, HEX, rgb()"))
        ])
        let finishing = Section(title: L10n.t("完成", "Finish"), rows: [
            ("Enter", L10n.t("复制", "Copy")),
            ("Space", L10n.t("保存", "Save")),
            ("⌘⇧S", L10n.t("另存为", "Save As")),
            ("T", L10n.t("贴图", "Pin")),
            ("S  W", L10n.t("长截图、录屏", "Scrolling capture, record")),
            ("O  I", L10n.t("识别文字、自动打码", "Recognize text, redact")),
            ("Esc", L10n.t("退一步，最后退出", "Step back, then quit"))
        ])
        let annotating = Section(title: L10n.t("标注", "Annotate"), rows: [
            ("V", L10n.t("选择标注", "Select annotations")),
            ("R E A", L10n.t("矩形、椭圆、箭头", "Rectangle, ellipse, arrow")),
            ("P M H", L10n.t("画笔、马赛克、高亮", "Pen, mosaic, highlight")),
            ("X N", L10n.t("文字、序号", "Text, step number")),
            ("L U", L10n.t("直线、标尺", "Line, ruler")),
            ("F Z K", L10n.t("聚光灯、放大镜、表情", "Spotlight, magnifier, stamp")),
            (L10n.t("滚轮", "Scroll"), L10n.t("粗细、字号", "Width, font size")),
            (L10n.t("⇧ 拖拽", "⇧ Drag"), L10n.t("正方形、45° 箭头和直线", "Square, 45° arrow or line")),
            (L10n.t("方向键", "Arrows"), L10n.t("移动 1 px，⇧ 10 px", "Move 1 px, ⇧ 10 px")),
            (L10n.t("⌥ 方向键", "⌥ Arrows"), L10n.t("调整选区大小", "Resize the selection")),
            ("⌫", L10n.t("删除标注", "Delete annotation")),
            ("⌘Z ⌘⇧Z", L10n.t("撤销、重做", "Undo, redo"))
        ])
        return [[selecting, finishing], [annotating]]
    }

    /// Whether `event` asks for the sheet: "?" on any layout, half- or full-width.
    static func isToggleKey(_ event: NSEvent) -> Bool {
        let chars = event.characters ?? ""
        return chars == "?" || chars == "？"
    }
}

private enum AnnotationHandle: Equatable {
    case nw, n, ne, e, se, s, sw, w
}

private enum OverlayDragMode: Equatable {
    case none
    case creatingSelection
    case movingSelection
    case resizeN, resizeS, resizeW, resizeE, resizeNW, resizeNE, resizeSW, resizeSE
    case drawingAnnotation
    case draggingArrowStart(Int)
    case draggingArrowEnd(Int)
    case movingAnnotation(Int)
    case resizingAnnotation(Int, AnnotationHandle)
}

private struct MosaicCacheKey: Hashable {
    let x: Int
    let y: Int
    let w: Int
    let h: Int
    let blockSize: UInt32
    let mode: MosaicMode
}

final class CaptureCanvasView: NSView, NSTextFieldDelegate {
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    private let capture: DisplayCaptureResult
    private let windows: [DetectedWindow]
    /// Mutable only for the beautify frame and backdrop picked in the overlay.
    private var config: AppConfigModel
    private let onBeautifyChoice: ((DeviceFrameStyle, BeautifyPreset) -> Void)?
    private let colorPanelTarget = ColorPanelTarget()
    private let showsSelectionHint: Bool
    /// The list of keys, toggled with `?`.
    private var showsShortcutSheet = false
    private let ocrMode: Bool
    private let recordMode: Bool
    /// Started from "Scrolling Capture" in the menu: the first selection goes straight to scroll capture.
    private let scrollMode: Bool
    private let editOnlyMode: Bool
    private let onSelectionStarted: (CGDirectDisplayID) -> Void
    private let onFinish: (CaptureOverlayResult) -> Void

    let toolbarState = OverlayToolbarState()
    private var toolbarHost: NSHostingView<OverlayToolbarView>?
    private var toolbarCustomOrigin: CGPoint?
    private var toolbarDragStartPoint: CGPoint?
    private var toolbarDragStartOrigin: CGPoint?
    private var pendingToolbarMouseDown: NSEvent?
    private var isTrackingToolbarPress: Bool = false
    private var isToolbarDragging: Bool = false
    private let toolbarDragThreshold: CGFloat = 4.0
    private var activeTextField: NSTextField?
    private var activeTextOrigin: CGPoint?
    private var activeTextOpenedTimestamp: TimeInterval?
    private var editingTextAnnotationIndex: Int?
    private var lastClickPlacedCounter: (index: Int, timestamp: TimeInterval, location: CGPoint)?
    /// Image pixels per canvas point for rulers, when they differ from the capture's (re-editing
    /// from history, where the canvas shows the saved image at another size).
    var rulerPixelsPerPoint: CGFloat?
    /// The image behind the canvas when one is edited again, instead of a new capture.
    var reEditedImage: ReEditedImage?
    /// Canvas size of one point of the result, for what has a fixed size there: step numbers,
    /// mosaic blocks, ruler ticks and labels, and the corners of spotlights.
    private var fixedSizeScale: CGFloat { reEditedImage?.shownScale ?? 1 }

    private var selection: CGRect?
    private var selectedWindows: [DetectedWindow] = [] {
        didSet { toolbarState.hasSeveralWindows = !selectedWindows.isEmpty }
    }
    var hasSelection: Bool { selection != nil || !selectedWindows.isEmpty }
    /// Text still being typed counts: it would be lost like a finished annotation.
    var hasAnnotations: Bool { !annotations.isEmpty || hasTypedText }
    private var hasTypedText: Bool {
        guard let field = activeTextField else { return false }
        return !field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    /// Set by the app when several displays are captured: the overlay on another display that
    /// holds a selection, if any.
    var selectionElsewhere: () -> CaptureOverlayController? = { nil }

    func showAnnotationsKeepSelectionWarning() {
        showOverlayToast(Self.annotationsKeepSelectionMessage, kind: .warning)
    }

    private static var annotationsKeepSelectionMessage: String {
        L10n.t(
            "已有标注，不会重新框选。撤销全部标注后可重新框选",
            "Annotations keep this selection. Undo them all to select again"
        )
    }
    private var hoveredWindow: DetectedWindow? {
        didSet {
            if let window = hoveredWindow, window.id != oldValue?.id { prefetchWindowMask(window) }
        }
    }
    /// Window outlines (see `WindowShapeMask`) read while the overlay is open, by window ID. They are
    /// read when the pointer first rests on a window, so a click on it usually finds one ready.
    private var windowMasks: [CGWindowID: CGImage] = [:]
    private var windowMaskTasks: [CGWindowID: Task<Void, Never>] = [:]
    private var isAwaitingWindowMasks = false
    /// Tells apart the waits for window outlines, so a late timeout cannot end a newer one.
    private var windowMaskWait = 0
    private var pointerPos: CGPoint?
    private var hoveredResizeHandlePoint: CGPoint?
    private var dragMode: OverlayDragMode = .none
    /// The press that may still be a ⇧-drag picked the first window of a multi-window capture.
    private var pressPickedFirstWindow = false
    private var dragStart: CGPoint = .zero
    private var dragCurrent: CGPoint = .zero
    /// Arrow-key nudges within this window share one undo step.
    private var lastNudgeUndoTime: TimeInterval = 0
    /// Trackpad scroll distance not yet turned into a size step.
    private var scrollAccumulator: CGFloat = 0
    private var dragOriginRect: CGRect = .zero

    /// Asks before Esc, ✕ or anything else that closes the capture throws annotations away.
    private var discardConfirmation = DiscardConfirmation()

    private var annotations: [AnnotationItem] = []
    private var undoSnapshots: [[AnnotationItem]] = []
    private var redoSnapshots: [[AnnotationItem]] = []
    private var selectedAnnotationIndex: Int? {
        didSet {
            if let idx = selectedAnnotationIndex, annotations.indices.contains(idx) {
                toolbarState.selectedAnnotationTool = annotations[idx].toolKind
            } else {
                toolbarState.selectedAnnotationTool = nil
            }
            hasPushedStyleUndoForSelection = false
        }
    }
    private var hasPushedStyleUndoForSelection: Bool = false
    private var dragSnapshotBeforeEdit: [AnnotationItem]?
    private var dragOriginalAnnotation: AnnotationItem?
    private var dragArrowOriginStart: CGPoint = .zero
    private var dragArrowOriginEnd: CGPoint = .zero
    private var dragDidModifyAnnotation: Bool = false
    private var mosaicPatchCache: [MosaicCacheKey: CGImage] = [:]
    private var nextCounter: UInt32 = 1
    private var draftFreehand: [FfiPoint] = []
    private var barcodeTask: Task<Void, Never>?
    private var smartRedactTask: Task<Void, Never>?
    /// The export asked for while Auto-Redact was still looking; it runs once the areas are covered.
    private var exportAfterRedact: ExportKind?
    private var toastDismissWorkItem: DispatchWorkItem?
    /// A short note drawn by the pointer: a color just copied, or a size just changed with the
    /// scroll wheel, where the eye already is. Clears itself (`pointerBadgeWorkItem`).
    private var pointerBadge: String?
    private var pointerBadgeWorkItem: DispatchWorkItem?

    // Raw pixel buffer for instant magnifier sampling
    private let sampleBitmap: NSBitmapImageRep

    init(
        frame: NSRect,
        capture: DisplayCaptureResult,
        windows: [DetectedWindow],
        config: AppConfigModel,
        initialSelection: CGRect?,
        initialAnnotations: [AnnotationItem] = [],
        ocrMode: Bool,
        recordMode: Bool,
        scrollMode: Bool = false,
        beautifyMode: Bool = false,
        editOnlyMode: Bool = false,
        onBeautifyChoice: ((DeviceFrameStyle, BeautifyPreset) -> Void)? = nil,
        onSelectionStarted: @escaping (CGDirectDisplayID) -> Void,
        onFinish: @escaping (CaptureOverlayResult) -> Void
    ) {
        self.capture = capture
        self.onBeautifyChoice = onBeautifyChoice
        self.showsSelectionHint = initialSelection == nil && !editOnlyMode && OverlayHint.shouldShow()
        self.windows = windows
        self.config = config
        self.ocrMode = ocrMode
        self.recordMode = recordMode
        self.scrollMode = scrollMode
        self.editOnlyMode = editOnlyMode
        self.onSelectionStarted = onSelectionStarted
        self.onFinish = onFinish
        self.sampleBitmap = NSBitmapImageRep(cgImage: capture.image)
        super.init(frame: frame)

        toolbarState.restoreRemembered(config: config)
        toolbarState.hiddenTools = config.hiddenAnnotationTools
        toolbarState.beautifyEnabled = beautifyMode || config.beautify_enabled
        toolbarState.frameStyle = config.beautify_frame_style
        toolbarState.beautifyPreset = config.beautify_preset
        toolbarState.editOnlyMode = editOnlyMode
        if let initSel = initialSelection {
            let clipped = initSel.intersection(bounds)
            if !clipped.isNull && clipped.width >= 4 && clipped.height >= 4 {
                self.selection = clipped
            }
        } else {
            let mouseLoc = NSEvent.mouseLocation
            if capture.screenFrame.contains(mouseLoc) {
                let localPt = CGPoint(
                    x: mouseLoc.x - capture.screenFrame.minX,
                    y: capture.screenFrame.maxY - mouseLoc.y
                )
                self.pointerPos = localPt
                self.hoveredWindow = windows.first(where: { $0.rectTopLeft.contains(localPt) })
                if let window = hoveredWindow { prefetchWindowMask(window) }
            }
        }

        if !initialAnnotations.isEmpty {
            self.annotations = initialAnnotations
            self.recomputeNextCounter()
        }

        setupToolbar()
        updateToolbarVisibility()
        if selection != nil {
            scheduleBarcodeDetection()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        barcodeTask?.cancel()
        smartRedactTask?.cancel()
        toastDismissWorkItem?.cancel()
        pointerBadgeWorkItem?.cancel()
        windowMaskTasks.values.forEach { $0.cancel() }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    func clearSelection() {
        cancelActiveTextField()
        selection = nil
        selectedWindows.removeAll()
        hoveredWindow = nil
        pointerPos = nil
        annotations.removeAll()
        undoSnapshots.removeAll()
        redoSnapshots.removeAll()
        selectedAnnotationIndex = nil
        mosaicPatchCache.removeAll()
        nextCounter = 1
        barcodeTask?.cancel()
        barcodeTask = nil
        smartRedactTask?.cancel()
        smartRedactTask = nil
        toolbarCustomOrigin = nil
        resetToolbarDragTracking()
        toolbarState.detectedBarcodes = []
        toolbarState.isSmartRedacting = false
        exportAfterRedact = nil
        toolbarState.showsMoreActions = false
        toolbarState.showsSizeBar = false
        toolbarState.statusToast = nil
        toolbarState.canUndo = false
        toolbarState.canRedo = false
        toolbarState.activeTool = .select
        dragMode = .none
        NSCursor.arrow.set()
        updateToolbarVisibility()
        needsDisplay = true
    }

    private func setupToolbar() {
        toolbarState.onLayoutChange = { [weak self] in
            guard let self else { return }
            self.syncSelectionForToolChange()
            self.updateToolbarVisibility()
            self.needsDisplay = true
        }
        toolbarState.onTextStyleChange = { [weak self] in
            self?.syncActiveTextFieldStyle()
        }
        toolbarState.onStyleChange = { [weak self] in
            self?.applyToolbarStyleToSelectedAnnotation()
        }
        toolbarState.onBeautifyChange = { [weak self] in
            guard let self else { return }
            self.config.beautify_frame_style = self.toolbarState.frameStyle
            self.config.beautify_preset = self.toolbarState.beautifyPreset
            // Remembered like a Preferences change, so the next capture starts with this choice.
            self.onBeautifyChoice?(self.toolbarState.frameStyle, self.toolbarState.beautifyPreset)
        }
        colorPanelTarget.onChange = { [weak self] color in
            self?.toolbarState.selectedColor = color
        }
        let view = OverlayToolbarView(
            state: toolbarState,
            onUndo: { [weak self] in self?.performUndo() },
            onRedo: { [weak self] in self?.performRedo() },
            onDeleteSelected: { [weak self] in self?.deleteSelectedAnnotation() },
            onSmartRedact: { [weak self] in self?.performSmartRedact() },
            onPickCustomColor: { [weak self] in self?.showColorPanel() },
            onCopyBarcode: { [weak self] barcode in
                guard let self else { return }
                guard ClipboardService.copyText(barcode.payload) else {
                    self.showOverlayToast(L10n.t("没能复制到剪贴板", "Couldn’t copy to the clipboard"), kind: .warning)
                    return
                }
                self.showOverlayToast(L10n.t("已复制二维码 / 条形码内容", "Copied QR / barcode content"), kind: .success)
            },
            onOpenBarcodeURL: { [weak self] url in
                guard let self, self.confirmsDiscard(.openLink) else { return }
                self.onFinish(.openBarcodeURL(url))
            },
            onStartScrollCapture: { [weak self] in self?.triggerScrollCapture() },
            onStartRecord: { [weak self] in self?.triggerRecord() },
            onOCR: { [weak self] in self?.triggerRecognizeText() },
            onPin: { [weak self] in self?.finishWithAction(.pin) },
            onSave: { [weak self] in self?.finishWithAction(.save) },
            onSaveAs: { [weak self] in self?.finishWithAction(.saveAs) },
            onCancel: { [weak self] in self?.requestCancel(viaButton: true) },
            onCopy: { [weak self] in self?.finishWithAction(.copy) },
            onApplyAspectRatio: { [weak self] ratio in self?.applySelectionAspectRatio(ratio) },
            onApplyPixelSize: { [weak self] width, height in self?.applySelectionPixelSize(width: width, height: height) },
            onEnterSize: { [weak self] in self?.beginSelectionSizeEntry() },
            onCommitSize: { [weak self] in self?.commitSelectionSizeEntry() },
            onCancelSizeEntry: { [weak self] in self?.endSelectionSizeEntry() }
        )
        let host = NSHostingView(rootView: view)
        host.appearance = config.floating_bar_appearance.nsAppearance
        host.isHidden = true
        addSubview(host)
        self.toolbarHost = host
    }

    /// The system color panel, raised above the overlay (which sits at screen-saver level) so it
    /// is not hidden behind the capture. Put back at its usual level when the overlay closes.
    private func showColorPanel() {
        colorPanelTarget.present(
            color: toolbarState.selectedColor,
            level: NSWindow.Level(rawValue: (window?.level ?? .screenSaver).rawValue + 1)
        )
    }

    func dismissColorPanel() {
        colorPanelTarget.dismiss()
    }

    private func multiWindowUnionRect() -> CGRect? {
        guard let first = selectedWindows.first?.rectTopLeft else { return nil }
        return selectedWindows.dropFirst().reduce(first) { $0.union($1.rectTopLeft) }
    }

    private func updateToolbarVisibility() {
        guard let host = toolbarHost else { return }
        let anchorRect: CGRect?
        if let sel = selection, dragMode == .none, sel.width >= 4, sel.height >= 4 {
            anchorRect = sel
        } else if !selectedWindows.isEmpty, dragMode == .none {
            anchorRect = multiWindowUnionRect()
        } else {
            anchorRect = nil
        }

        guard let sel = anchorRect else {
            host.isHidden = true
            return
        }
        // The primary bar is what is placed: next to the selection, or where it was dragged. The
        // panels open from it, away from the selection, so opening one never moves the bar.
        let fitting = host.fittingSize
        let primaryHeight = OverlayToolbarMetrics.primaryBarHeight
        let primaryOrigin: CGPoint
        if let custom = toolbarCustomOrigin {
            primaryOrigin = CGPoint(
                x: max(8, min(custom.x, bounds.width - fitting.width - 8)),
                y: max(8, min(custom.y, bounds.height - primaryHeight - 8))
            )
            toolbarCustomOrigin = primaryOrigin
        } else {
            primaryOrigin = CGPoint(
                x: max(8, min(sel.minX, bounds.width - fitting.width - 8)),
                y: Self.toolbarOriginY(selection: sel, toolbarHeight: primaryHeight, boundsHeight: bounds.height)
            )
        }
        let panelsAbove = Self.toolbarPanelsAbove(
            primaryY: primaryOrigin.y,
            primaryHeight: primaryHeight,
            totalHeight: fitting.height,
            selection: sel,
            boundsHeight: bounds.height
        )
        if toolbarState.panelsAbove != panelsAbove {
            toolbarState.panelsAbove = panelsAbove
        }
        let hostY = panelsAbove ? primaryOrigin.y + primaryHeight - fitting.height : primaryOrigin.y
        host.frame = CGRect(x: primaryOrigin.x, y: hostY, width: fitting.width, height: fitting.height)
        host.isHidden = false
    }

    /// Where the primary toolbar goes vertically (top-left coordinates): below the selection, else
    /// above it, else, when the selection leaves no room on either side (a full-screen capture),
    /// inside its bottom edge. It used to fall back to the top of the screen, where it covered the
    /// capture and could sit under the menu bar or the camera notch.
    nonisolated static func toolbarOriginY(selection sel: CGRect, toolbarHeight h: CGFloat, boundsHeight: CGFloat) -> CGFloat {
        let margin: CGFloat = 8
        if sel.maxY + margin + h <= boundsHeight - margin {
            return sel.maxY + margin
        }
        if sel.minY - margin - h >= margin {
            return sel.minY - margin - h
        }
        let inside = sel.maxY - margin - h
        return max(margin, min(inside, boundsHeight - margin - h))
    }

    /// Whether the panels under the primary bar (More, size, sub-panel, …) are stacked over it
    /// instead: away from the selection (down when the bar is below it, up when the bar is above
    /// or inside it), unless only the other way fits on the screen.
    nonisolated static func toolbarPanelsAbove(
        primaryY: CGFloat,
        primaryHeight: CGFloat,
        totalHeight: CGFloat,
        selection sel: CGRect,
        boundsHeight: CGFloat
    ) -> Bool {
        let margin: CGFloat = 8
        guard totalHeight > primaryHeight else { return false }
        let fitsBelow = primaryY + totalHeight <= boundsHeight - margin
        let fitsAbove = primaryY + primaryHeight - totalHeight >= margin
        let barIsBelowSelection = primaryY >= sel.maxY
        if barIsBelowSelection {
            return !fitsBelow && fitsAbove
        }
        return fitsAbove || !fitsBelow
    }

    private func isInPrimaryToolbarDragArea(_ pt: CGPoint) -> Bool {
        guard let host = toolbarHost, !host.isHidden else { return false }
        return primaryToolbarFrame(in: host.frame).contains(pt)
    }

    /// The primary bar inside the toolbar's frame: its top row, or its bottom row when the panels
    /// are stacked over it.
    private func primaryToolbarFrame(in hostFrame: CGRect) -> CGRect {
        let height = min(hostFrame.height, OverlayToolbarMetrics.primaryBarHeight)
        let y = toolbarState.panelsAbove ? hostFrame.maxY - height : hostFrame.minY
        return CGRect(x: hostFrame.minX, y: y, width: hostFrame.width, height: height)
    }

    private func resetToolbarDragTracking() {
        isTrackingToolbarPress = false
        isToolbarDragging = false
        pendingToolbarMouseDown = nil
        toolbarDragStartPoint = nil
        toolbarDragStartOrigin = nil
        if toolbarState.isDraggingToolbar {
            toolbarState.isDraggingToolbar = false
        }
    }

    func enforceToolbarCursorIfNeeded(for event: NSEvent) {
        if isToolbarDragging || toolbarState.isDraggingToolbar {
            NSCursor.closedHand.set()
            return
        }
        guard let host = toolbarHost, !host.isHidden else { return }
        let pt = convert(event.locationInWindow, from: nil)
        guard host.frame.contains(pt) else { return }
        if isInPrimaryToolbarDragArea(pt) {
            NSCursor.openHand.set()
        } else if isOverToolbarTextField(pt) {
            NSCursor.iBeam.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    /// Whether `pt` (in the canvas) is over a text field in the toolbar, such as the size row's
    /// width and height, which should show the text cursor rather than the toolbar's arrow.
    private func isOverToolbarTextField(_ pt: CGPoint) -> Bool {
        guard let host = toolbarHost, !host.isHidden else { return false }
        var view = host.hitTest(pt)
        while let current = view, current !== host {
            if current is NSText { return true }
            if let field = current as? NSTextField, field.isEditable { return true }
            view = current.superview
        }
        return false
    }

    func handleToolbarWindowEvent(_ event: NSEvent, replay: (NSEvent) -> Void) -> Bool {
        switch event.type {
        case .leftMouseDown:
            resetToolbarDragTracking()
            let pt = convert(event.locationInWindow, from: nil)
            if isInPrimaryToolbarDragArea(pt), let host = toolbarHost {
                isTrackingToolbarPress = true
                pendingToolbarMouseDown = event
                toolbarDragStartPoint = pt
                toolbarDragStartOrigin = primaryToolbarFrame(in: host.frame).origin
                return true
            }
            return false

        case .leftMouseDragged:
            guard isTrackingToolbarPress else { return false }
            guard let host = toolbarHost, !host.isHidden,
                  let startPt = toolbarDragStartPoint,
                  let startOrigin = toolbarDragStartOrigin else {
                resetToolbarDragTracking()
                return false
            }
            let pt = convert(event.locationInWindow, from: nil)
            let dx = pt.x - startPt.x
            let dy = pt.y - startPt.y
            if !isToolbarDragging {
                if hypot(dx, dy) < toolbarDragThreshold {
                    return true
                }
                isToolbarDragging = true
                pendingToolbarMouseDown = nil
                toolbarState.isDraggingToolbar = true
            }
            // The primary bar is what is dragged; the panels follow it, on whichever side fits.
            toolbarCustomOrigin = CGPoint(x: startOrigin.x + dx, y: startOrigin.y + dy)
            updateToolbarVisibility()
            NSCursor.closedHand.set()
            return true

        case .leftMouseUp:
            if isToolbarDragging {
                resetToolbarDragTracking()
                let pt = convert(event.locationInWindow, from: nil)
                updateCursor(at: pt)
                return true
            }
            if isTrackingToolbarPress {
                let downEvent = pendingToolbarMouseDown
                resetToolbarDragTracking()
                if let downEvent {
                    replay(downEvent)
                }
                replay(event)
                return true
            }
            return false

        default:
            return false
        }
    }

    // MARK: - Actions & Export

    private enum ExportKind { case copy, pin, save, saveAs, ocr }

    private func triggerScrollCapture() {
        commitActiveTextField()
        let minSize = Self.minScrollCaptureSize(scaleFactor: capture.scaleFactor)
        guard let sel = selectionForAreaAction(
            minSize: minSize,
            tooSmall: L10n.t(
                "选区太小，长截图至少需要 \(Int(minSize.width))×\(Int(minSize.height))",
                "Selection too small: scrolling capture needs at least \(Int(minSize.width)) × \(Int(minSize.height))"
            ),
            multiWindow: L10n.t("多窗口不能长截图，请框选一个区域", "Scrolling capture needs one area, not several windows")
        ) else { return }
        guard confirmsDiscard(.scrollCapture) else { return }
        onFinish(.startScrollCapture(sel, capture.displayID, capture.scaleFactor))
    }

    /// The smallest selection, in points, whose frames can be stitched on a display of this scale.
    static func minScrollCaptureSize(scaleFactor: CGFloat) -> CGSize {
        let scale = max(1, scaleFactor)
        return CGSize(
            width: max(20, (CGFloat(ScrollStitchEngine.minFrameWidthPx) / scale).rounded(.up)),
            height: max(20, (CGFloat(ScrollStitchEngine.minFrameHeightPx) / scale).rounded(.up))
        )
    }

    private func triggerRecord() {
        commitActiveTextField()
        guard let sel = selectionForAreaAction(
            tooSmall: L10n.t("选区太小，录屏至少需要 20×20", "Selection too small: recording needs at least 20 × 20"),
            multiWindow: L10n.t("多窗口不能录屏，请框选一个区域", "Recording needs one area, not several windows")
        ) else { return }
        guard confirmsDiscard(.record) else { return }
        onFinish(.startRecord(sel, capture.displayID, capture.scaleFactor))
    }

    /// Text is read from the image alone, so annotations would be lost with the capture.
    private func triggerRecognizeText() {
        guard confirmsDiscard(.recognizeText) else { return }
        finishWithAction(.ocr)
    }

    /// The selection, if an action that needs one area of some size (scrolling capture, recording,
    /// Auto-Redact) can use it; otherwise says why not instead of ignoring the key or button press.
    private func selectionForAreaAction(
        minSize: CGSize = CGSize(width: 20, height: 20),
        tooSmall: String,
        multiWindow: String
    ) -> CGRect? {
        guard let sel = selection else {
            if !selectedWindows.isEmpty { showOverlayToast(multiWindow, kind: .warning) }
            return nil
        }
        guard sel.width >= minSize.width, sel.height >= minSize.height else {
            showOverlayToast(tooSmall, kind: .warning)
            return nil
        }
        return sel
    }

    /// Starts reading `window`'s outline unless it is already read or being read.
    private func prefetchWindowMask(_ window: DetectedWindow) {
        guard !recordMode, !scrollMode, !ocrMode, !editOnlyMode,
              windowMasks[window.id] == nil, windowMaskTasks[window.id] == nil else { return }
        let scale = CaptureGeometry(image: capture.image, logicalSize: bounds.size).averageScale
        windowMaskTasks[window.id] = Task { @MainActor [weak self] in
            let mask = await ScreenCaptureService.windowShapeMask(for: window, scale: scale)
            if let mask { self?.windowMasks[window.id] = mask }
        }
    }

    /// The windows whose outline the export would use: the ⇧-clicked ones, or the one window that
    /// is exactly the selection.
    private func windowsForExport(kind: ExportKind) -> [DetectedWindow] {
        guard kind != .ocr else { return [] }
        if !selectedWindows.isEmpty, selection == nil { return selectedWindows }
        if let sel = selection, let window = windows.first(where: { $0.rectTopLeft == sel }) { return [window] }
        return []
    }

    /// - Parameter masksAwaited: the outlines of the windows being exported were waited for
    ///   already; any still missing are drawn with a plain rounded corner instead.
    private func finishWithAction(_ kind: ExportKind, masksAwaited: Bool = false) {
        guard !isAwaitingWindowMasks else { return }
        // Exporting now would give the image without the redaction that was asked for.
        if toolbarState.isSmartRedacting {
            exportAfterRedact = kind
            showOverlayToast(L10n.t("正在查找敏感信息，打码后自动继续", "Still finding sensitive info; continues once it is redacted"))
            return
        }
        if !masksAwaited {
            let missing = windowsForExport(kind: kind).filter { windowMasks[$0.id] == nil }
            missing.forEach(prefetchWindowMask)
            let pending = missing.compactMap { windowMaskTasks[$0.id] }
            if !pending.isEmpty {
                // An outline takes a few hundredths of a second; wait at most 0.8 s for it. Two
                // separate tasks: a task group would wait for the outlines even after the timeout.
                isAwaitingWindowMasks = true
                windowMaskWait += 1
                let wait = windowMaskWait
                Task { @MainActor [weak self] in
                    for task in pending { await task.value }
                    self?.finishAfterWindowMasks(kind, wait: wait)
                }
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    self?.finishAfterWindowMasks(kind, wait: wait)
                }
                return
            }
        }
        toolbarState.remember(config: config)
        barcodeTask?.cancel()
        commitActiveTextField()
        let geometry = CaptureGeometry(image: capture.image, logicalSize: bounds.size)
        let avgScale = Float(geometry.averageScale)

        let exported: CGImage?
        var rawCropped: CGImage? = nil
        var localAnnotations: [AnnotationItem] = []
        let outSel: CGRect
        var sourceApp: String? = hoveredWindow?.appName

        if !selectedWindows.isEmpty, selection == nil, let unionR = multiWindowUnionRect() {
            let rectsPx = selectedWindows.map { geometry.pixelRect(for: $0.rectTopLeft) }
            exported = ImageExportEngine.renderMultiWindowExport(
                source: capture.image,
                rectsPx: rectsPx,
                windowMasks: selectedWindows.map { windowMasks[$0.id] },
                scale: avgScale,
                config: config
            )
            outSel = unionR
            sourceApp = selectedWindows.first?.appName
        } else if let sel = selection, sel.width >= 2, sel.height >= 2 {
            let cropPx = geometry.pixelRect(for: sel)
            rawCropped = capture.image.cropping(to: geometry.clampedPixelRect(for: sel))
            localAnnotations = annotations.map { $0.translated(dx: -sel.minX, dy: -sel.minY) }
            if sourceApp == nil {
                let center = CGPoint(x: sel.midX, y: sel.midY)
                sourceApp = windows.first(where: { $0.rectTopLeft.contains(center) })?.appName
            }
            // OCR runs on clean unframed & unwatermarked pixels for maximum text accuracy
            let beautify = (kind == .ocr) ? false : toolbarState.beautifyEnabled
            // An image finished before has its watermark already.
            let watermarkOverride: Bool? = (kind == .ocr || reEditedImage?.isFinished == true) ? false : nil
            // A selection that is exactly a window (picked by clicking it) gets the window's
            // outline and shadow.
            let pickedWindow = windows.first { $0.rectTopLeft == sel }
            let isWindowCapture = pickedWindow != nil
            if let edited = reEditedImage {
                rawCropped = edited.image
                localAnnotations = edited.annotationsInImage(annotations, shownIn: sel)
                exported = edited.render(
                    annotations: localAnnotations,
                    config: config,
                    beautify: beautify,
                    watermark: watermarkOverride
                )
            } else {
                exported = ImageExportEngine.renderExport(
                    source: capture.image,
                    cropPx: cropPx,
                    annotations: annotations,
                    scale: avgScale,
                    config: config,
                    beautifyOverride: beautify,
                    watermarkOverride: watermarkOverride,
                    isWindowCapture: isWindowCapture,
                    windowMask: pickedWindow.flatMap { windowMasks[$0.id] }
                )
            }
            outSel = sel
        } else {
            return
        }

        guard let finalImg = exported else {
            // Keep the overlay and its annotations so the user can try again or pick another action.
            showOverlayToast(L10n.t("无法生成图片，请重试或调整选区", "Couldn’t create the image. Try again or change the selection"), kind: .warning)
            return
        }

        let payload = CaptureExportPayload(
            image: finalImg,
            rawCroppedImage: rawCropped,
            annotationsLocal: localAnnotations,
            selection: outSel,
            displayID: capture.displayID,
            scaleFactor: reEditedImage?.scaleFactor ?? capture.scaleFactor,
            sourceAppName: sourceApp
        )

        switch kind {
        case .copy: onFinish(.copy(payload))
        case .pin: onFinish(.pin(payload))
        case .save: onFinish(.save(payload))
        case .saveAs:
            // Cancelling the save panel goes back to the capture, annotations and all.
            guard let url = chooseSaveAsURL(width: finalImg.width, height: finalImg.height, appName: sourceApp) else {
                window?.makeKeyAndOrderFront(nil)
                window?.makeFirstResponder(self)
                return
            }
            onFinish(.saveAs(payload, url))
        case .ocr: onFinish(.ocr(finalImg, payload.scaleFactor))
        }
    }

    /// Goes on with an export when the window outlines are ready or have taken too long, whichever
    /// comes first; the other call finds the wait over.
    private func finishAfterWindowMasks(_ kind: ExportKind, wait: Int) {
        guard isAwaitingWindowMasks, wait == windowMaskWait else { return }
        isAwaitingWindowMasks = false
        // Escape may have closed the overlay meanwhile.
        guard window?.isVisible == true else { return }
        finishWithAction(kind, masksAwaited: true)
    }

    /// Asks where to save. The file name follows the file name template, and the format is the
    /// default one unless another extension is typed.
    ///
    /// The overlays (on every display) step aside while the panel is open: it runs modally, so
    /// one left over it, at screen-saver level, would hide the panel and take no clicks or keys
    /// until the panel was answered, and the capture would look frozen. Cancelling puts them
    /// back, annotations and all; choosing a file closes them anyway.
    private func chooseSaveAsURL(width: Int, height: Int, appName: String?) -> URL? {
        let format = config.default_format.effectiveFormat
        let panel = NSSavePanel()
        let formats = [format] + ImageFormatModel.selectableCases.filter { $0 != format }
        panel.allowedContentTypes = formats.compactMap { UTType($0.utTypeIdentifier) }
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.directoryURL = URL(fileURLWithPath: config.save_dir, isDirectory: true)
        let baseName = FilenameTemplateFormatter.renderBaseName(
            template: config.filename_template,
            width: width,
            height: height,
            appName: appName,
            format: format.fileExtension
        )
        panel.nameFieldStringValue = "\(baseName).\(format.fileExtension)"
        // The color panel sits above the overlay; it would cover the save panel.
        dismissColorPanel()
        let overlays = NSApp.windows.filter { $0 is CaptureOverlayPanel && $0.isVisible }
        overlays.forEach { $0.orderOut(nil) }
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else {
            overlays.forEach { $0.orderFrontRegardless() }
            return nil
        }
        return url
    }

    // MARK: - Selection Size

    /// The selection with a new size in points, kept centered where it was and inside the screen.
    private func resizeSelection(to size: CGSize) {
        guard !editOnlyMode, let sel = selection else { return }
        // Snapped to the display's pixel grid, so 1279 px stays 1279 px on a Retina screen.
        let scale = max(1, capture.scaleFactor)
        func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
        let width = snap(min(max(4, size.width), bounds.width))
        let height = snap(min(max(4, size.height), bounds.height))
        let x = snap(max(0, min(sel.midX - width / 2, bounds.width - width)))
        let y = snap(max(0, min(sel.midY - height / 2, bounds.height - height)))
        selection = CGRect(x: x, y: y, width: width, height: height)
        updateToolbarVisibility()
        scheduleBarcodeDetection()
        needsDisplay = true
    }

    /// Keeps the selection's area about the same and gives it `ratio` (width / height), shrunk
    /// to fit the screen when needed.
    private func applySelectionAspectRatio(_ ratio: CGFloat) {
        guard let sel = selection, ratio > 0 else { return }
        let area = max(16, sel.width * sel.height)
        var width = (area * ratio).squareRoot()
        var height = width / ratio
        let fit = min(1, bounds.width / width, bounds.height / height)
        width *= fit
        height *= fit
        resizeSelection(to: CGSize(width: width, height: height))
    }

    /// Sizes are given in pixels, as the size label shows them; the canvas works in points.
    private func applySelectionPixelSize(width: Int, height: Int) {
        guard width > 0, height > 0 else { return }
        let scale = max(1, capture.scaleFactor)
        let size = CGSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale)
        if size.width > bounds.width + 0.5 || size.height > bounds.height + 0.5 {
            let maxW = Int((bounds.width * scale).rounded())
            let maxH = Int((bounds.height * scale).rounded())
            showOverlayToast(L10n.t(
                "超出屏幕，最大 \(maxW)×\(maxH)",
                "Larger than the screen; at most \(maxW) × \(maxH)"
            ), kind: .warning)
        }
        resizeSelection(to: size)
    }

    /// Opens the width and height fields in the size row, filled with the selection's size in
    /// pixels, with the keyboard in the width field. They sit in the toolbar, not in a dialog:
    /// a modal alert opened under the screen-saver-level overlay, out of sight, and held every
    /// click and key until it was answered, so the capture looked frozen.
    private func beginSelectionSizeEntry() {
        guard let sel = selection else { return }
        commitActiveTextField()
        let scale = max(1, capture.scaleFactor)
        toolbarState.sizeEntryWidth = "\(Int((sel.width * scale).rounded()))"
        toolbarState.sizeEntryHeight = "\(Int((sel.height * scale).rounded()))"
        toolbarState.showsSizeBar = true
        toolbarState.isEnteringSize = true
        toolbarState.sizeEntryFocus = .width
    }

    /// Applies the typed size. A value that is not a whole number above 0 keeps the fields open.
    private func commitSelectionSizeEntry() {
        let width = Int(toolbarState.sizeEntryWidth) ?? 0
        let height = Int(toolbarState.sizeEntryHeight) ?? 0
        guard width > 0, height > 0 else {
            showOverlayToast(L10n.t("请输入大于 0 的整数", "Enter whole numbers above 0"), kind: .warning)
            toolbarState.sizeEntryFocus = width > 0 ? SizeEntryFieldKind.height : SizeEntryFieldKind.width
            return
        }
        endSelectionSizeEntry()
        applySelectionPixelSize(width: width, height: height)
    }

    /// Back to the ratio and common-size chips; the canvas takes the keyboard again, so its
    /// shortcuts (Esc, ⌘C, tool keys) work as before.
    private func endSelectionSizeEntry() {
        toolbarState.isEnteringSize = false
        window?.makeFirstResponder(self)
    }

    /// Cancels the capture, but not in one press when that would throw away work: with annotations
    /// drawn (or, when re-editing, changed), the first Esc or ✕ says what would be lost, and a second
    /// one while that note shows discards it.
    private func requestCancel(viaButton: Bool) {
        // One step back: the export that waits for Auto-Redact, not the whole capture.
        if exportAfterRedact != nil {
            exportAfterRedact = nil
            showOverlayToast(L10n.t("已取消，打码后不会自动导出", "Canceled: nothing is exported after redacting"))
            return
        }
        // Closing here closes the capture on every display, with annotations made on another.
        if !hasSelection, let other = selectionElsewhere(), other.hasAnnotations {
            if other.confirmsDiscard(viaButton ? .closeButton : .escape) { onFinish(.cancel) }
            return
        }
        if confirmsDiscard(viaButton: viaButton) {
            onFinish(.cancel)
        }
    }

    /// Whether re-editing changed something that closing the window would lose, text still being
    /// typed included.
    var hasUnsavedEdits: Bool {
        commitActiveTextField()
        return !undoSnapshots.isEmpty
    }

    /// True when there is nothing to lose or the user has just asked twice; otherwise says what
    /// would be lost and returns false.
    func confirmsDiscard(viaButton: Bool) -> Bool {
        confirmsDiscard(viaButton ? .closeButton : .escape)
    }

    func confirmsDiscard(_ reason: DiscardReason) -> Bool {
        // ✕ can be clicked while text is being typed; that text is work to lose, too.
        commitActiveTextField()
        let wouldLoseWork = editOnlyMode ? !undoSnapshots.isEmpty : !annotations.isEmpty
        guard wouldLoseWork else {
            discardConfirmation.reset()
            return true
        }
        if discardConfirmation.confirms(reason) { return true }
        showOverlayToast(reason.message(count: editOnlyMode ? nil : annotations.count), kind: .warning)
        return false
    }

    private func pushUndoSnapshot(_ snapshot: [AnnotationItem]? = nil) {
        // A change after the first Esc means the user is still working: the next Esc asks again.
        discardConfirmation.reset()
        endUndoGrouping()
        undoSnapshots.append(snapshot ?? annotations)
        if undoSnapshots.count > 60 {
            undoSnapshots.removeFirst()
        }
        redoSnapshots.removeAll()
        toolbarState.canUndo = !undoSnapshots.isEmpty
        toolbarState.canRedo = false
    }

    private func recomputeNextCounter() {
        var maxNum: UInt32 = 0
        for item in annotations {
            if case let .counter(_, num, _) = item {
                maxNum = max(maxNum, num)
            }
        }
        nextCounter = maxNum + 1
    }

    /// Style changes to one annotation, and arrow-key nudges in quick succession, share one undo
    /// step. Any other step, undo, or redo ends that group, so the next change gets its own.
    private func endUndoGrouping() {
        hasPushedStyleUndoForSelection = false
        lastNudgeUndoTime = 0
    }

    func performUndo() {
        // Text being typed is the last step, so that is what goes, and Redo brings it back. Dropping
        // it here would lose it for good and take the annotation before it as well.
        commitActiveTextField()
        guard let previous = undoSnapshots.popLast() else { return }
        let selectedTool = toolbarState.selectedAnnotationTool
        endUndoGrouping()
        redoSnapshots.append(annotations)
        annotations = previous
        reselectAfterHistoryStep(selectedTool: selectedTool)
        recomputeNextCounter()
        toolbarState.canUndo = !undoSnapshots.isEmpty
        toolbarState.canRedo = !redoSnapshots.isEmpty
        needsDisplay = true
    }

    private func performRedo() {
        // Typed text is a new step, after which there is nothing to redo.
        commitActiveTextField()
        guard let next = redoSnapshots.popLast() else { return }
        let selectedTool = toolbarState.selectedAnnotationTool
        endUndoGrouping()
        undoSnapshots.append(annotations)
        annotations = next
        reselectAfterHistoryStep(selectedTool: selectedTool)
        recomputeNextCounter()
        toolbarState.canUndo = !undoSnapshots.isEmpty
        toolbarState.canRedo = !redoSnapshots.isEmpty
        needsDisplay = true
    }

    /// After undo or redo, the toolbar shows the style the selected annotation has now. It used to
    /// keep the undone one, and the next change to anything (the width, say) brought it back.
    /// - Parameter selectedTool: the kind of annotation selected before; another kind at its
    ///   index is another annotation, which nobody selected.
    private func reselectAfterHistoryStep(selectedTool: AnnotationToolKind?) {
        guard let idx = selectedAnnotationIndex else { return }
        let isSameKind = annotations.indices.contains(idx) && annotations[idx].toolKind == selectedTool
        selectAnnotation(at: isSameKind ? idx : nil)
    }

    private func selectAnnotation(at index: Int?) {
        selectedAnnotationIndex = index
        guard let idx = index, annotations.indices.contains(idx) else { return }
        toolbarState.isSyncingSelection = true
        defer { toolbarState.isSyncingSelection = false }
        switch annotations[idx] {
        case let .rect(_, style, cornerRadius):
            toolbarState.selectedColor = style.color
            toolbarState.strokeWidth = style.stroke_width
            toolbarState.opacity = style.opacity
            toolbarState.roundedRect = cornerRadius > 0.5
            toolbarState.filled = style.filled
        case let .ellipse(_, style):
            toolbarState.selectedColor = style.color
            toolbarState.strokeWidth = style.stroke_width
            toolbarState.opacity = style.opacity
            toolbarState.filled = style.filled
        case let .freehand(_, style),
             let .line(_, _, style),
             let .ruler(_, _, style, _):
            toolbarState.selectedColor = style.color
            toolbarState.strokeWidth = style.stroke_width
            toolbarState.opacity = style.opacity
        case let .spotlight(_, dim):
            toolbarState.spotlightDim = dim
        case let .magnifier(_, zoom, style):
            toolbarState.selectedColor = style.color
            toolbarState.strokeWidth = style.stroke_width
            toolbarState.magnifierZoom = zoom
        case let .stamp(_, symbol, size):
            toolbarState.stampSymbol = symbol
            toolbarState.stampSize = size
        case let .arrow(_, _, style):
            toolbarState.selectedColor = style.color
            toolbarState.strokeWidth = style.stroke_width
            toolbarState.opacity = style.opacity
            toolbarState.curvedArrow = style.curved_arrow
        case let .mosaic(_, blockSize, mode, opacity):
            toolbarState.mosaicBlockSize = blockSize
            toolbarState.mosaicMode = mode
            toolbarState.mosaicOpacity = opacity
        case let .highlight(_, color):
            toolbarState.selectedColor = color
        case let .text(_, _, style):
            toolbarState.selectedColor = style.color
            toolbarState.fontSize = style.font_size
            toolbarState.opacity = style.opacity
            toolbarState.textBold = style.text_bold
            toolbarState.textBackground = style.text_background
            toolbarState.textFont = style.text_font
            toolbarState.textOutline = style.text_outline
        case let .counter(_, _, style):
            toolbarState.selectedColor = style.color
            toolbarState.opacity = style.opacity
        }
    }

    private func syncSelectionForToolChange() {
        guard let idx = selectedAnnotationIndex, annotations.indices.contains(idx) else {
            selectedAnnotationIndex = nil
            return
        }
        if toolbarState.activeTool == .select {
            return
        }
        if annotations[idx].toolKind != toolbarState.activeTool {
            selectedAnnotationIndex = nil
        }
    }

    private func applyToolbarStyleToSelectedAnnotation() {
        guard let idx = selectedAnnotationIndex, annotations.indices.contains(idx) else { return }
        if !hasPushedStyleUndoForSelection {
            pushUndoSnapshot()
            hasPushedStyleUndoForSelection = true
        }
        let style = currentStyle()
        switch annotations[idx] {
        case let .rect(rect, _, _):
            annotations[idx] = .rect(rect: rect, style: style, corner_radius: currentRectCornerRadius)
        case let .ellipse(rect, _):
            annotations[idx] = .ellipse(rect: rect, style: style)
        case let .arrow(start, end, _):
            annotations[idx] = .arrow(start: start, end: end, style: style)
        case let .freehand(points, _):
            annotations[idx] = .freehand(points: points, style: style)
        case let .mosaic(rect, _, _, _):
            annotations[idx] = .mosaic(
                rect: rect,
                block_size: toolbarState.mosaicBlockSize,
                mode: toolbarState.mosaicMode,
                opacity: toolbarState.mosaicOpacity
            )
        case let .highlight(rect, _):
            annotations[idx] = .highlight(rect: rect, color: style.color)
        case let .text(pos, content, _):
            annotations[idx] = .text(position: pos, content: content, style: style)
        case let .counter(pos, number, _):
            annotations[idx] = .counter(position: pos, number: number, style: style)
        case let .line(start, end, _):
            annotations[idx] = .line(start: start, end: end, style: style)
        case let .ruler(start, end, _, pxPerPt):
            annotations[idx] = .ruler(start: start, end: end, style: style, px_per_pt: pxPerPt)
        case let .spotlight(rect, _):
            annotations[idx] = .spotlight(rect: rect, dim: toolbarState.spotlightDim)
        case let .magnifier(rect, _, _):
            annotations[idx] = .magnifier(rect: rect, zoom: toolbarState.magnifierZoom, style: style)
        case let .stamp(pos, _, _):
            annotations[idx] = .stamp(position: pos, symbol: toolbarState.stampSymbol, size: toolbarState.stampSize)
        }
        needsDisplay = true
    }

    private func deleteSelectedAnnotation() {
        // The toolbar's Delete can be clicked while a text annotation is being edited: drop the
        // edit first, or committing it later would land on the annotation that took its index.
        if activeTextField != nil { cancelActiveTextField() }
        guard let idx = selectedAnnotationIndex, annotations.indices.contains(idx) else { return }
        pushUndoSnapshot()
        annotations.remove(at: idx)
        selectedAnnotationIndex = nil
        recomputeNextCounter()
        needsDisplay = true
    }

    // MARK: - Native Inline NSTextField (Full macOS CJK IME + Live Font Sizing)

    private func openInlineTextField(at point: CGPoint, existingText: String = "", editingIndex: Int? = nil, openedAt: TimeInterval? = nil) {
        commitActiveTextField()
        let tf = NSTextField(frame: CGRect(x: point.x, y: point.y - 4, width: 220, height: CGFloat(toolbarState.fontSize) + 14))
        tf.stringValue = existingText
        tf.isBordered = true
        tf.isBezeled = false
        tf.drawsBackground = true
        tf.placeholderString = L10n.t("输入文字，回车确认", "Type text, press Enter")
        tf.focusRingType = .none
        tf.delegate = self
        tf.wantsLayer = true
        tf.layer?.cornerRadius = 5
        tf.layer?.borderWidth = 1.2
        addSubview(tf)
        activeTextField = tf
        activeTextOrigin = point
        activeTextOpenedTimestamp = openedAt
        editingTextAnnotationIndex = editingIndex
        syncActiveTextFieldStyle()
        window?.makeFirstResponder(tf)
        if !existingText.isEmpty {
            tf.currentEditor()?.selectAll(nil)
        }
        needsDisplay = true
    }

    private func syncActiveTextFieldStyle() {
        guard let tf = activeTextField, let origin = activeTextOrigin else { return }
        let font = ImageExportEngine.annotationFont(size: CGFloat(toolbarState.fontSize), style: currentStyle())
        tf.font = font
        tf.textColor = toolbarState.selectedColor.nsColor(opacity: toolbarState.opacity)

        if toolbarState.textBackground {
            let c = toolbarState.selectedColor
            let lum = 0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b)
            tf.backgroundColor = lum > 160
                ? NSColor(white: 0.08, alpha: CGFloat(0.78 * toolbarState.opacity))
                : NSColor(white: 1.0, alpha: CGFloat(0.86 * toolbarState.opacity))
        } else {
            tf.backgroundColor = NSColor(white: 0.10, alpha: 0.72)
        }
        tf.layer?.borderColor = toolbarState.selectedColor.nsColor(opacity: 0.85).cgColor

        let sample = tf.stringValue.isEmpty ? (tf.placeholderString ?? "Text") : tf.stringValue
        let measured = (sample as NSString).size(withAttributes: [.font: font])
        let maxW = max(120, (selection?.maxX ?? bounds.width) - origin.x - 8)
        let w = min(maxW, max(180, measured.width + 28))
        let h = max(28, measured.height + 12)
        tf.frame = CGRect(x: origin.x, y: origin.y - 4, width: w, height: h)
    }

    func controlTextDidChange(_ obj: Notification) {
        syncActiveTextFieldStyle()
    }

    private func commitActiveTextField() {
        guard let tf = activeTextField, let origin = activeTextOrigin else { return }
        let trimmed = tf.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let editIdx = editingTextAnnotationIndex
        if let idx = editIdx, annotations.indices.contains(idx),
           case let .text(_, content, _) = annotations[idx], content == trimmed {
            // Opened and left as it was: nothing to undo or to ask about when closing. A style
            // picked meanwhile is on the annotation already, with an undo step of its own.
            selectAnnotation(at: idx)
        } else if let idx = editIdx, annotations.indices.contains(idx) {
            pushUndoSnapshot()
            if trimmed.isEmpty {
                annotations.remove(at: idx)
                selectedAnnotationIndex = nil
            } else {
                annotations[idx] = .text(
                    position: FfiPoint(x: Float(origin.x), y: Float(origin.y)),
                    content: trimmed,
                    style: currentStyle()
                )
                selectAnnotation(at: idx)
            }
        } else if !trimmed.isEmpty {
            pushUndoSnapshot()
            let style = currentStyle()
            annotations.append(.text(
                position: FfiPoint(x: Float(origin.x), y: Float(origin.y)),
                content: trimmed,
                style: style
            ))
            selectAnnotation(at: annotations.count - 1)
        }
        tf.removeFromSuperview()
        activeTextField = nil
        activeTextOrigin = nil
        activeTextOpenedTimestamp = nil
        editingTextAnnotationIndex = nil
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    private func cancelActiveTextField() {
        activeTextField?.removeFromSuperview()
        activeTextField = nil
        activeTextOrigin = nil
        activeTextOpenedTimestamp = nil
        editingTextAnnotationIndex = nil
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    @discardableResult
    private func performDoubleClickAction() -> Bool {
        switch config.double_click_action {
        case .copy:
            finishWithAction(.copy)
            return true
        case .pin:
            finishWithAction(.pin)
            return true
        case .save:
            finishWithAction(.save)
            return true
        case .none:
            return false
        }
    }

    func handleDoubleClickInEmptyNewTextField(_ event: NSEvent) -> Bool {
        guard !editOnlyMode,
              config.double_click_action != .none,
              let sel = selection,
              let tf = activeTextField,
              editingTextAnnotationIndex == nil,
              tf.stringValue.isEmpty,
              let origin = activeTextOrigin,
              let openedAt = activeTextOpenedTimestamp,
              event.timestamp - openedAt <= NSEvent.doubleClickInterval else {
            return false
        }
        let pt = convert(event.locationInWindow, from: nil)
        guard sel.contains(pt),
              !(toolbarHost?.isHidden == false && toolbarHost!.frame.contains(pt)),
              hypot(pt.x - origin.x, pt.y - origin.y) <= 10 else {
            return false
        }
        cancelActiveTextField()
        return performDoubleClickAction()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commitActiveTextField()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            cancelActiveTextField()
            return true
        }
        return false
    }

    // MARK: - Keyboard & Scroll Events

    /// ⌘-shortcuts would otherwise go to the app's Edit menu first (⌘Z to the window's undo
    /// manager, ⌘C to `copy:`); the canvas handles its own in `keyDown`. While an inline text
    /// field is editing, the field editor is first responder and the Edit menu serves it instead.
    /// ⌘W and ⌘M are left to the menu so the re-edit window can still be closed or minimized, and
    /// ⌘, opens Settings from it as from any other window (not over a capture, which hides it).
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let responder = window?.firstResponder
        guard mods.contains(.command),
              responder === self || responder === window,
              !["w", "m"].contains(chars),
              !(editOnlyMode && chars == ",") else {
            return super.performKeyEquivalent(with: event)
        }
        keyDown(with: event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        if activeTextField != nil {
            super.keyDown(with: event)
            return
        }

        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let keyCode = event.keyCode
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // ? shows or hides the list of keys; Esc hides it before doing anything else.
        if OverlayShortcutSheet.isToggleKey(event) {
            showsShortcutSheet.toggle()
            needsDisplay = true
            return
        }
        if showsShortcutSheet && keyCode == 53 {
            showsShortcutSheet = false
            needsDisplay = true
            return
        }

        // Delete / Forward Delete -> remove selected annotation
        if (keyCode == 51 || keyCode == 117), selectedAnnotationIndex != nil {
            deleteSelectedAnnotation()
            return
        }
        // Escape steps back one layer at a time, so a single press never discards annotations:
        // selected annotation -> drawing tool -> whole capture.
        if keyCode == 53 {
            // Holding the key is not a second press.
            if event.isARepeat { return }
            if selectedAnnotationIndex != nil {
                selectedAnnotationIndex = nil
                needsDisplay = true
            } else if toolbarState.activeTool != .select {
                toolbarState.activeTool = .select
                needsDisplay = true
            } else {
                requestCancel(viaButton: false)
            }
            return
        }
        // Enter / Return -> Copy
        if keyCode == 36 || keyCode == 76 {
            finishWithAction(.copy)
            return
        }
        // Space -> Save
        if keyCode == 49 && (selection != nil || !selectedWindows.isEmpty) {
            finishWithAction(.save)
            return
        }
        // Cmd+Shift+S -> Save As; Cmd+S -> Save
        if mods.contains(.command) && chars == "s" {
            finishWithAction(mods.contains(.shift) ? .saveAs : .save)
            return
        }
        // Cmd+C -> Copy, like Enter
        if mods.contains(.command) && chars == "c" && (selection != nil || !selectedWindows.isEmpty) {
            finishWithAction(.copy)
            return
        }
        // Cmd+Z / Cmd+Shift+Z -> Undo / Redo
        if mods.contains(.command) && chars == "z" {
            if mods.contains(.shift) { performRedo() } else { performUndo() }
            return
        }
        // Arrow keys -> nudge the selected annotation, or the selection (⇧ 10px, ⌥ resize)
        if (123...126).contains(keyCode), nudgeWithArrowKey(keyCode, mods: mods) {
            return
        }

        // Other ⌘ combinations (⌘A, ⌘V, ⌘H…) are not tool or color keys.
        if mods.contains(.command) { return }

        if selection != nil || !selectedWindows.isEmpty {
            // These ask for a second press when there are annotations; holding the key is not one.
            if event.isARepeat, ["o", "s", "w"].contains(chars) { return }
            switch chars {
            case "t" where !mods.contains(.command): finishWithAction(.pin)
            case "o" where !mods.contains(.command): triggerRecognizeText()
            case "i" where !mods.contains(.command): performSmartRedact()
            case "s" where !mods.contains(.command) && !editOnlyMode: triggerScrollCapture()
            case "w" where !mods.contains(.command) && !editOnlyMode: triggerRecord()
            default:
                // The tool keys (V R E A L P M H X N U F Z K) pick a tool, as they do in a pin.
                guard let tool = AnnotationToolKind(shortcutKey: chars) else { break }
                if selection == nil, tool != .select {
                    showOverlayToast(L10n.t("多窗口不能标注，请框选一个区域", "Annotating needs one area, not several windows"), kind: .warning)
                } else {
                    toolbarState.activeTool = tool
                }
            }
        } else if let pos = pointerPos {
            // Color picker before selection (H / ⇧H / R / C). The capture stays open: R and H are
            // also tool keys, and one pressed a moment before dragging a selection used to end the
            // capture. Esc leaves, as always; another color can be copied meanwhile.
            let (_, _, rgb) = samplePixel(at: pos)
            let color: String?
            if chars == "c" || (chars == "h" && !mods.contains(.shift)) {
                color = String(format: "#%02X%02X%02X", rgb.0, rgb.1, rgb.2)
            } else if chars == "h" && mods.contains(.shift) {
                color = String(format: "%02X%02X%02X", rgb.0, rgb.1, rgb.2)
            } else if chars == "r" {
                color = "rgb(\(rgb.0), \(rgb.1), \(rgb.2))"
            } else {
                color = nil
            }
            if let color {
                let copied = ClipboardService.copyText(color)
                showPointerBadge(copied
                    ? L10n.t("已复制 \(color) · Esc 退出", "Copied \(color) · Esc to quit")
                    : L10n.t("没能复制 \(color)", "Couldn’t copy \(color)"), duration: 2.2)
            }
        }
    }

    /// Moves the selected annotation, or else the selection, by 1px (10px with ⇧).
    /// With ⌥ the selection is resized from its bottom-right corner instead of moved.
    private func nudgeWithArrowKey(_ keyCode: UInt16, mods: NSEvent.ModifierFlags) -> Bool {
        let step: CGFloat = mods.contains(.shift) ? 10 : 1
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        switch keyCode {
        case 123: dx = -step
        case 124: dx = step
        case 125: dy = step   // The canvas is flipped: down is +y.
        case 126: dy = -step
        default: return false
        }

        if let idx = selectedAnnotationIndex, annotations.indices.contains(idx), let sel = selection {
            let move = AnnotationItem.limitedMove(CGVector(dx: dx, dy: dy), of: annotations[idx].boundingBox, within: sel)
            guard move.dx != 0 || move.dy != 0 else { return true }
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastNudgeUndoTime > 1.0 {
                pushUndoSnapshot()
            }
            lastNudgeUndoTime = now
            annotations[idx] = annotations[idx].translated(dx: move.dx, dy: move.dy)
            needsDisplay = true
            return true
        }

        guard !editOnlyMode, var sel = selection else { return false }
        if mods.contains(.option) {
            sel.size.width = max(4, min(sel.width + dx, bounds.width - sel.minX))
            sel.size.height = max(4, min(sel.height + dy, bounds.height - sel.minY))
        } else {
            sel.origin.x = max(0, min(sel.minX + dx, bounds.width - sel.width))
            sel.origin.y = max(0, min(sel.minY + dy, bounds.height - sel.height))
        }
        selection = sel
        updateToolbarVisibility()
        scheduleBarcodeDetection()
        needsDisplay = true
        return true
    }

    /// ⇧ while dragging: square rectangles, ellipses, mosaics, highlights and selections;
    /// arrows, lines, and rulers snap to multiples of 45°. Freehand strokes are left alone. A
    /// magnifier is always round, so its box is always square.
    private func constrainedDragPoint(_ pt: CGPoint, from origin: CGPoint, tool: AnnotationToolKind?, shift: Bool) -> CGPoint {
        guard shift || tool == .magnifier, tool != .freehand else { return pt }
        let dx = pt.x - origin.x
        let dy = pt.y - origin.y
        if tool == .arrow || tool == .line || tool == .ruler {
            let step = CGFloat.pi / 4
            let angle = (atan2(dy, dx) / step).rounded() * step
            let length = hypot(dx, dy)
            return CGPoint(x: origin.x + cos(angle) * length, y: origin.y + sin(angle) * length)
        }
        let side = max(abs(dx), abs(dy))
        return CGPoint(x: origin.x + (dx < 0 ? -side : side), y: origin.y + (dy < 0 ? -side : side))
    }

    /// Scrolling changes the size of the active tool, or of the selected annotation in Select mode,
    /// within the same ranges as the toolbar sliders. A mouse wheel moves one step per notch;
    /// a trackpad moves one step per 12 points of scrolling instead of one per event.
    override func scrollWheel(with event: NSEvent) {
        guard selection != nil, activeTextField == nil else { return }
        let dy = event.scrollingDeltaY
        let steps: Int
        if event.hasPreciseScrollingDeltas {
            if event.phase == .began { scrollAccumulator = 0 }
            scrollAccumulator += dy
            let whole = (scrollAccumulator / 12).rounded(.towardZero)
            guard whole != 0 else { return }
            scrollAccumulator -= whole * 12
            steps = Int(whole)
        } else {
            guard abs(dy) > 0.3 else { return }
            steps = dy > 0 ? 1 : -1
        }
        // The note about the change is drawn by the pointer, wherever the scroll happened.
        pointerPos = convert(event.locationInWindow, from: nil)
        let tool = toolbarState.effectiveSubPanelTool
        switch tool {
        case .text:
            toolbarState.fontSize = AnnotationStyleMemory.stepped(
                toolbarState.fontSize, by: Float(steps * 2), in: AnnotationStyleMemory.fontSizeRange
            )
            showPointerBadge(L10n.t("字号 \(Int(toolbarState.fontSize.rounded()))", "Size \(Int(toolbarState.fontSize.rounded()))"))
        case .mosaic:
            let range = AnnotationStyleMemory.mosaicBlockSizeRange
            let next = Int(toolbarState.mosaicBlockSize) + steps * 2
            toolbarState.mosaicBlockSize = UInt32(min(Int(range.upperBound), max(Int(range.lowerBound), next)))
            showPointerBadge(L10n.t("打码大小 \(toolbarState.mosaicBlockSize)", "Redaction size \(toolbarState.mosaicBlockSize)"))
        case .stamp:
            toolbarState.stampSize = AnnotationStyleMemory.stepped(
                toolbarState.stampSize.rounded(), by: Float(steps * 4), in: AnnotationStyleMemory.stampSizeRange
            )
            showPointerBadge(L10n.t("大小 \(Int(toolbarState.stampSize.rounded()))", "Size \(Int(toolbarState.stampSize.rounded()))"))
        case .spotlight:
            let range = AnnotationStyleMemory.spotlightDimRange
            let next = ((toolbarState.spotlightDim + Float(steps) * 0.05) * 20).rounded() / 20
            toolbarState.spotlightDim = min(range.upperBound, max(range.lowerBound, next))
            showPointerBadge(L10n.t("变暗 \(Int((toolbarState.spotlightDim * 100).rounded()))%", "Dim \(Int((toolbarState.spotlightDim * 100).rounded()))%"))
        case .select:
            break
        case .highlight, .counter:
            // Fixed sizes: say so, instead of a scroll that seems to do nothing.
            showPointerBadge(L10n.t("\(tool.displayName)的大小是固定的", "\(tool.displayName) has a fixed size"))
        default:
            let range = AnnotationStyleMemory.strokeWidthRange
            toolbarState.strokeWidth = min(range.upperBound, max(range.lowerBound, toolbarState.strokeWidth.rounded() + Float(steps)))
            showPointerBadge(L10n.t("线宽 \(Int(toolbarState.strokeWidth.rounded()))", "Width \(Int(toolbarState.strokeWidth.rounded()))"))
        }
    }

    // MARK: - Mouse Events

    override func mouseEntered(with event: NSEvent) {
        // Another display holds the selection: keys stay with it, so a tool key pressed with the
        // pointer here is not read as a color pick that ends the capture.
        if !hasSelection, selectionElsewhere() != nil { return }
        // An editing window is an ordinary window: passing over it must not take the keyboard from
        // the one being typed in, where the next Space would then save this image.
        if editOnlyMode, window?.isKeyWindow != true { return }
        window?.makeKey()
        // Text being typed keeps the keyboard when the pointer leaves and comes back.
        if let field = activeTextField {
            window?.makeFirstResponder(field)
        } else if !isEditingInToolbar {
            window?.makeFirstResponder(self)
        }
    }

    /// Whether a text field in the toolbar (the size row's width or height) has the keyboard.
    private var isEditingInToolbar: Bool {
        guard let host = toolbarHost,
              let editor = window?.firstResponder as? NSText,
              let field = editor.delegate as? NSView else { return false }
        return field.isDescendant(of: host)
    }

    override func mouseExited(with event: NSEvent) {
        if selection == nil {
            pointerPos = nil
            hoveredWindow = nil
            needsDisplay = true
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        pointerPos = pt
        if selection == nil {
            hoveredWindow = windows.first(where: { $0.rectTopLeft.contains(pt) })
        }
        updateCursor(at: pt)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        // A click here would start a new selection and clear the one on the other display; keep
        // its annotations, as a click outside the selection does on the same display.
        if !hasSelection, let other = selectionElsewhere(), other.hasAnnotations {
            other.showAnnotationsKeepSelectionWarning()
            return
        }
        window?.makeKey()
        window?.makeFirstResponder(self)
        if showsShortcutSheet {
            showsShortcutSheet = false
            needsDisplay = true
        }
        let pt = convert(event.locationInWindow, from: nil)
        if let host = toolbarHost, !host.isHidden, host.frame.contains(pt) {
            return
        }
        // The size label above the selection opens the size row: exact size, ratios, common sizes.
        if !editOnlyMode, let sel = selection, dimensionBadgeRect(for: sel).contains(pt) {
            toolbarState.showsSizeBar.toggle()
            toolbarState.showsMoreActions = false
            return
        }
        pointerPos = pt
        dragStart = pt
        dragCurrent = pt
        pressPickedFirstWindow = false
        dragDidModifyAnnotation = false
        dragSnapshotBeforeEdit = nil

        if activeTextField != nil {
            commitActiveTextField()
        }

        // Double-click on an existing text annotation -> inline re-edit its text content
        if event.clickCount == 2,
           selection != nil,
           let textIdx = annotations.indices.reversed().first(where: { idx in
               if case .text = annotations[idx] {
                   return annotations[idx].hitTest(at: pt, preferInterior: true, scale: fixedSizeScale)
               }
               return false
           }),
           case let .text(pos, content, _) = annotations[textIdx] {
            selectAnnotation(at: textIdx)
            openInlineTextField(
                at: CGPoint(x: CGFloat(pos.x), y: CGFloat(pos.y)),
                existingText: content,
                editingIndex: textIdx
            )
            return
        }

        // Double-click inside selection triggers the configured action (Copy / Pin / Save)
        // across all annotation tools (after checking existing text re-edit above).
        if event.clickCount == 2,
           let sel = selection, sel.contains(pt),
           !editOnlyMode,
           config.double_click_action != .none,
           !(toolbarHost?.isHidden == false && toolbarHost!.frame.contains(pt)) {
            if let placed = lastClickPlacedCounter,
               placed.index == annotations.count - 1,
               hypot(pt.x - placed.location.x, pt.y - placed.location.y) <= 10,
               event.timestamp - placed.timestamp <= NSEvent.doubleClickInterval {
                annotations.removeLast()
                recomputeNextCounter()
                if !undoSnapshots.isEmpty {
                    undoSnapshots.removeLast()
                    toolbarState.canUndo = !undoSnapshots.isEmpty
                }
                selectedAnnotationIndex = nil
            }
            lastClickPlacedCounter = nil
            if performDoubleClickAction() {
                return
            }
        }
        lastClickPlacedCounter = nil

        if let sel = selection {
            // 1. Prioritize handles of the currently selected annotation (arrow endpoints / 8 resize handles)
            if let idx = selectedAnnotationIndex, annotations.indices.contains(idx) {
                if case let (p0, p1)? = annotations[idx].endpoints {
                    if hypot(pt.x - p0.x, pt.y - p0.y) <= 11 {
                        dragMode = .draggingArrowStart(idx)
                        dragArrowOriginStart = p0
                        dragArrowOriginEnd = p1
                        dragSnapshotBeforeEdit = annotations
                        updateCursor(at: pt)
                        needsDisplay = true
                        return
                    }
                    if hypot(pt.x - p1.x, pt.y - p1.y) <= 11 {
                        dragMode = .draggingArrowEnd(idx)
                        dragArrowOriginStart = p0
                        dragArrowOriginEnd = p1
                        dragSnapshotBeforeEdit = annotations
                        updateCursor(at: pt)
                        needsDisplay = true
                        return
                    }
                } else if annotations[idx].hasResizeHandles {
                    let box = annotations[idx].boundingBox
                    if let handle = hitTestAnnotationHandles(rect: box, pt: pt) {
                        dragMode = .resizingAnnotation(idx, handle)
                        dragOriginRect = box
                        dragOriginalAnnotation = annotations[idx]
                        dragSnapshotBeforeEdit = annotations
                        updateCursor(at: pt)
                        needsDisplay = true
                        return
                    }
                }
            }

            // 2. Hit-test any existing vector annotation (all types in .select mode, or matching type in active tool)
            if let hit = hitTestEditableAnnotation(at: pt, activeTool: toolbarState.activeTool) {
                switch hit {
                case let .draggingArrowStart(idx), let .draggingArrowEnd(idx):
                    if case let (start, end)? = annotations[idx].endpoints {
                        selectAnnotation(at: idx)
                        dragMode = hit
                        dragArrowOriginStart = start
                        dragArrowOriginEnd = end
                        dragSnapshotBeforeEdit = annotations
                        updateCursor(at: pt)
                        needsDisplay = true
                        return
                    }
                case let .movingAnnotation(idx):
                    selectAnnotation(at: idx)
                    dragMode = hit
                    dragOriginRect = annotations[idx].boundingBox
                    dragOriginalAnnotation = annotations[idx]
                    dragSnapshotBeforeEdit = annotations
                    updateCursor(at: pt)
                    needsDisplay = true
                    return
                default:
                    break
                }
            }

            if toolbarState.activeTool == .text && sel.contains(pt) {
                selectedAnnotationIndex = nil
                openInlineTextField(at: pt, openedAt: event.timestamp)
                return
            }
            if toolbarState.activeTool == .counter && sel.contains(pt) {
                selectedAnnotationIndex = nil
                pushUndoSnapshot()
                annotations.append(.counter(
                    position: FfiPoint(x: Float(pt.x), y: Float(pt.y)),
                    number: nextCounter,
                    style: currentStyle()
                ))
                nextCounter += 1
                selectAnnotation(at: annotations.count - 1)
                lastClickPlacedCounter = (index: annotations.count - 1, timestamp: event.timestamp, location: pt)
                needsDisplay = true
                return
            }
            if toolbarState.activeTool == .stamp && sel.contains(pt) {
                selectedAnnotationIndex = nil
                pushUndoSnapshot()
                annotations.append(.stamp(
                    position: FfiPoint(x: Float(pt.x), y: Float(pt.y)),
                    symbol: toolbarState.stampSymbol,
                    size: toolbarState.stampSize
                ))
                selectAnnotation(at: annotations.count - 1)
                // A double-click places one stamp, not two, before its action runs.
                lastClickPlacedCounter = (index: annotations.count - 1, timestamp: event.timestamp, location: pt)
                needsDisplay = true
                return
            }
            if toolbarState.activeTool != .select && sel.contains(pt) {
                selectedAnnotationIndex = nil
                dragMode = .drawingAnnotation
                if toolbarState.activeTool == .freehand {
                    draftFreehand = [FfiPoint(x: Float(pt.x), y: Float(pt.y))]
                }
            } else if !editOnlyMode, let handle = hitTestHandles(sel: sel, pt: pt) {
                selectedAnnotationIndex = nil
                dragMode = handle
                dragOriginRect = sel
            } else if !editOnlyMode, sel.contains(pt) {
                selectedAnnotationIndex = nil
                dragMode = .movingSelection
                dragOriginRect = sel
            } else if editOnlyMode {
                selectedAnnotationIndex = nil
                dragMode = .none
            } else if !annotations.isEmpty {
                // Starting a new selection would throw away every annotation with no way back,
                // and a stray click just outside the selection while drawing is easy to make.
                selectedAnnotationIndex = nil
                dragMode = .none
                showOverlayToast(Self.annotationsKeepSelectionMessage, kind: .warning)
            } else {
                onSelectionStarted(capture.displayID)
                dragMode = .creatingSelection
                toolbarCustomOrigin = nil
                resetToolbarDragTracking()
                annotations.removeAll()
                undoSnapshots.removeAll()
                redoSnapshots.removeAll()
                selectedAnnotationIndex = nil
                mosaicPatchCache.removeAll()
                nextCounter = 1
                toolbarState.canUndo = false
                toolbarState.canRedo = false
                toolbarState.activeTool = .select
                hoveredWindow = windows.first(where: { $0.rectTopLeft.contains(pt) })
                selection = nil
            }
        } else {
            // Shift + Click toggles multi-window selection (iShot multi-window capture)
            if event.modifierFlags.contains(.shift), let win = hoveredWindow {
                onSelectionStarted(capture.displayID)
                if let idx = selectedWindows.firstIndex(where: { $0.id == win.id }) {
                    selectedWindows.remove(at: idx)
                } else {
                    selectedWindows.append(win)
                    pressPickedFirstWindow = selectedWindows.count == 1
                }
                dragMode = .none
                updateToolbarVisibility()
                needsDisplay = true
                return
            }

            selectedWindows.removeAll()
            onSelectionStarted(capture.displayID)
            dragMode = .creatingSelection
            hoveredWindow = windows.first(where: { $0.rectTopLeft.contains(pt) })
        }

        updateCursor(at: pt)
        updateToolbarVisibility()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        pointerPos = pt
        dragCurrent = pt

        // ⇧ was held to draw a square, not to pick the window the drag began on. With windows
        // picked before, a slip of the mouse must not drop them.
        if pressPickedFirstWindow, hypot(pt.x - dragStart.x, pt.y - dragStart.y) >= 4 {
            pressPickedFirstWindow = false
            selectedWindows.removeAll()
            dragMode = .creatingSelection
            updateToolbarVisibility()
        }

        switch dragMode {
        case .creatingSelection:
            if selection != nil || hypot(pt.x - dragStart.x, pt.y - dragStart.y) >= 4 {
                let end = constrainedDragPoint(pt, from: dragStart, tool: nil, shift: event.modifierFlags.contains(.shift))
                selection = rectFromTwoPoints(dragStart, end).intersection(bounds)
            }
        case .movingSelection:
            let dx = pt.x - dragStart.x
            let dy = pt.y - dragStart.y
            var moved = dragOriginRect.offsetBy(dx: dx, dy: dy)
            moved.origin.x = max(0, min(moved.origin.x, bounds.width - moved.width))
            moved.origin.y = max(0, min(moved.origin.y, bounds.height - moved.height))
            selection = moved
        case .resizeN, .resizeS, .resizeW, .resizeE, .resizeNW, .resizeNE, .resizeSW, .resizeSE:
            var minX = dragOriginRect.minX
            var minY = dragOriginRect.minY
            var maxX = dragOriginRect.maxX
            var maxY = dragOriginRect.maxY
            switch dragMode {
            case .resizeN: minY = pt.y
            case .resizeS: maxY = pt.y
            case .resizeW: minX = pt.x
            case .resizeE: maxX = pt.x
            case .resizeNW: minX = pt.x; minY = pt.y
            case .resizeNE: maxX = pt.x; minY = pt.y
            case .resizeSW: minX = pt.x; maxY = pt.y
            case .resizeSE: maxX = pt.x; maxY = pt.y
            default: break
            }
            selection = rectFromTwoPoints(CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: maxY)).intersection(bounds)
        case .drawingAnnotation:
            if toolbarState.activeTool == .freehand {
                draftFreehand.append(FfiPoint(x: Float(pt.x), y: Float(pt.y)))
            } else {
                dragCurrent = constrainedDragPoint(
                    pt,
                    from: dragStart,
                    tool: toolbarState.activeTool,
                    shift: event.modifierFlags.contains(.shift)
                )
            }
        case let .draggingArrowStart(idx):
            guard annotations.indices.contains(idx),
                  case let (_, end)? = annotations[idx].endpoints else { break }
            // ⇧ keeps the moved end on a 45° line from the other one.
            let clamped = clampPointToSelection(constrainedDragPoint(
                pt, from: end, tool: annotations[idx].toolKind, shift: event.modifierFlags.contains(.shift)
            ))
            if hypot(clamped.x - dragArrowOriginStart.x, clamped.y - dragArrowOriginStart.y) > 0.5 {
                dragDidModifyAnnotation = true
            }
            annotations[idx] = annotations[idx].withEndpoints(start: clamped, end: end)
        case let .draggingArrowEnd(idx):
            guard annotations.indices.contains(idx),
                  case let (start, _)? = annotations[idx].endpoints else { break }
            let clamped = clampPointToSelection(constrainedDragPoint(
                pt, from: start, tool: annotations[idx].toolKind, shift: event.modifierFlags.contains(.shift)
            ))
            if hypot(clamped.x - dragArrowOriginEnd.x, clamped.y - dragArrowOriginEnd.y) > 0.5 {
                dragDidModifyAnnotation = true
            }
            annotations[idx] = annotations[idx].withEndpoints(start: start, end: clamped)
        case let .movingAnnotation(idx):
            guard annotations.indices.contains(idx),
                  let original = dragOriginalAnnotation else { break }
            var move = CGVector(dx: pt.x - dragStart.x, dy: pt.y - dragStart.y)
            if hypot(move.dx, move.dy) > 0.5 {
                dragDidModifyAnnotation = true
            }
            if let sel = selection {
                move = AnnotationItem.limitedMove(move, of: dragOriginRect, within: sel)
            }
            annotations[idx] = original.translated(dx: move.dx, dy: move.dy)
        case let .resizingAnnotation(idx, handle):
            guard annotations.indices.contains(idx),
                  let original = dragOriginalAnnotation else { break }
            var minX = dragOriginRect.minX
            var minY = dragOriginRect.minY
            var maxX = dragOriginRect.maxX
            var maxY = dragOriginRect.maxY
            let clamped = clampPointToSelection(pt)
            switch handle {
            case .n: minY = clamped.y
            case .s: maxY = clamped.y
            case .w: minX = clamped.x
            case .e: maxX = clamped.x
            case .nw: minX = clamped.x; minY = clamped.y
            case .ne: maxX = clamped.x; minY = clamped.y
            case .sw: minX = clamped.x; maxY = clamped.y
            case .se: maxX = clamped.x; maxY = clamped.y
            }
            let resized = rectFromTwoPoints(CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: maxY))
            if resized.width >= 8 && resized.height >= 8 {
                dragDidModifyAnnotation = true
                annotations[idx] = original.resized(from: dragOriginRect, to: resized, scale: fixedSizeScale)
                // The options show the new size; the next change of one would bring the old size back.
                toolbarState.isSyncingSelection = true
                switch annotations[idx] {
                case let .text(_, _, style): toolbarState.fontSize = style.font_size
                case let .stamp(_, _, size): toolbarState.stampSize = size
                default: break
                }
                toolbarState.isSyncingSelection = false
            }
        case .none:
            break
        }

        updateCursor(at: pt)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        dragCurrent = pt
        if dragMode == .drawingAnnotation {
            dragCurrent = constrainedDragPoint(
                pt,
                from: dragStart,
                tool: toolbarState.activeTool,
                shift: event.modifierFlags.contains(.shift)
            )
        }

        if dragMode == .creatingSelection {
            if selection == nil || (selection!.width < 4 || selection!.height < 4) {
                selection = hoveredWindow?.rectTopLeft
            }
            if ocrMode, selection != nil {
                dragMode = .none
                finishWithAction(.ocr)
                return
            }
            if recordMode, selection != nil {
                dragMode = .none
                triggerRecord()
                return
            }
            if scrollMode, selection != nil {
                dragMode = .none
                triggerScrollCapture()
                return
            }
        } else if dragMode == .drawingAnnotation {
            let r = rectFromTwoPoints(dragStart, dragCurrent)
            let rectFfi = ffiRect(from: r)
            let style = currentStyle()
            var newItem: AnnotationItem?
            switch toolbarState.activeTool {
            case .rect where r.width >= 2 && r.height >= 2:
                newItem = .rect(rect: rectFfi, style: style, corner_radius: currentRectCornerRadius)
            case .ellipse where r.width >= 2 && r.height >= 2:
                newItem = .ellipse(rect: rectFfi, style: style)
            case .arrow where hypot(dragCurrent.x - dragStart.x, dragCurrent.y - dragStart.y) >= 3:
                newItem = .arrow(
                    start: FfiPoint(x: Float(dragStart.x), y: Float(dragStart.y)),
                    end: FfiPoint(x: Float(dragCurrent.x), y: Float(dragCurrent.y)),
                    style: style
                )
            case .freehand where draftFreehand.count >= 2:
                newItem = .freehand(points: draftFreehand, style: style)
            case .mosaic where r.width >= 4 && r.height >= 4:
                newItem = .mosaic(
                    rect: rectFfi,
                    block_size: toolbarState.mosaicBlockSize,
                    mode: toolbarState.mosaicMode,
                    opacity: toolbarState.mosaicOpacity
                )
            case .highlight where r.width >= 2 && r.height >= 2:
                newItem = .highlight(rect: rectFfi, color: style.color)
            case .line where hypot(dragCurrent.x - dragStart.x, dragCurrent.y - dragStart.y) >= 3:
                newItem = .line(
                    start: FfiPoint(x: Float(dragStart.x), y: Float(dragStart.y)),
                    end: FfiPoint(x: Float(dragCurrent.x), y: Float(dragCurrent.y)),
                    style: style
                )
            case .ruler where hypot(dragCurrent.x - dragStart.x, dragCurrent.y - dragStart.y) >= 3:
                newItem = .ruler(
                    start: FfiPoint(x: Float(dragStart.x), y: Float(dragStart.y)),
                    end: FfiPoint(x: Float(dragCurrent.x), y: Float(dragCurrent.y)),
                    style: style,
                    px_per_pt: Float(rulerScale)
                )
            case .spotlight where r.width >= 8 && r.height >= 8:
                newItem = .spotlight(rect: rectFfi, dim: toolbarState.spotlightDim)
            case .magnifier where r.width >= 16 && r.height >= 16:
                newItem = .magnifier(rect: rectFfi, zoom: toolbarState.magnifierZoom, style: style)
            default: break
            }
            if let item = newItem {
                pushUndoSnapshot()
                annotations.append(item)
                selectAnnotation(at: annotations.count - 1)
            }
            draftFreehand.removeAll()
        } else if dragDidModifyAnnotation, let snapshot = dragSnapshotBeforeEdit {
            pushUndoSnapshot(snapshot)
        }

        let previousDragMode = dragMode
        pressPickedFirstWindow = false
        dragSnapshotBeforeEdit = nil
        dragOriginalAnnotation = nil
        dragDidModifyAnnotation = false
        dragMode = .none
        updateCursor(at: pt)
        updateToolbarVisibility()
        needsDisplay = true

        switch previousDragMode {
        case .creatingSelection, .movingSelection,
             .resizeN, .resizeS, .resizeW, .resizeE,
             .resizeNW, .resizeNE, .resizeSW, .resizeSE:
            scheduleBarcodeDetection()
        default:
            break
        }
    }

    // MARK: - Local QR/Barcode Instant Recognition & Smart Auto-Redaction

    /// The selected pixels, to read text and codes in. An image edited again is read itself: the
    /// canvas can show a long one much smaller, with its small print blurred away.
    private func croppedSelectionCGImage(for sel: CGRect) -> CGImage? {
        if let edited = reEditedImage { return edited.image }
        let geometry = CaptureGeometry(image: capture.image, logicalSize: bounds.size)
        return capture.image.cropping(to: geometry.clampedPixelRect(for: sel))
    }

    private func scheduleBarcodeDetection() {
        barcodeTask?.cancel()
        guard config.detect_barcodes, let sel = selection, sel.width >= 20, sel.height >= 20,
              let cropped = croppedSelectionCGImage(for: sel) else {
            toolbarState.detectedBarcodes = []
            return
        }
        let targetSel = sel
        barcodeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            let found = await BarcodeService.detectBarcodes(in: cropped)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.selection == targetSel else { return }
                self.toolbarState.detectedBarcodes = found
                self.needsDisplay = true
            }
        }
    }

    private func performSmartRedact() {
        guard !toolbarState.isSmartRedacting,
              let sel = selectionForAreaAction(
                  tooSmall: L10n.t("选区太小，自动打码至少需要 20×20", "Selection too small: Auto-Redact needs at least 20 × 20"),
                  multiWindow: L10n.t("多窗口不能自动打码，请框选一个区域", "Auto-Redact needs one area, not several windows")
              ),
              let cropped = croppedSelectionCGImage(for: sel) else {
            return
        }
        commitActiveTextField()
        toolbarState.isSmartRedacting = true
        let targetSel = sel
        let scale = fixedSizeScale

        smartRedactTask?.cancel()
        smartRedactTask = Task { [weak self] in
            let result = await SmartRedactService.detectSensitiveRegions(
                in: cropped,
                selectionRectInCanvas: targetSel,
                scale: scale
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                self.toolbarState.isSmartRedacting = false
                let export = self.exportAfterRedact
                self.exportAfterRedact = nil
                let matches = result ?? []
                guard self.selection == targetSel else {
                    self.showOverlayToast(L10n.t(
                        "选区变了，没有自动打码，请再按一次 I",
                        "The selection changed, so nothing was redacted. Press I again"
                    ), kind: .warning)
                    return
                }

                // Regions an existing mosaic already hides are left alone.
                let existingMosaics: [(rect: CGRect, opacity: Float)] = self.annotations.compactMap { item in
                    if case let .mosaic(r, _, _, opacity) = item {
                        return (self.cgRect(from: r), opacity)
                    }
                    return nil
                }

                var newMosaics: [AnnotationItem] = []
                for match in matches {
                    let r = match.rectInCanvas
                    if !SmartRedactService.isHidden(r, by: existingMosaics, scale: scale) {
                        newMosaics.append(.mosaic(
                            rect: self.ffiRect(from: r),
                            block_size: max(10, self.toolbarState.mosaicBlockSize),
                            mode: self.toolbarState.mosaicMode,
                            opacity: 1.0
                        ))
                    }
                }

                if newMosaics.isEmpty {
                    let note = SmartRedactService.nothingRedactedNote(found: result?.count)
                    self.showOverlayToast(note.message, kind: note.kind)
                } else {
                    self.addRedaction(newMosaics)
                    self.showOverlayToast(L10n.t(
                        "已本地智能打码 \(newMosaics.count) 处敏感信息（⌘Z 可撤销）",
                        "Auto-redacted \(newMosaics.count) sensitive item(s) locally (⌘Z to undo)"
                    ), kind: .success)
                }

                // With nothing found the capture stays open: the message above would vanish with
                // it, and the image would be taken for a redacted one.
                if let export, !matches.isEmpty, self.window?.isVisible == true {
                    self.finishWithAction(export)
                }
            }
        }
    }

    /// Adds the mosaics of an automatic redaction as one undo step. Reading takes a moment, so an
    /// annotation may be in the middle of a drag by now: it is a step of its own, after this one,
    /// and undoing it must not take the redaction away with it.
    func addRedaction(_ mosaics: [AnnotationItem]) {
        if let beforeDrag = dragSnapshotBeforeEdit {
            pushUndoSnapshot(beforeDrag)
            dragSnapshotBeforeEdit = beforeDrag + mosaics
            annotations.append(contentsOf: mosaics)
        } else {
            pushUndoSnapshot()
            annotations.append(contentsOf: mosaics)
            // Selected with its style shown: the toolbar's own opacity could be lower, and
            // changing the size would then have made the redaction see-through.
            selectAnnotation(at: annotations.count - 1)
        }
        needsDisplay = true
    }

    /// Shows `text` by the pointer for a moment; a newer note replaces it at once.
    private func showPointerBadge(_ text: String, duration: TimeInterval = 1.0) {
        pointerBadge = text
        pointerBadgeWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.pointerBadge = nil
            self?.needsDisplay = true
        }
        pointerBadgeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        needsDisplay = true
    }

    private func showOverlayToast(_ message: String, kind: OverlayToastKind = .info) {
        toastDismissWorkItem?.cancel()
        toolbarState.statusToastKind = kind
        toolbarState.statusToast = message
        let work = DispatchWorkItem { [weak self] in
            self?.toolbarState.statusToast = nil
        }
        toastDismissWorkItem = work
        // A reason something could not be done stays a little longer than a confirmation.
        DispatchQueue.main.asyncAfter(deadline: .now() + (kind == .warning ? 4.0 : 2.8), execute: work)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // 1. Draw full-Retina captured desktop backdrop (flip context for CGImage)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(capture.image, in: bounds)
        ctx.restoreGState()

        let accent = NSColor.controlAccentColor
        let scrimColor = NSColor(white: 0, alpha: CGFloat(min(0.8, max(0.1, config.overlay_dim_opacity))))

        if let sel = selection {
            drawFourQuadrantScrim(ctx: ctx, cutout: sel, color: scrimColor)

            // Draw annotations clipped to selection
            ctx.saveGState()
            ctx.clip(to: sel)
            drawSpotlights(ctx: ctx, in: sel)
            for (idx, item) in annotations.enumerated() {
                if editingTextAnnotationIndex == idx { continue }
                drawAnnotation(ctx: ctx, item: item)
            }
            if dragMode == .drawingAnnotation {
                drawDraftAnnotation(ctx: ctx)
            }
            ctx.restoreGState()

            // Draw detected QR / barcode corner brackets inside selection
            if !toolbarState.detectedBarcodes.isEmpty {
                ctx.saveGState()
                ctx.clip(to: sel)
                for (bIdx, barcode) in toolbarState.detectedBarcodes.enumerated() {
                    let bb = barcode.boundingBoxTopLeft
                    let rect = CGRect(
                        x: sel.minX + bb.minX * sel.width,
                        y: sel.minY + bb.minY * sel.height,
                        width: bb.width * sel.width,
                        height: bb.height * sel.height
                    )
                    let isSelected = (bIdx == toolbarState.selectedBarcodeIndex)
                    drawBarcodeCornerBrackets(ctx: ctx, rect: rect, highlighted: isSelected)
                }
                ctx.restoreGState()
            }

            // Selection border + 8 handles (hidden in editOnlyMode)
            if !editOnlyMode {
                ctx.setStrokeColor(accent.cgColor)
                ctx.setLineWidth(1.5)
                ctx.stroke(sel)

                for h in selectionHandles(sel) {
                    let isHovered = hoveredResizeHandlePoint.map { hypot($0.x - h.x, $0.y - h.y) < 1.0 } ?? false
                    let r: CGFloat = isHovered ? 5.5 : 4.0
                    let hr = CGRect(x: h.x - r, y: h.y - r, width: r * 2, height: r * 2)
                    ctx.setFillColor((isHovered ? accent : NSColor.white).cgColor)
                    ctx.fillEllipse(in: hr)
                    ctx.setStrokeColor((isHovered ? NSColor.white : accent).cgColor)
                    ctx.setLineWidth(isHovered ? 2.0 : 1.5)
                    ctx.strokeEllipse(in: hr)
                }
            }

            // Draw interactive control handles for any selected vector annotation
            if let selIdx = selectedAnnotationIndex,
               editingTextAnnotationIndex != selIdx,
               annotations.indices.contains(selIdx) {
                drawSelectedAnnotationHandles(ctx: ctx, item: annotations[selIdx])
            }

            if !editOnlyMode {
                drawDimensionBadge(sel: sel)
            }

            // While a selection edge is being placed, the loupe stays up for pixel-exact edges.
            if config.show_magnifier, isPlacingSelectionEdge, let pos = pointerPos {
                drawMagnifierLoupe(ctx: ctx, pos: pos, showsColorKeys: false)
            }
        } else if !selectedWindows.isEmpty {
            // Multi-window Shift-select mode: dim background, punch out all selected windows with numbered badges
            ctx.setFillColor(scrimColor.cgColor)
            ctx.fill(bounds)

            for (idx, win) in selectedWindows.enumerated() {
                let r = win.rectTopLeft
                ctx.saveGState()
                ctx.clip(to: r)
                ctx.translateBy(x: 0, y: bounds.height)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(capture.image, in: bounds)
                ctx.restoreGState()

                ctx.setStrokeColor(accent.cgColor)
                ctx.setLineWidth(2.2)
                ctx.stroke(r)

                let badgeRect = CGRect(x: r.minX + 8, y: r.minY + 8, width: 22, height: 22)
                ctx.setFillColor(accent.cgColor)
                ctx.fillEllipse(in: badgeRect)
                let numStr = "\(idx + 1)"
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 12, weight: .bold),
                    .foregroundColor: NSColor.white
                ]
                let sz = (numStr as NSString).size(withAttributes: attrs)
                (numStr as NSString).draw(
                    at: CGPoint(x: badgeRect.midX - sz.width * 0.5, y: badgeRect.midY - sz.height * 0.5),
                    withAttributes: attrs
                )
            }

            if let hov = hoveredWindow, !selectedWindows.contains(where: { $0.id == hov.id }) {
                ctx.setStrokeColor(accent.withAlphaComponent(0.6).cgColor)
                ctx.setLineWidth(1.5)
                ctx.setLineDash(phase: 0, lengths: [6, 4])
                ctx.stroke(hov.rectTopLeft)
                ctx.setLineDash(phase: 0, lengths: [])
            }
        } else {
            if let win = hoveredWindow {
                drawFourQuadrantScrim(ctx: ctx, cutout: win.rectTopLeft, color: scrimColor)
                ctx.setStrokeColor(accent.cgColor)
                ctx.setLineWidth(2.0)
                ctx.stroke(win.rectTopLeft)
            } else {
                ctx.setFillColor(scrimColor.cgColor)
                ctx.fill(bounds)
            }

            if let pos = pointerPos {
                if config.show_crosshair {
                    ctx.setStrokeColor(accent.withAlphaComponent(0.75).cgColor)
                    ctx.setLineWidth(1.0)
                    ctx.move(to: CGPoint(x: 0, y: pos.y))
                    ctx.addLine(to: CGPoint(x: bounds.width, y: pos.y))
                    ctx.move(to: CGPoint(x: pos.x, y: 0))
                    ctx.addLine(to: CGPoint(x: pos.x, y: bounds.height))
                    ctx.strokePath()
                }
                if config.show_magnifier {
                    drawMagnifierLoupe(ctx: ctx, pos: pos, showsColorKeys: true)
                }
            }
            if showsSelectionHint, dragMode == .none, let pos = pointerPos {
                drawSelectionHint(near: pos)
            }
        }

        if let badge = pointerBadge, let pos = pointerPos {
            drawPointerBadge(badge, near: pos)
        }

        if showsShortcutSheet {
            drawShortcutSheet()
        }
    }

    /// A pill above and to the left of the pointer, clear of the loupe (below and to the right),
    /// kept on the screen.
    private func drawPointerBadge(_ text: String, near pos: CGPoint) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let width = size.width + 20
        let height = size.height + 10
        let gap: CGFloat = 14
        var x = pos.x - gap - width
        if x < 4 { x = min(bounds.width - width - 4, pos.x + gap) }
        var y = pos.y - gap - height
        if y < 4 { y = min(bounds.height - height - 4, pos.y + gap) }
        let pill = CGRect(x: x, y: y, width: width, height: height)
        let path = NSBezierPath(roundedRect: pill, xRadius: height * 0.5, yRadius: height * 0.5)
        NSColor(white: 0.08, alpha: 0.86).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.18).setStroke()
        path.lineWidth = 1
        path.stroke()
        (text as NSString).draw(at: CGPoint(x: pill.minX + 10, y: pill.minY + 5), withAttributes: attrs)
    }

    /// The list of keys, centered over the overlay (`?` toggles it, Esc or a click closes it).
    private func drawShortcutSheet() {
        let columns = OverlayShortcutSheet.columns()
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: NSColor(white: 0.62, alpha: 1)
        ]
        let keyAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: NSColor(red: 0.51, green: 0.76, blue: 1.0, alpha: 1)
        ]
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.white
        ]
        let headerAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let footAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor(white: 0.62, alpha: 1)
        ]

        let pad: CGFloat = 20
        let rowH: CGFloat = 19
        let titleH: CGFloat = 20
        let sectionGap: CGFloat = 10
        let keyColW: CGFloat = 88
        let textColW: CGFloat = 176
        let colGap: CGFloat = 28
        let headerH: CGFloat = 28
        let footerH: CGFloat = 24

        func columnHeight(_ sections: [OverlayShortcutSheet.Section]) -> CGFloat {
            sections.reduce(0) { $0 + titleH + CGFloat($1.rows.count) * rowH } + CGFloat(max(0, sections.count - 1)) * sectionGap
        }
        let bodyH = columns.map(columnHeight).max() ?? 0
        let width = pad * 2 + CGFloat(columns.count) * (keyColW + textColW) + CGFloat(max(0, columns.count - 1)) * colGap
        let height = pad * 2 + headerH + bodyH + footerH
        let panel = CGRect(
            x: (bounds.width - width) * 0.5,
            y: max(8, (bounds.height - height) * 0.5),
            width: width,
            height: height
        )
        let path = NSBezierPath(roundedRect: panel, xRadius: 12, yRadius: 12)
        NSColor(white: 0.08, alpha: 0.94).setFill()
        path.fill()
        NSColor(white: 1, alpha: 0.14).setStroke()
        path.lineWidth = 1
        path.stroke()

        let header = L10n.t("快捷键", "Keyboard Shortcuts")
        (header as NSString).draw(at: CGPoint(x: panel.minX + pad, y: panel.minY + pad - 2), withAttributes: headerAttrs)

        for (colIndex, sections) in columns.enumerated() {
            let colX = panel.minX + pad + CGFloat(colIndex) * (keyColW + textColW + colGap)
            var y = panel.minY + pad + headerH
            for (sectionIndex, section) in sections.enumerated() {
                if sectionIndex > 0 { y += sectionGap }
                (section.title as NSString).draw(at: CGPoint(x: colX, y: y + 2), withAttributes: titleAttrs)
                y += titleH
                for row in section.rows {
                    let key = Self.truncatedToWidth(row.key, maxWidth: keyColW - 8, attributes: keyAttrs)
                    let text = Self.truncatedToWidth(row.text, maxWidth: textColW - 4, attributes: textAttrs)
                    (key as NSString).draw(at: CGPoint(x: colX, y: y + 1), withAttributes: keyAttrs)
                    (text as NSString).draw(at: CGPoint(x: colX + keyColW, y: y), withAttributes: textAttrs)
                    y += rowH
                }
            }
        }

        let foot = L10n.t("拖动工具栏可以移动它 · 再按 ? 或 Esc 关闭", "Drag the toolbar to move it · Press ? or Esc to close")
        (foot as NSString).draw(at: CGPoint(x: panel.minX + pad, y: panel.maxY - pad - 12), withAttributes: footAttrs)
    }

    /// Creating the selection or dragging one of its edges or corners (not moving it whole).
    private var isPlacingSelectionEdge: Bool {
        switch dragMode {
        case .creatingSelection, .resizeN, .resizeS, .resizeW, .resizeE, .resizeNW, .resizeNE, .resizeSW, .resizeSE:
            return true
        default:
            return false
        }
    }

    /// One line at the bottom of the screen the pointer is on, listing what can be done before a
    /// selection exists. Shown for a user's first captures only (see `OverlayHint`).
    private func drawSelectionHint(near pos: CGPoint) {
        let text = L10n.t(
            "拖拽框选 · 单击选窗口 · ⇧ 单击多选 · H 复制色值 · ? 全部快捷键 · Esc 退出",
            "Drag to select · Click a window · ⇧-click for several · H copies the color · ? all keys · Esc quits"
        )
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let pill = CGRect(
            x: (bounds.width - size.width) * 0.5 - 14,
            y: bounds.height - size.height - 16 - 48,
            width: size.width + 28,
            height: size.height + 16
        )
        // Out of the way when the pointer is right on it.
        guard !pill.insetBy(dx: -20, dy: -20).contains(pos) else { return }
        let path = NSBezierPath(roundedRect: pill, xRadius: pill.height * 0.5, yRadius: pill.height * 0.5)
        NSColor(white: 0.08, alpha: 0.82).setFill()
        path.fill()
        (text as NSString).draw(at: CGPoint(x: pill.minX + 14, y: pill.minY + 8), withAttributes: attrs)
    }

    private func drawFourQuadrantScrim(ctx: CGContext, cutout: CGRect, color: NSColor) {
        ctx.setFillColor(color.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: bounds.width, height: cutout.minY))
        ctx.fill(CGRect(x: 0, y: cutout.maxY, width: bounds.width, height: bounds.height - cutout.maxY))
        ctx.fill(CGRect(x: 0, y: cutout.minY, width: cutout.minX, height: cutout.height))
        ctx.fill(CGRect(x: cutout.maxX, y: cutout.minY, width: bounds.width - cutout.maxX, height: cutout.height))
    }

    private func drawBarcodeCornerBrackets(ctx: CGContext, rect: CGRect, highlighted: Bool) {
        let color = highlighted ? NSColor.systemGreen : NSColor.systemGreen.withAlphaComponent(0.65)
        let cornerLen = max(8.0, min(18.0, min(rect.width, rect.height) * 0.24))
        ctx.saveGState()
        ctx.setFillColor(color.withAlphaComponent(highlighted ? 0.12 : 0.06).cgColor)
        ctx.fill(rect)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(highlighted ? 2.6 : 1.8)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Top-left
        ctx.move(to: CGPoint(x: rect.minX, y: rect.minY + cornerLen))
        ctx.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        ctx.addLine(to: CGPoint(x: rect.minX + cornerLen, y: rect.minY))
        // Top-right
        ctx.move(to: CGPoint(x: rect.maxX - cornerLen, y: rect.minY))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cornerLen))
        // Bottom-right
        ctx.move(to: CGPoint(x: rect.maxX, y: rect.maxY - cornerLen))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        ctx.addLine(to: CGPoint(x: rect.maxX - cornerLen, y: rect.maxY))
        // Bottom-left
        ctx.move(to: CGPoint(x: rect.minX + cornerLen, y: rect.maxY))
        ctx.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        ctx.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cornerLen))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static let dimensionBadgeAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white
    ]

    private func dimensionBadgeText(for sel: CGRect) -> String {
        let pw = Int((sel.width * capture.scaleFactor).rounded())
        let ph = Int((sel.height * capture.scaleFactor).rounded())
        return "\(pw) × \(ph)"
    }

    /// Where the size label sits: above the selection, or inside its top edge when there is no room.
    private func dimensionBadgeRect(for sel: CGRect) -> CGRect {
        let sz = (dimensionBadgeText(for: sel) as NSString).size(withAttributes: Self.dimensionBadgeAttributes)
        // Room for the chevron that says the label can be clicked.
        let pillW = sz.width + 26
        let pillH = sz.height + 6
        let y = sel.minY - pillH - 6 >= 4 ? sel.minY - pillH - 6 : sel.minY + 6
        return CGRect(x: max(4, sel.minX), y: y, width: pillW, height: pillH)
    }

    private func drawDimensionBadge(sel: CGRect) {
        let text = dimensionBadgeText(for: sel)
        let rect = dimensionBadgeRect(for: sel)
        let hovered = pointerPos.map { rect.contains($0) } ?? false
        let path = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
        NSColor(white: hovered ? 0.22 : 0.1, alpha: 0.85).setFill()
        path.fill()
        (text as NSString).draw(at: CGPoint(x: rect.minX + 7, y: rect.minY + 3), withAttributes: Self.dimensionBadgeAttributes)
        // A small chevron: the label opens the size row.
        let chevronAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.6)
        ]
        let chevron = "▾" as NSString
        let chevronSize = chevron.size(withAttributes: chevronAttrs)
        chevron.draw(
            at: CGPoint(x: rect.maxX - chevronSize.width - 6, y: rect.midY - chevronSize.height / 2),
            withAttributes: chevronAttrs
        )
    }

    private func drawMagnifierLoupe(ctx: CGContext, pos: CGPoint, showsColorKeys: Bool) {
        let loupeW: CGFloat = 160
        let headerH: CGFloat = 20
        let previewH: CGFloat = 100
        let footerH: CGFloat = 40
        let totalH = headerH + previewH + footerH
        let offset: CGFloat = 18

        let x = pos.x + offset + loupeW <= bounds.width ? pos.x + offset : max(4, pos.x - offset - loupeW)
        let y = pos.y + offset + totalH <= bounds.height ? pos.y + offset : max(4, pos.y - offset - totalH)
        let card = CGRect(x: x, y: y, width: loupeW, height: totalH)

        let bg = NSBezierPath(roundedRect: card, xRadius: 8, yRadius: 8)
        NSColor(red: 0.09, green: 0.11, blue: 0.15, alpha: 0.92).setFill()
        bg.fill()
        NSColor.controlAccentColor.setStroke()
        bg.lineWidth = 1.0
        bg.stroke()

        // Header label
        let rawLabel = hoveredWindow.map { $0.title.isEmpty ? $0.appName : $0.title } ?? L10n.t("桌面", "Desktop")
        let hAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let label = Self.truncatedToWidth(rawLabel, maxWidth: loupeW - 12, attributes: hAttrs)
        let hSz = (label as NSString).size(withAttributes: hAttrs)
        (label as NSString).draw(
            at: CGPoint(x: card.midX - hSz.width * 0.5, y: card.minY + (headerH - hSz.height) * 0.5),
            withAttributes: hAttrs
        )

        // Zoomed pixel preview: an odd number of pixels across, so one pixel sits in the middle.
        let previewRect = CGRect(x: card.minX + 2, y: card.minY + headerH, width: loupeW - 4, height: previewH)
        let (px, py, rgb) = samplePixel(at: pos)
        let halfW = max(3, Int((7 * capture.scaleFactor).rounded()))
        let halfH = max(2, Int((CGFloat(halfW) * previewRect.height / previewRect.width).rounded()))
        let cols = halfW * 2 + 1
        let rows = halfH * 2 + 1
        let cropRect = CGRect(
            x: max(0, min(capture.image.width - cols, px - halfW)),
            y: max(0, min(capture.image.height - rows, py - halfH)),
            width: cols,
            height: rows
        )
        let cellW = previewRect.width / CGFloat(cols)
        let cellH = previewRect.height / CGFloat(rows)
        if let sub = capture.image.cropping(to: cropRect) {
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.translateBy(x: 0, y: previewRect.minY + previewRect.maxY)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(sub, in: previewRect)
            ctx.restoreGState()
        }

        // Pixel grid, when the pixels are large enough to tell apart.
        if cellW >= 5 {
            ctx.saveGState()
            ctx.setStrokeColor(NSColor(white: 1, alpha: 0.10).cgColor)
            ctx.setLineWidth(0.5)
            for c in 1..<cols {
                let gx = previewRect.minX + CGFloat(c) * cellW
                ctx.move(to: CGPoint(x: gx, y: previewRect.minY))
                ctx.addLine(to: CGPoint(x: gx, y: previewRect.maxY))
            }
            for r in 1..<rows {
                let gy = previewRect.minY + CGFloat(r) * cellH
                ctx.move(to: CGPoint(x: previewRect.minX, y: gy))
                ctx.addLine(to: CGPoint(x: previewRect.maxX, y: gy))
            }
            ctx.strokePath()
            ctx.restoreGState()
        }

        // The sampled pixel, outlined (where it lands in the crop, which is clamped at image edges).
        let centerCell = CGRect(
            x: previewRect.minX + CGFloat(px - Int(cropRect.minX)) * cellW,
            y: previewRect.minY + CGFloat(py - Int(cropRect.minY)) * cellH,
            width: cellW,
            height: cellH
        )
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(1.5)
        ctx.stroke(centerCell.insetBy(dx: -1, dy: -1))
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.6).cgColor)
        ctx.setLineWidth(0.75)
        ctx.stroke(centerCell.insetBy(dx: -2.25, dy: -2.25))

        // Footer: coordinates and RGB, then a swatch of the color with its HEX and the copy keys.
        let fTop = card.minY + headerH + previewH + 5
        let fAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .regular),
            .foregroundColor: NSColor(white: 0.86, alpha: 1.0)
        ]
        ("\(px),\(py)" as NSString).draw(at: CGPoint(x: card.minX + 7, y: fTop), withAttributes: fAttrs)

        let rgbText = "\(rgb.0),\(rgb.1),\(rgb.2)"
        let rgbSz = (rgbText as NSString).size(withAttributes: fAttrs)
        (rgbText as NSString).draw(at: CGPoint(x: card.maxX - 7 - rgbSz.width, y: fTop), withAttributes: fAttrs)

        let line2 = fTop + 16
        let swatch = CGRect(x: card.minX + 7, y: line2 + 1, width: 12, height: 12)
        ctx.setFillColor(NSColor(srgbRed: CGFloat(rgb.0) / 255, green: CGFloat(rgb.1) / 255, blue: CGFloat(rgb.2) / 255, alpha: 1).cgColor)
        ctx.fill(swatch)
        ctx.setStrokeColor(NSColor(white: 1, alpha: 0.45).cgColor)
        ctx.setLineWidth(1)
        ctx.stroke(swatch.insetBy(dx: -0.5, dy: -0.5))

        let hexText = String(format: "#%02X%02X%02X", rgb.0, rgb.1, rgb.2)
        let hexAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: NSColor(red: 0.51, green: 0.76, blue: 1.0, alpha: 1.0)
        ]
        (hexText as NSString).draw(at: CGPoint(x: swatch.maxX + 6, y: line2), withAttributes: hexAttrs)

        // H copies #HEX, ⇧H copies HEX without #, R copies rgb().
        if showsColorKeys {
            let keyAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .medium),
                .foregroundColor: NSColor(white: 0.62, alpha: 1.0)
            ]
            let keys = "H ⇧H R"
            let keySz = (keys as NSString).size(withAttributes: keyAttrs)
            (keys as NSString).draw(at: CGPoint(x: card.maxX - 7 - keySz.width, y: line2 + 1), withAttributes: keyAttrs)
        }
    }

    /// Shortens `text` with a trailing "…" so it fits `maxWidth`; CJK and Latin titles get the same room.
    static func truncatedToWidth(_ text: String, maxWidth: CGFloat, attributes: [NSAttributedString.Key: Any]) -> String {
        func width(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: attributes).width }
        guard width(text) > maxWidth else { return text }
        var chars = Array(text)
        while !chars.isEmpty, width(String(chars) + "…") > maxWidth {
            chars.removeLast()
        }
        return String(chars).trimmingCharacters(in: .whitespaces) + "…"
    }

    private func drawAnnotation(ctx: CGContext, item: AnnotationItem) {
        switch item {
        case let .rect(r, style, cornerRadius):
            // Same shapes as the export engine, so what is drawn here is what gets copied.
            ImageExportEngine.drawShape(
                ctx: ctx,
                path: ImageExportEngine.roundedRectPath(cgRect(from: r), cornerRadius: CGFloat(cornerRadius)),
                style: style,
                lineWidth: CGFloat(style.stroke_width)
            )
        case let .ellipse(r, style):
            ImageExportEngine.drawShape(
                ctx: ctx,
                path: CGPath(ellipseIn: cgRect(from: r), transform: nil),
                style: style,
                lineWidth: CGFloat(style.stroke_width)
            )
        case let .line(start, end, style):
            ImageExportEngine.drawStraightLine(
                ctx: ctx,
                start: CGPoint(x: CGFloat(start.x), y: CGFloat(start.y)),
                end: CGPoint(x: CGFloat(end.x), y: CGFloat(end.y)),
                strokeWidth: CGFloat(style.stroke_width),
                color: style.color.nsColor(opacity: style.opacity)
            )
        case let .ruler(start, end, style, pxPerPt):
            ImageExportEngine.drawRuler(
                ctx: ctx,
                start: CGPoint(x: CGFloat(start.x), y: CGFloat(start.y)),
                end: CGPoint(x: CGFloat(end.x), y: CGFloat(end.y)),
                strokeWidth: CGFloat(style.stroke_width),
                color: style.color.nsColor(opacity: style.opacity),
                label: ImageExportEngine.rulerLabel(start: start, end: end, pxPerPt: pxPerPt),
                scale: fixedSizeScale
            )
        case .spotlight:
            break  // Drawn once for all spotlights, under the other annotations (`drawSpotlights`).
        case let .magnifier(r, zoom, style):
            let lens = cgRect(from: r)
            let geometry = CaptureGeometry(image: capture.image, logicalSize: bounds.size)
            ImageExportEngine.drawMagnifier(
                ctx: ctx,
                lens: lens,
                source: capture.image,
                sourceRectPx: geometry.pixelRect(for: lens),
                covers: annotations.compactMap { mosaicCover(for: $0) },
                zoom: CGFloat(zoom),
                borderColor: style.color.nsColor(opacity: style.opacity),
                borderWidth: CGFloat(style.stroke_width)
            )
        case let .stamp(pos, symbol, size):
            ImageExportEngine.drawStamp(
                ctx: ctx,
                center: CGPoint(x: CGFloat(pos.x), y: CGFloat(pos.y)),
                symbol: symbol,
                size: CGFloat(size)
            )
        case let .arrow(start, end, style):
            let p0 = CGPoint(x: CGFloat(start.x), y: CGFloat(start.y))
            let p1 = CGPoint(x: CGFloat(end.x), y: CGFloat(end.y))
            ImageExportEngine.drawTaperedArrow(
                ctx: ctx,
                start: p0,
                end: p1,
                strokeWidth: CGFloat(style.stroke_width),
                color: style.color.nsColor(opacity: style.opacity),
                curved: style.curved_arrow,
                scale: fixedSizeScale
            )
        case let .freehand(points, style):
            guard points.count >= 2 else { return }
            ctx.setStrokeColor(style.color.nsColor(opacity: style.opacity).cgColor)
            ctx.setLineWidth(CGFloat(style.stroke_width))
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: CGFloat(points[0].x), y: CGFloat(points[0].y)))
            for pt in points.dropFirst() {
                ctx.addLine(to: CGPoint(x: CGFloat(pt.x), y: CGFloat(pt.y)))
            }
            ctx.strokePath()
        case let .mosaic(r, _, _, _):
            guard let cover = mosaicCover(for: item) else { return }
            ImageExportEngine.drawMosaicCover(cover, in: cgRect(from: r).intersection(bounds), ctx: ctx)
        case let .highlight(r, color):
            let rect = CGRect(x: CGFloat(r.min.x), y: CGFloat(r.min.y), width: CGFloat(r.max.x - r.min.x), height: CGFloat(r.max.y - r.min.y))
            ctx.setFillColor(color.nsColor.withAlphaComponent(0.37).cgColor)
            ctx.fill(rect)
        case let .text(pos, content, style):
            ImageExportEngine.drawStyledText(
                ctx: ctx,
                at: CGPoint(x: CGFloat(pos.x), y: CGFloat(pos.y)),
                content: content,
                style: style,
                scale: 1.0
            )
        case let .counter(pos, number, style):
            let c = CGPoint(x: CGFloat(pos.x), y: CGFloat(pos.y))
            let radius = 12 * fixedSizeScale
            let cr = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
            ctx.setFillColor(style.color.nsColor(opacity: style.opacity).cgColor)
            ctx.fillEllipse(in: cr)
            let numStr = "\(number)"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13 * fixedSizeScale, weight: .bold),
                .foregroundColor: ImageExportEngine.contrastingColor(for: style.color)
            ]
            let sz = (numStr as NSString).size(withAttributes: attrs)
            (numStr as NSString).draw(at: CGPoint(x: c.x - sz.width * 0.5, y: c.y - sz.height * 0.5), withAttributes: attrs)
        }
    }

    /// Dims the selection around every spotlight, the one being drawn included.
    private func drawSpotlights(ctx: CGContext, in sel: CGRect) {
        var items = annotations
        if dragMode == .drawingAnnotation, toolbarState.activeTool == .spotlight {
            items.append(.spotlight(rect: ffiRect(from: rectFromTwoPoints(dragStart, dragCurrent)), dim: toolbarState.spotlightDim))
        }
        guard let layer = AnnotationItem.spotlightLayer(in: items) else { return }
        ImageExportEngine.drawSpotlightDim(
            ctx: ctx,
            area: sel,
            clearRects: layer.rects.map { cgRect(from: $0) },
            dim: layer.dim,
            cornerRadius: ImageExportEngine.spotlightCornerRadius * fixedSizeScale
        )
    }

    private func drawDraftAnnotation(ctx: CGContext) {
        let r = rectFromTwoPoints(dragStart, dragCurrent)
        let ffiRect = FfiRect(
            min: FfiPoint(x: Float(r.minX), y: Float(r.minY)),
            max: FfiPoint(x: Float(r.maxX), y: Float(r.maxY))
        )
        let style = currentStyle()
        switch toolbarState.activeTool {
        case .rect: drawAnnotation(ctx: ctx, item: .rect(rect: ffiRect, style: style, corner_radius: currentRectCornerRadius))
        case .ellipse: drawAnnotation(ctx: ctx, item: .ellipse(rect: ffiRect, style: style))
        case .arrow:
            drawAnnotation(ctx: ctx, item: .arrow(
                start: FfiPoint(x: Float(dragStart.x), y: Float(dragStart.y)),
                end: FfiPoint(x: Float(dragCurrent.x), y: Float(dragCurrent.y)),
                style: style
            ))
            drawArrowEndpointHandles(ctx: ctx, start: dragStart, end: dragCurrent, borderColor: style.color.nsColor)
        case .freehand:
            drawAnnotation(ctx: ctx, item: .freehand(points: draftFreehand, style: style))
        case .mosaic:
            drawAnnotation(ctx: ctx, item: .mosaic(
                rect: ffiRect,
                block_size: toolbarState.mosaicBlockSize,
                mode: toolbarState.mosaicMode,
                opacity: toolbarState.mosaicOpacity
            ))
            if r.width >= 2 && r.height >= 2 {
                drawMosaicSelectionOverlay(ctx: ctx, rect: r)
            }
        case .highlight:
            drawAnnotation(ctx: ctx, item: .highlight(rect: ffiRect, color: style.color))
        case .line, .ruler:
            let start = FfiPoint(x: Float(dragStart.x), y: Float(dragStart.y))
            let end = FfiPoint(x: Float(dragCurrent.x), y: Float(dragCurrent.y))
            drawAnnotation(ctx: ctx, item: toolbarState.activeTool == .line
                ? .line(start: start, end: end, style: style)
                : .ruler(start: start, end: end, style: style, px_per_pt: Float(rulerScale)))
            drawArrowEndpointHandles(ctx: ctx, start: dragStart, end: dragCurrent, borderColor: style.color.nsColor)
        case .spotlight:
            // The dimming is drawn with the others; outline the area being left clear.
            if r.width >= 2 && r.height >= 2 {
                drawMosaicSelectionOverlay(ctx: ctx, rect: r)
            }
        case .magnifier:
            if r.width >= 4 && r.height >= 4 {
                drawAnnotation(ctx: ctx, item: .magnifier(rect: ffiRect, zoom: toolbarState.magnifierZoom, style: style))
            }
        default: break
        }
    }

    // MARK: - Live Mosaic Preview & Interactive Handle Rendering

    /// How a mosaic covers the capture, on the canvas and inside magnifiers; nil for anything
    /// else, or one too small to draw.
    private func mosaicCover(for item: AnnotationItem) -> ImageExportEngine.MosaicCover? {
        guard case let .mosaic(r, blockSize, mode, opacity) = item else { return nil }
        let rect = cgRect(from: r).intersection(bounds)
        guard !rect.isNull, rect.width >= 2, rect.height >= 2 else { return nil }
        let geometry = CaptureGeometry(image: capture.image, logicalSize: bounds.size)
        let avgScale = geometry.averageScale * fixedSizeScale
        let cropPx = geometry.pixelRect(for: rect).integral
            .intersection(CGRect(x: 0, y: 0, width: capture.image.width, height: capture.image.height))
        guard !cropPx.isNull else { return nil }

        let key = MosaicCacheKey(
            x: Int(cropPx.minX),
            y: Int(cropPx.minY),
            w: Int(cropPx.width),
            h: Int(cropPx.height),
            blockSize: blockSize,
            mode: mode
        )
        let patch: CGImage?
        if let cached = mosaicPatchCache[key] {
            patch = cached
        } else {
            // Room for every mosaic at once: Auto-Redact can add dozens.
            if mosaicPatchCache.count >= max(24, annotations.count * 2) {
                mosaicPatchCache.removeAll()
            }
            patch = ImageExportEngine.renderMosaicPatch(
                source: capture.image,
                cropRectPx: cropPx,
                blockSize: blockSize,
                mode: mode,
                scale: avgScale
            )
            if let patch {
                mosaicPatchCache[key] = patch
            }
        }

        return ImageExportEngine.MosaicCover(rectPx: cropPx, patch: patch, opacity: CGFloat(opacity))
    }

    private func drawSelectedAnnotationHandles(ctx: CGContext, item: AnnotationItem) {
        switch item {
        case let .arrow(start, end, style), let .line(start, end, style), let .ruler(start, end, style, _):
            let p0 = CGPoint(x: CGFloat(start.x), y: CGFloat(start.y))
            let p1 = CGPoint(x: CGFloat(end.x), y: CGFloat(end.y))
            drawArrowEndpointHandles(ctx: ctx, start: p0, end: p1, borderColor: style.color.nsColor)
        case .rect, .ellipse, .mosaic, .highlight, .freehand, .text, .spotlight, .magnifier, .stamp:
            drawBoundingBoxSelectionOverlay(ctx: ctx, rect: item.boundingBox, dashed: item.toolKind != .mosaic)
        case let .counter(pos, _, _):
            let c = CGPoint(x: CGFloat(pos.x), y: CGFloat(pos.y))
            let ring = CGRect(x: c.x - 16, y: c.y - 16, width: 32, height: 32)
            ctx.saveGState()
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(2.0)
            ctx.setLineDash(phase: 0, lengths: [4, 3])
            ctx.strokeEllipse(in: ring)
            ctx.restoreGState()
        }
    }

    private func drawBoundingBoxSelectionOverlay(ctx: CGContext, rect: CGRect, dashed: Bool) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.78).cgColor)
        ctx.setLineWidth(1.1)
        if dashed {
            ctx.setLineDash(phase: 0, lengths: [4, 3])
        }
        ctx.stroke(rect)
        ctx.setLineDash(phase: 0, lengths: [])

        for h in selectionHandles(rect) {
            let isHovered = hoveredResizeHandlePoint.map { hypot($0.x - h.x, $0.y - h.y) < 1.0 } ?? false
            let radius: CGFloat = isHovered ? 5.6 : 4.2
            let hr = CGRect(x: h.x - radius, y: h.y - radius, width: radius * 2, height: radius * 2)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 1), blur: 2.5, color: NSColor(white: 0, alpha: 0.38).cgColor)
            ctx.setFillColor((isHovered ? NSColor.controlAccentColor : NSColor.white).cgColor)
            ctx.fillEllipse(in: hr)
            ctx.restoreGState()

            ctx.setStrokeColor((isHovered ? NSColor.white : NSColor.controlAccentColor).cgColor)
            ctx.setLineWidth(isHovered ? 1.8 : 1.2)
            ctx.strokeEllipse(in: hr)
        }
        ctx.restoreGState()
    }

    /// Crisp white circular handles with colored border at both arrow endpoints (matching reference).
    private func drawArrowEndpointHandles(ctx: CGContext, start: CGPoint, end: CGPoint, borderColor: NSColor) {
        let radius: CGFloat = 5.0
        for pt in [start, end] {
            let hr = CGRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2, height: radius * 2)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: NSColor(white: 0, alpha: 0.35).cgColor)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: hr)
            ctx.restoreGState()

            ctx.setStrokeColor(borderColor.cgColor)
            ctx.setLineWidth(1.8)
            ctx.strokeEllipse(in: hr)
        }
    }

    /// Subtle border + 8 white circular resize handles around a mosaic / frosted-glass region.
    private func drawMosaicSelectionOverlay(ctx: CGContext, rect: CGRect) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.65).cgColor)
        ctx.setLineWidth(1.0)
        ctx.stroke(rect)

        let radius: CGFloat = 4.2
        for h in selectionHandles(rect) {
            let hr = CGRect(x: h.x - radius, y: h.y - radius, width: radius * 2, height: radius * 2)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 1), blur: 2.5, color: NSColor(white: 0, alpha: 0.38).cgColor)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: hr)
            ctx.restoreGState()

            ctx.setStrokeColor(NSColor(white: 0.25, alpha: 0.65).cgColor)
            ctx.setLineWidth(1.1)
            ctx.strokeEllipse(in: hr)
        }
        ctx.restoreGState()
    }

    // MARK: - Helpers

    private var currentRectCornerRadius: Float {
        toolbarState.roundedRect ? AnnotationStyleMemory.roundedRectRadius : 0
    }

    private func currentStyle() -> FfiAnnotationStyle {
        toolbarState.annotationStyle
    }

    /// Image pixels per canvas point, the unit a new ruler measures in.
    private var rulerScale: CGFloat {
        rulerPixelsPerPoint ?? CaptureGeometry(image: capture.image, logicalSize: bounds.size).averageScale
    }

    private func rectFromTwoPoints(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }

    private func cgRect(from r: FfiRect) -> CGRect {
        CGRect(
            x: CGFloat(min(r.min.x, r.max.x)),
            y: CGFloat(min(r.min.y, r.max.y)),
            width: CGFloat(abs(r.max.x - r.min.x)),
            height: CGFloat(abs(r.max.y - r.min.y))
        )
    }

    private func ffiRect(from r: CGRect) -> FfiRect {
        FfiRect(
            min: FfiPoint(x: Float(r.minX), y: Float(r.minY)),
            max: FfiPoint(x: Float(r.maxX), y: Float(r.maxY))
        )
    }

    private func clampPointToSelection(_ pt: CGPoint) -> CGPoint {
        guard let sel = selection else { return pt }
        return CGPoint(
            x: max(sel.minX, min(sel.maxX, pt.x)),
            y: max(sel.minY, min(sel.maxY, pt.y))
        )
    }

    private func selectionHandles(_ sel: CGRect) -> [CGPoint] {
        [
            CGPoint(x: sel.minX, y: sel.minY),
            CGPoint(x: sel.midX, y: sel.minY),
            CGPoint(x: sel.maxX, y: sel.minY),
            CGPoint(x: sel.maxX, y: sel.midY),
            CGPoint(x: sel.maxX, y: sel.maxY),
            CGPoint(x: sel.midX, y: sel.maxY),
            CGPoint(x: sel.minX, y: sel.maxY),
            CGPoint(x: sel.minX, y: sel.midY)
        ]
    }

    private func hitTestHandles(sel: CGRect, pt: CGPoint) -> OverlayDragMode? {
        let modes: [OverlayDragMode] = [.resizeNW, .resizeN, .resizeNE, .resizeE, .resizeSE, .resizeS, .resizeSW, .resizeW]
        for (h, mode) in zip(selectionHandles(sel), modes) {
            if hypot(pt.x - h.x, pt.y - h.y) <= 10 {
                return mode
            }
        }
        return nil
    }

    private func hitTestAnnotationHandles(rect: CGRect, pt: CGPoint) -> AnnotationHandle? {
        let handles: [AnnotationHandle] = [.nw, .n, .ne, .e, .se, .s, .sw, .w]
        for (h, kind) in zip(selectionHandles(rect), handles) {
            if hypot(pt.x - h.x, pt.y - h.y) <= 10 {
                return kind
            }
        }
        return nil
    }

    private func handlePoint(for mode: OverlayDragMode, in rect: CGRect) -> CGPoint? {
        switch mode {
        case .resizeNW: return CGPoint(x: rect.minX, y: rect.minY)
        case .resizeN:  return CGPoint(x: rect.midX, y: rect.minY)
        case .resizeNE: return CGPoint(x: rect.maxX, y: rect.minY)
        case .resizeE:  return CGPoint(x: rect.maxX, y: rect.midY)
        case .resizeSE: return CGPoint(x: rect.maxX, y: rect.maxY)
        case .resizeS:  return CGPoint(x: rect.midX, y: rect.maxY)
        case .resizeSW: return CGPoint(x: rect.minX, y: rect.maxY)
        case .resizeW:  return CGPoint(x: rect.minX, y: rect.midY)
        default: return nil
        }
    }

    private func handlePoint(for handle: AnnotationHandle, in rect: CGRect) -> CGPoint {
        switch handle {
        case .nw: return CGPoint(x: rect.minX, y: rect.minY)
        case .n:  return CGPoint(x: rect.midX, y: rect.minY)
        case .ne: return CGPoint(x: rect.maxX, y: rect.minY)
        case .e:  return CGPoint(x: rect.maxX, y: rect.midY)
        case .se: return CGPoint(x: rect.maxX, y: rect.maxY)
        case .s:  return CGPoint(x: rect.midX, y: rect.maxY)
        case .sw: return CGPoint(x: rect.minX, y: rect.maxY)
        case .w:  return CGPoint(x: rect.minX, y: rect.midY)
        }
    }

    private func cursorForResize(nwse: Bool) -> NSCursor {
        nwse ? CaptureCanvasView.diagonalNWSECursor : CaptureCanvasView.diagonalNESWCursor
    }

    private static let diagonalNWSECursor: NSCursor = makeDiagonalResizeCursor(nwse: true)
    private static let diagonalNESWCursor: NSCursor = makeDiagonalResizeCursor(nwse: false)

    private static func makeDiagonalResizeCursor(nwse: Bool) -> NSCursor {
        let selName = nwse ? "_windowResizeNorthWestSouthEastCursor" : "_windowResizeNorthEastSouthWestCursor"
        let selector = NSSelectorFromString(selName)
        if NSCursor.responds(to: selector),
           let unmanaged = NSCursor.perform(selector),
           let cursor = unmanaged.takeUnretainedValue() as? NSCursor {
            return cursor
        }
        // Fallback: crisp vector double-headed diagonal arrow cursor
        let size = NSSize(width: 22, height: 22)
        let img = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return true }
            ctx.translateBy(x: 11, y: 11)
            ctx.rotate(by: nwse ? -.pi / 4 : .pi / 4)

            let arrowPath = CGMutablePath()
            arrowPath.move(to: CGPoint(x: -8, y: 0))
            arrowPath.addLine(to: CGPoint(x: -3.5, y: 4))
            arrowPath.addLine(to: CGPoint(x: -3.5, y: 1.5))
            arrowPath.addLine(to: CGPoint(x: 3.5, y: 1.5))
            arrowPath.addLine(to: CGPoint(x: 3.5, y: 4))
            arrowPath.addLine(to: CGPoint(x: 8, y: 0))
            arrowPath.addLine(to: CGPoint(x: 3.5, y: -4))
            arrowPath.addLine(to: CGPoint(x: 3.5, y: -1.5))
            arrowPath.addLine(to: CGPoint(x: -3.5, y: -1.5))
            arrowPath.addLine(to: CGPoint(x: -3.5, y: -4))
            arrowPath.closeSubpath()

            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(2.4)
            ctx.setLineJoin(.round)
            ctx.addPath(arrowPath)
            ctx.strokePath()

            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(arrowPath)
            ctx.fillPath()
            return true
        }
        return NSCursor(image: img, hotSpot: NSPoint(x: 11, y: 11))
    }

    private func hitTestEditableAnnotation(at pt: CGPoint, activeTool: AnnotationToolKind) -> OverlayDragMode? {
        let isSelect = (activeTool == .select)
        for idx in annotations.indices.reversed() {
            let item = annotations[idx]
            if !isSelect && item.toolKind != activeTool {
                continue
            }
            if case let (p0, p1)? = item.endpoints {
                if hypot(pt.x - p0.x, pt.y - p0.y) <= 11 {
                    return .draggingArrowStart(idx)
                }
                if hypot(pt.x - p1.x, pt.y - p1.y) <= 11 {
                    return .draggingArrowEnd(idx)
                }
            }
            if item.hitTest(at: pt, preferInterior: isSelect, scale: fixedSizeScale) {
                return .movingAnnotation(idx)
            }
        }
        return nil
    }

    private func updateCursor(at pt: CGPoint) {
        hoveredResizeHandlePoint = nil

        switch dragMode {
        case .movingAnnotation, .movingSelection:
            NSCursor.closedHand.set()
            return
        case .draggingArrowStart, .draggingArrowEnd:
            NSCursor.pointingHand.set()
            return
        case .resizingAnnotation(_, .n), .resizingAnnotation(_, .s), .resizeN, .resizeS:
            NSCursor.resizeUpDown.set()
            return
        case .resizingAnnotation(_, .e), .resizingAnnotation(_, .w), .resizeE, .resizeW:
            NSCursor.resizeLeftRight.set()
            return
        case .resizingAnnotation(_, .nw), .resizingAnnotation(_, .se), .resizeNW, .resizeSE:
            cursorForResize(nwse: true).set()
            return
        case .resizingAnnotation(_, .ne), .resizingAnnotation(_, .sw), .resizeNE, .resizeSW:
            cursorForResize(nwse: false).set()
            return
        case .drawingAnnotation, .creatingSelection:
            NSCursor.crosshair.set()
            return
        case .none:
            break
        }

        // The size label above the selection can be clicked.
        if !editOnlyMode, let sel = selection, dimensionBadgeRect(for: sel).contains(pt) {
            NSCursor.pointingHand.set()
            return
        }

        // Show hand cursor over draggable primary toolbar, closed-hand while dragging, arrow on sub-panel
        if let host = toolbarHost, !host.isHidden, host.frame.contains(pt) {
            if isToolbarDragging || toolbarState.isDraggingToolbar {
                NSCursor.closedHand.set()
            } else if isInPrimaryToolbarDragArea(pt) {
                NSCursor.openHand.set()
            } else if isOverToolbarTextField(pt) {
                NSCursor.iBeam.set()
            } else {
                NSCursor.arrow.set()
            }
            return
        }

        guard let sel = selection else {
            NSCursor.crosshair.set()
            return
        }

        // Hovering handles of selected annotation
        if let idx = selectedAnnotationIndex, annotations.indices.contains(idx) {
            if case let (p0, p1)? = annotations[idx].endpoints {
                if hypot(pt.x - p0.x, pt.y - p0.y) <= 11 || hypot(pt.x - p1.x, pt.y - p1.y) <= 11 {
                    NSCursor.pointingHand.set()
                    return
                }
            } else if annotations[idx].hasResizeHandles {
                let box = annotations[idx].boundingBox
                if let h = hitTestAnnotationHandles(rect: box, pt: pt) {
                    hoveredResizeHandlePoint = handlePoint(for: h, in: box)
                    switch h {
                    case .n, .s: NSCursor.resizeUpDown.set()
                    case .e, .w: NSCursor.resizeLeftRight.set()
                    case .nw, .se: cursorForResize(nwse: true).set()
                    case .ne, .sw: cursorForResize(nwse: false).set()
                    }
                    return
                }
            }
        }

        if let hit = hitTestEditableAnnotation(at: pt, activeTool: toolbarState.activeTool) {
            switch hit {
            case .draggingArrowStart, .draggingArrowEnd:
                NSCursor.pointingHand.set()
            case .movingAnnotation:
                NSCursor.openHand.set()
            default:
                NSCursor.arrow.set()
            }
            return
        }

        if !editOnlyMode, let selHandle = hitTestHandles(sel: sel, pt: pt) {
            hoveredResizeHandlePoint = handlePoint(for: selHandle, in: sel)
            switch selHandle {
            case .resizeN, .resizeS: NSCursor.resizeUpDown.set()
            case .resizeE, .resizeW: NSCursor.resizeLeftRight.set()
            case .resizeNW, .resizeSE: cursorForResize(nwse: true).set()
            case .resizeNE, .resizeSW: cursorForResize(nwse: false).set()
            default: NSCursor.crosshair.set()
            }
            return
        }

        if sel.contains(pt) {
            switch toolbarState.activeTool {
            case .select:
                if editOnlyMode {
                    NSCursor.arrow.set()
                } else {
                    NSCursor.openHand.set()
                }
            case .text: NSCursor.iBeam.set()
            default: NSCursor.crosshair.set()
            }
        } else {
            NSCursor.arrow.set()
        }
    }

    private func samplePixel(at pos: CGPoint) -> (Int, Int, (UInt8, UInt8, UInt8)) {
        let (px, py) = CaptureGeometry(image: capture.image, logicalSize: bounds.size).clampedPixel(for: pos)
        if let color = sampleBitmap.colorAt(x: px, y: py)?.usingColorSpace(.sRGB) {
            let r = UInt8((color.redComponent * 255).rounded().clamped(to: 0...255))
            let g = UInt8((color.greenComponent * 255).rounded().clamped(to: 0...255))
            let b = UInt8((color.blueComponent * 255).rounded().clamped(to: 0...255))
            return (px, py, (r, g, b))
        }
        return (px, py, (0, 0, 0))
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
