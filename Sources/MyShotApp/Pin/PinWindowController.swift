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
    /// Saves the composited image (and its pixels per point) to the configured folder; when nil,
    /// Save asks where to save.
    var onSaveImage: ((CGImage, CGFloat) -> Void)?
    /// Called after the composited image was copied, to confirm it on screen.
    /// Told whether the copy worked.
    var onCopied: ((Bool) -> Void)?
    /// Right-click actions handled by the app; each menu item shows only when its handler is set.
    var onRecognizeText: ((CGImage) -> Void)?
    /// Opens the pin's image and annotations in the full editor (image, annotations, pixels per point).
    var onEditInEditor: ((CGImage, [AnnotationItem], CGFloat) -> Void)?
    var onCloseAll: (() -> Void)?
    /// Double-clicking the pin closes it (*Preferences → Pin*); Esc always does.
    var doubleClickCloses: Bool = true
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
    /// Receives the system color panel's changes after "Custom Color…" in the options row.
    private let colorPanelTarget = ColorPanelTarget()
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

    /// Select tool: the annotation picked, and the move in progress.
    private var selectedIndex: Int?
    private var moveOriginal: AnnotationItem?
    private var moveSnapshot: [AnnotationItem]?
    private var didMoveSelection = false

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
        colorPanelTarget.onChange = { [weak state] color in
            state?.selectedColor = color
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Mode Toggles & Annotation Actions

    func toggleAnnotateMode() {
        commitActiveTextField()
        state.isAnnotating.toggle()
        if !state.isAnnotating {
            dismissColorPanel()
        }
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
            state.savedOpacityBeforeCompare = state.windowOpacity
            state.isCompareMode = true
            state.windowOpacity = 0.50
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
        state.windowOpacity = restored
        window?.alphaValue = CGFloat(restored)
        onSyncAccessoryBar()
        needsDisplay = true
    }

    func toggleClickThrough() {
        state.isClickThrough.toggle()
        if state.isClickThrough {
            commitActiveTextField()
            state.isAnnotating = false
            dismissColorPanel()
        }
        window?.ignoresMouseEvents = state.isClickThrough
        onSyncAccessoryBar()
        needsDisplay = true
    }

    /// Opens the system color panel above the pin for a color outside the palette.
    func showColorPanel() {
        colorPanelTarget.present(
            color: state.selectedColor,
            level: NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        )
    }

    func dismissColorPanel() {
        colorPanelTarget.dismiss()
    }

    func togglePixelGrid() {
        state.showPixelGrid.toggle()
        needsDisplay = true
    }

    func performUndo() {
        guard let prev = undoSnapshots.popLast() else { return }
        selectedIndex = nil
        redoSnapshots.append(annotations)
        annotations = prev
        syncUndoState()
        needsDisplay = true
    }

    func performRedo() {
        guard let next = redoSnapshots.popLast() else { return }
        selectedIndex = nil
        undoSnapshots.append(annotations)
        annotations = next
        syncUndoState()
        needsDisplay = true
    }

    func clearAnnotations() {
        guard !annotations.isEmpty else { return }
        pushUndoSnapshot()
        selectedIndex = nil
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
            } else if state.activeTool == .select {
                NSCursor.arrow.set()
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

    /// The style chosen in the options row, as the capture toolbar builds it.
    private func currentStyle() -> FfiAnnotationStyle {
        state.annotationStyle
    }

    private func currentMosaic(in rect: FfiRect) -> AnnotationItem {
        .mosaic(rect: rect, block_size: state.mosaicBlockSize, mode: state.mosaicMode, opacity: state.mosaicOpacity)
    }

    // MARK: - Inline Text Annotation

    private func beginTextAnnotation(at logicalPt: CGPoint, viewPt: CGPoint) {
        commitActiveTextField()
        // Typed at the size and weight the text will be drawn with.
        let fontSize = max(12, CGFloat(state.fontSize) * zoomRatio)
        let tfWidth = min(max(180, fontSize * 8), max(72, bounds.width - 8))
        let tfHeight = max(28, (fontSize * 1.3).rounded(.up) + 6)
        let tfX = max(4, min(viewPt.x, bounds.width - tfWidth - 4))
        let tfY = max(4, min(viewPt.y - 12, bounds.height - tfHeight - 4))
        let tf = NSTextField(frame: NSRect(x: tfX, y: tfY, width: tfWidth, height: tfHeight))
        tf.font = ImageExportEngine.annotationFont(size: fontSize, style: currentStyle())
        tf.textColor = state.selectedColor.nsColor
        tf.backgroundColor = NSColor(white: 0.08, alpha: 0.80)
        tf.drawsBackground = true
        tf.isBordered = true
        tf.focusRingType = .none
        tf.placeholderString = L10n.t("输入文字，回车确认", "Type text, press Enter")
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
            drawSpotlights(ctx: ctx, zoom: z)
            for item in annotations {
                drawAnnotation(ctx: ctx, item: item, zoom: z)
            }
            if isDrawing {
                drawDraftAnnotation(ctx: ctx, zoom: z)
            }
            ctx.restoreGState()
        }
        if state.isAnnotating, state.activeTool == .select,
           let idx = selectedIndex, annotations.indices.contains(idx) {
            let box = annotations[idx].boundingBox
            let viewBox = CGRect(x: box.minX * z, y: box.minY * z, width: box.width * z, height: box.height * z)
                .insetBy(dx: -4, dy: -4)
            ctx.saveGState()
            ctx.setStrokeColor(NSColor.controlAccentColor.cgColor)
            ctx.setLineWidth(1.2)
            ctx.setLineDash(phase: 0, lengths: [4, 3])
            ctx.stroke(viewBox)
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
        case let .rect(r, style, cornerRadius):
            // As `ImageExportEngine` draws it: the corner held to half the shorter side.
            ImageExportEngine.drawShape(
                ctx: ctx,
                path: ImageExportEngine.roundedRectPath(toViewRect(r), cornerRadius: CGFloat(cornerRadius) * z),
                style: style,
                lineWidth: max(1.0, CGFloat(style.stroke_width) * z)
            )
        case let .ellipse(r, style):
            ImageExportEngine.drawShape(
                ctx: ctx,
                path: CGPath(ellipseIn: toViewRect(r), transform: nil),
                style: style,
                lineWidth: max(1.0, CGFloat(style.stroke_width) * z)
            )
        case let .line(start, end, style):
            ImageExportEngine.drawStraightLine(
                ctx: ctx,
                start: toViewPt(start),
                end: toViewPt(end),
                strokeWidth: max(1.0, CGFloat(style.stroke_width) * z),
                color: style.color.nsColor(opacity: style.opacity)
            )
        case let .ruler(start, end, style, pxPerPt):
            ImageExportEngine.drawRuler(
                ctx: ctx,
                start: toViewPt(start),
                end: toViewPt(end),
                strokeWidth: max(1.0, CGFloat(style.stroke_width) * z),
                color: style.color.nsColor(opacity: style.opacity),
                label: ImageExportEngine.rulerLabel(start: start, end: end, pxPerPt: pxPerPt),
                scale: max(0.5, z)
            )
        case .spotlight:
            break  // Drawn once for all spotlights, under the other annotations.
        case let .magnifier(r, zoom, style):
            let lens = toViewRect(r)
            ImageExportEngine.drawMagnifier(
                ctx: ctx,
                lens: lens,
                source: cgImage,
                sourceRectPx: viewRectToImagePixels(lens),
                covers: annotations.compactMap { mosaicCover(for: $0, zoom: z) },
                zoom: CGFloat(zoom),
                borderColor: style.color.nsColor(opacity: style.opacity),
                borderWidth: max(1.0, CGFloat(style.stroke_width) * z)
            )
        case let .stamp(pos, symbol, size):
            ImageExportEngine.drawStamp(ctx: ctx, center: toViewPt(pos), symbol: symbol, size: CGFloat(size) * z)
        case let .arrow(start, end, style):
            ImageExportEngine.drawTaperedArrow(
                ctx: ctx,
                start: toViewPt(start),
                end: toViewPt(end),
                strokeWidth: max(1.0, CGFloat(style.stroke_width) * z),
                color: style.color.nsColor(opacity: style.opacity),
                curved: style.curved_arrow,
                scale: z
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
        case let .mosaic(r, _, _, _):
            guard let cover = mosaicCover(for: item, zoom: z) else { return }
            ImageExportEngine.drawMosaicCover(cover, in: toViewRect(r), ctx: ctx)
        case let .highlight(r, color):
            ctx.setFillColor(color.nsColor.withAlphaComponent(0.37).cgColor)
            ctx.fill(toViewRect(r))
        case let .text(pos, content, style):
            ImageExportEngine.drawStyledText(ctx: ctx, at: toViewPt(pos), content: content, style: style, scale: z)
        case let .counter(pos, number, style):
            // Same proportions as the exported image: a 12 pt radius disc with a 13 pt number.
            let c = toViewPt(pos)
            let radius = 12 * z
            ctx.setFillColor(style.color.nsColor(opacity: style.opacity).cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            let numStr = "\(number)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: max(6, 13 * z), weight: .bold),
                .foregroundColor: ImageExportEngine.contrastingColor(for: style.color)
            ]
            let sz = numStr.size(withAttributes: attrs)
            numStr.draw(at: CGPoint(x: c.x - sz.width * 0.5, y: c.y - sz.height * 0.5), withAttributes: attrs)
        }
    }

    /// How a mosaic covers the pin's image, on the pin and inside magnifiers; nil for anything
    /// else, or one too small to draw.
    private func mosaicCover(for item: AnnotationItem, zoom z: CGFloat) -> ImageExportEngine.MosaicCover? {
        guard case let .mosaic(r, blockSize, mode, opacity) = item else { return nil }
        let viewRect = CGRect(
            x: CGFloat(min(r.min.x, r.max.x)) * z,
            y: CGFloat(min(r.min.y, r.max.y)) * z,
            width: CGFloat(abs(r.max.x - r.min.x)) * z,
            height: CGFloat(abs(r.max.y - r.min.y)) * z
        )
        let cropPx = viewRectToImagePixels(viewRect)
            .intersection(CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        guard !cropPx.isNull, cropPx.width >= 2, cropPx.height >= 2 else { return nil }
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
        } else {
            patch = ImageExportEngine.renderMosaicPatch(
                source: cgImage,
                cropRectPx: cropPx,
                blockSize: blockSize,
                mode: mode,
                scale: 1.0 / baseScale
            )
            if let patch {
                if mosaicPatchCache.count > 64 {
                    mosaicPatchCache.removeAll()
                }
                mosaicPatchCache[cacheKey] = patch
            }
        }
        return ImageExportEngine.MosaicCover(rectPx: cropPx.integral, patch: patch, opacity: CGFloat(opacity))
    }

    /// The pin's pixels under `viewRect`, a rectangle in this view's coordinates.
    private func viewRectToImagePixels(_ viewRect: CGRect) -> CGRect {
        let sx = CGFloat(cgImage.width) / max(1, bounds.width)
        let sy = CGFloat(cgImage.height) / max(1, bounds.height)
        return CGRect(x: viewRect.minX * sx, y: viewRect.minY * sy, width: viewRect.width * sx, height: viewRect.height * sy)
    }

    /// Dims the pin around every spotlight, the one being drawn included.
    private func drawSpotlights(ctx: CGContext, zoom z: CGFloat) {
        var items = annotations
        if isDrawing, state.activeTool == .spotlight {
            items.append(.spotlight(rect: draftRect, dim: state.spotlightDim))
        }
        guard let layer = AnnotationItem.spotlightLayer(in: items) else { return }
        ImageExportEngine.drawSpotlightDim(
            ctx: ctx,
            area: bounds,
            clearRects: layer.rects.map { r in
                CGRect(
                    x: CGFloat(min(r.min.x, r.max.x)) * z,
                    y: CGFloat(min(r.min.y, r.max.y)) * z,
                    width: CGFloat(abs(r.max.x - r.min.x)) * z,
                    height: CGFloat(abs(r.max.y - r.min.y)) * z
                )
            },
            dim: layer.dim,
            cornerRadius: ImageExportEngine.spotlightCornerRadius * z
        )
    }

    /// The box being dragged out, square for a magnifier (which is always round).
    private var draftRect: FfiRect {
        guard state.activeTool == .magnifier else { return ffiRectFrom(dragStartLogical, dragCurrentLogical) }
        let dx = dragCurrentLogical.x - dragStartLogical.x
        let dy = dragCurrentLogical.y - dragStartLogical.y
        let side = max(abs(dx), abs(dy))
        let end = CGPoint(x: dragStartLogical.x + (dx < 0 ? -side : side), y: dragStartLogical.y + (dy < 0 ? -side : side))
        return ffiRectFrom(dragStartLogical, end)
    }

    /// Pixels of the pin's image per unit of its annotation coordinates, for rulers.
    private var rulerScale: Float {
        Float(1 / max(0.0001, baseScale))
    }

    private func drawDraftAnnotation(ctx: CGContext, zoom z: CGFloat) {
        let style = currentStyle()
        let r = ffiRectFrom(dragStartLogical, dragCurrentLogical)
        switch state.activeTool {
        case .rect:
            drawAnnotation(ctx: ctx, item: .rect(rect: r, style: style, corner_radius: state.rectCornerRadius), zoom: z)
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
            drawAnnotation(ctx: ctx, item: currentMosaic(in: r), zoom: z)
        case .highlight:
            drawAnnotation(ctx: ctx, item: .highlight(rect: r, color: style.color), zoom: z)
        case .line:
            drawAnnotation(ctx: ctx, item: .line(start: draftStart, end: draftEnd, style: style), zoom: z)
        case .ruler:
            drawAnnotation(ctx: ctx, item: .ruler(start: draftStart, end: draftEnd, style: style, px_per_pt: rulerScale), zoom: z)
        case .magnifier:
            drawAnnotation(ctx: ctx, item: .magnifier(rect: draftRect, zoom: state.magnifierZoom, style: style), zoom: z)
        default:
            break
        }
    }

    private var draftStart: FfiPoint {
        FfiPoint(x: Float(dragStartLogical.x), y: Float(dragStartLogical.y))
    }

    private var draftEnd: FfiPoint {
        FfiPoint(x: Float(dragCurrentLogical.x), y: Float(dragCurrentLogical.y))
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
            if state.activeTool == .select {
                beginSelectionMove(at: logical)
                // Nothing under the pointer: the pin moves, as it does outside annotate mode.
                if selectedIndex == nil {
                    window?.performDrag(with: event)
                }
                return
            }
            selectedIndex = nil
            if state.activeTool == .text {
                beginTextAnnotation(at: logical, viewPt: pt)
                return
            }
            if state.activeTool == .counter {
                placeCounter(at: logical)
                return
            }
            if state.activeTool == .stamp {
                pushUndoSnapshot()
                annotations.append(.stamp(
                    position: FfiPoint(x: Float(logical.x), y: Float(logical.y)),
                    symbol: state.stampSymbol,
                    size: state.stampSize
                ))
                syncUndoState()
                needsDisplay = true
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

        if event.clickCount == 2 && doubleClickCloses {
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
        if state.isAnnotating, let idx = selectedIndex, let original = moveOriginal, annotations.indices.contains(idx) {
            let logical = viewToLogical(convert(event.locationInWindow, from: nil))
            annotations[idx] = original.translated(dx: logical.x - dragStartLogical.x, dy: logical.y - dragStartLogical.y)
            didMoveSelection = true
            needsDisplay = true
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
        if moveOriginal != nil {
            if didMoveSelection, let snapshot = moveSnapshot {
                undoSnapshots.append(snapshot)
                if undoSnapshots.count > 50 { undoSnapshots.removeFirst() }
                redoSnapshots.removeAll()
                syncUndoState()
            }
            moveOriginal = nil
            moveSnapshot = nil
            didMoveSelection = false
            return
        }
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
            newItem = .rect(rect: r, style: style, corner_radius: state.rectCornerRadius)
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
            newItem = currentMosaic(in: r)
        case .highlight where w >= 2 && h >= 2:
            newItem = .highlight(rect: r, color: style.color)
        case .line where hypot(w, h) >= 3:
            newItem = .line(start: draftStart, end: draftEnd, style: style)
        case .ruler where hypot(w, h) >= 3:
            newItem = .ruler(start: draftStart, end: draftEnd, style: style, px_per_pt: rulerScale)
        case .spotlight where w >= 8 && h >= 8:
            newItem = .spotlight(rect: r, dim: state.spotlightDim)
        case .magnifier where w >= 12 || h >= 12:
            newItem = .magnifier(rect: draftRect, zoom: state.magnifierZoom, style: style)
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

    /// Picks the topmost annotation under the pointer and starts moving it.
    private func beginSelectionMove(at logical: CGPoint) {
        selectedIndex = annotations.indices.reversed().first { annotations[$0].hitTest(at: logical, preferInterior: true) }
        if let idx = selectedIndex {
            moveOriginal = annotations[idx]
            moveSnapshot = annotations
            didMoveSelection = false
            dragStartLogical = logical
        }
        needsDisplay = true
    }

    private func placeCounter(at logical: CGPoint) {
        let used = annotations.compactMap { item -> UInt32? in
            if case let .counter(_, number, _) = item { return number }
            return nil
        }
        pushUndoSnapshot()
        annotations.append(.counter(
            position: FfiPoint(x: Float(logical.x), y: Float(logical.y)),
            number: (used.max() ?? 0) + 1,
            style: currentStyle()
        ))
        syncUndoState()
        needsDisplay = true
    }

    private func deleteSelectedAnnotation() {
        guard let idx = selectedIndex, annotations.indices.contains(idx) else { return }
        pushUndoSnapshot()
        annotations.remove(at: idx)
        selectedIndex = nil
        syncUndoState()
        needsDisplay = true
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()

        /// Adds an item whose shortcut shows on the right, the way macOS menus show keys, instead
        /// of being written into the title.
        @discardableResult
        func addItem(_ title: String, _ action: Selector, key: String = "", modifiers: NSEvent.ModifierFlags = []) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            item.target = self
            menu.addItem(item)
            return item
        }

        // While annotating, A picks the arrow tool, so leaving is shown with no key (Esc does it).
        addItem(
            state.isAnnotating ? L10n.t("退出标注", "Exit Annotation Mode") : L10n.t("标注", "Annotate"),
            #selector(menuToggleAnnotate),
            key: state.isAnnotating ? "" : "a"
        )
        addItem(
            state.isCompareMode ? L10n.t("退出对比", "Exit Compare") : L10n.t("对比：半透明叠加", "Compare: Translucent Overlay"),
            #selector(menuToggleCompare),
            key: "c"
        )

        menu.addItem(.separator())

        addItem(L10n.t("恢复原始大小", "Actual Size"), #selector(resetSize))
        addItem(L10n.t("复制图片（含标注）", "Copy Image (with Annotations)"), #selector(copyImage), key: "c", modifiers: .command)
        addItem(L10n.t("保存图片（含标注）", "Save Image (with Annotations)"), #selector(saveImage), key: "s", modifiers: .command)
        addItem(L10n.t("另存为…", "Save As…"), #selector(saveImageAs))

        if onRecognizeText != nil || onEditInEditor != nil {
            menu.addItem(.separator())
        }
        if onRecognizeText != nil {
            let ocrItem = NSMenuItem(title: L10n.t("识别文字", "Recognize Text"), action: #selector(menuRecognizeText), keyEquivalent: "")
            ocrItem.target = self
            menu.addItem(ocrItem)
        }
        if onEditInEditor != nil {
            let editItem = NSMenuItem(title: L10n.t("在编辑器中打开…", "Open in Editor…"), action: #selector(menuEditInEditor), keyEquivalent: "")
            editItem.target = self
            menu.addItem(editItem)
        }

        menu.addItem(.separator())

        let closeItem = addItem(L10n.t("关闭贴图", "Close Pin"), #selector(closePin), key: "\u{1b}")
        if doubleClickCloses {
            closeItem.toolTip = L10n.t("也可以双击贴图关闭", "Double-clicking the pin also closes it")
        }

        if onCloseAll != nil {
            let closeAllItem = NSMenuItem(title: L10n.t("关闭全部贴图", "Close All Pins"), action: #selector(menuCloseAll), keyEquivalent: "")
            closeAllItem.target = self
            menu.addItem(closeAllItem)
        }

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
            if state.isAnnotating, state.activeTool == .select, selectedIndex != nil {
                selectedIndex = nil
                needsDisplay = true
            } else if state.isAnnotating {
                toggleAnnotateMode()
            } else if state.isCompareMode {
                exitCompareMode()
            } else {
                onClose()
            }
            return true
        }

        if state.isAnnotating, state.activeTool == .select, selectedIndex != nil,
           event.keyCode == 51 || event.keyCode == 117 {
            deleteSelectedAnnotation()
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

        if mods.isDisjoint(with: [.command, .option, .control]),
           let action = PinKeyAction.forKey(chars, isAnnotating: state.isAnnotating, isCompareMode: state.isCompareMode) {
            switch action {
            case let .selectTool(tool): selectTool(tool)
            case .toggleAnnotate: toggleAnnotateMode()
            case .toggleCompare: toggleCompareMode()
            case .togglePixelGrid: togglePixelGrid()
            }
            return true
        }

        return false
    }

    /// Picks a tool from the keyboard, as the capture toolbar's tool keys do.
    private func selectTool(_ tool: AnnotationToolKind) {
        guard state.activeTool != tool else { return }
        state.activeTool = tool
        if tool != .select, selectedIndex != nil {
            selectedIndex = nil
            needsDisplay = true
        }
    }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.scrollingDeltaY
        guard abs(dy) > 0.2 else { return }

        if event.modifierFlags.contains(.command) {
            let next = max(0.15, min(1.0, state.windowOpacity + Double(dy) * 0.004))
            state.windowOpacity = next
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

    /// The pin's image with its annotations; nil when it could not be made (out of memory, say).
    /// The image without them must not stand in for it: a mosaic would be missing.
    func renderCompositedImage() -> CGImage? {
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
        )
    }

    /// Later, so that a drag that is just beginning can end first.
    private func warnImageNotCreated() {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.t("无法生成图片", "Couldn’t Create the Image")
            alert.informativeText = L10n.t(
                "贴图还在，可以关闭一些应用后再试。",
                "The pin is still open. Quit some apps and try again."
            )
            alert.runModal()
        }
    }

    @objc private func menuToggleAnnotate() { toggleAnnotateMode() }

    /// Text is read from the pin's own image, without annotations, which would only get in the way.
    @objc private func menuRecognizeText() {
        onRecognizeText?(cgImage)
    }

    @objc private func menuEditInEditor() {
        commitActiveTextField()
        onEditInEditor?(cgImage, annotations, 1.0 / baseScale)
    }

    @objc private func menuCloseAll() {
        onCloseAll?()
    }
    @objc private func menuToggleCompare() { toggleCompareMode() }

    @objc private func resetSize() {
        currentScale = baseScale
        state.zoomPercent = 100
        onResize(PinGeometry.size(imageWidth: cgImage.width, imageHeight: cgImage.height, scale: baseScale), false)
    }

    @objc func copyImage() {
        guard let finalImg = renderCompositedImage() else {
            onCopied?(false)
            return
        }
        let copied = ClipboardService.copyImage(finalImg, scaleFactor: 1.0 / baseScale)
        onCopied?(copied)
    }

    /// Saves like any other capture: configured folder, format and file name, no dialog.
    @objc func saveImage() {
        guard let onSaveImage else {
            saveImageAs()
            return
        }
        guard let finalImg = renderCompositedImage() else {
            warnImageNotCreated()
            return
        }
        onSaveImage(finalImg, 1.0 / baseScale)
    }

    @objc func saveImageAs() {
        guard let finalImg = renderCompositedImage() else {
            warnImageNotCreated()
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        savePanel.nameFieldStringValue = "myShot_Pin_\(formatter.string(from: Date())).png"
        savePanel.level = .floating
        guard savePanel.runModal() == .OK, let url = savePanel.url else { return }
        let saved = ClipboardService.writeImage(finalImg, to: url, format: .Png, lossyQuality: 1, scaleFactor: 1.0 / baseScale)
        if !saved {
            // The pin is still open, so the user can pick another place and try again.
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.t("无法保存到「\(url.lastPathComponent)」", "Couldn’t save “\(url.lastPathComponent)”")
            alert.informativeText = L10n.t(
                "请检查该位置是否可写，或换一个位置再试。",
                "Check that the location can be written to, or choose another one."
            )
            alert.runModal()
        }
    }

    @objc private func closePin() {
        onClose()
    }

    // MARK: - Dragging the image out

    /// Writes the pin (with its annotations) to a temporary PNG and drags that file, which every app accepts.
    private func beginImageDrag(with event: NSEvent) {
        guard let image = renderCompositedImage() else {
            warnImageNotCreated()
            return
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("myShot-drag", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = dir.appendingPathComponent("myShot_Pin_\(formatter.string(from: Date())).png")
        guard ClipboardService.writeImage(image, to: url, format: .Png, lossyQuality: 1, scaleFactor: 1.0 / baseScale) else { return }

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

/// A closed pin, kept so it can be opened again.
struct ClosedPin {
    /// The pin's image with its annotations drawn in.
    let image: CGImage
    let displayID: CGDirectDisplayID?
    /// Where it was, in that display's top-left coordinates.
    let rectTopLeft: CGRect?
    let pixelsPerPoint: CGFloat
}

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
    ///   - annotationDefaults: the color and sizes annotating starts with (*Settings → Annotate*).
    ///   - hiddenTools: the tools left off the annotation bar (*Settings → Annotate → Toolbar*).
    ///   - barAppearance: dark, or the system's light or dark, for the annotation bar.
    ///   - onSave: saves the composited image the way captures are saved; nil asks where to save.
    ///   - onCopied: confirms a copy on screen, or says that it failed.
    init(
        cgImage: CGImage,
        targetDisplayID: CGDirectDisplayID? = nil,
        anchorRectTopLeft: CGRect? = nil,
        pixelsPerPoint: CGFloat? = nil,
        defaultOpacity: Float,
        annotationDefaults: AnnotationDefaults? = nil,
        hiddenTools: Set<AnnotationToolKind> = [],
        barAppearance: FloatingBarAppearance = .dark,
        onSave: ((CGImage, CGFloat) -> Void)? = nil,
        onCopied: ((Bool) -> Void)? = nil,
        onRecognizeText: ((CGImage) -> Void)? = nil,
        onEditInEditor: ((CGImage, [AnnotationItem], CGFloat) -> Void)? = nil,
        onCloseAll: (() -> Void)? = nil,
        doubleClickCloses: Bool = true,
        onClose: @escaping (UUID) -> Void
    ) {
        let screen: NSScreen?
        if let targetID = targetDisplayID {
            screen = NSScreen.screens.first(where: { ScreenCaptureService.displayID(for: $0) == targetID })
                ?? ScreenCaptureService.screenUnderCursor()
        } else {
            screen = ScreenCaptureService.screenUnderCursor()
        }
        // The image's own pixels per point when known (a capture from history), so a Retina
        // capture pinned on a 1× display opens at the size it was taken, not twice that.
        let knownScale = pixelsPerPoint.flatMap { $0.isFinite && $0 >= 1 ? $0 : nil }
        let scale = knownScale ?? screen?.backingScaleFactor ?? 2.0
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

        let state = PinControlState(
            windowOpacity: Double(max(0.2, min(1.0, defaultOpacity))),
            annotationDefaults: annotationDefaults
        )
        state.isCompactWidth = logicalSize.width < 230
        state.hiddenTools = hiddenTools
        self.state = state

        super.init()
        panel.delegate = self
        state.onLayoutChange = { [weak self] in
            self?.syncAccessoryBar()
        }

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
        cView.onRecognizeText = onRecognizeText
        cView.onEditInEditor = onEditInEditor
        cView.onCloseAll = onCloseAll
        cView.doubleClickCloses = doubleClickCloses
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
            onDoneAnnotating: { [weak cView] in cView?.toggleAnnotateMode() },
            onPickCustomColor: { [weak cView] in cView?.showColorPanel() }
        )
        let accHost = NSHostingView(rootView: accView)
        accHost.appearance = barAppearance.nsAppearance
        accPanel.contentView = accHost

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
        contentView.dismissColorPanel()
        accessoryPanel.orderOut(nil)
        panel.orderOut(nil)
    }

    /// What is needed to open this pin again after it closes; nil when its image could not be made.
    func reopenSnapshot() -> ClosedPin? {
        guard let image = contentView.renderCompositedImage() else { return nil }
        let pixelsPerPoint = 1.0 / contentView.baseScale
        let frame = panel.frame
        let center = NSPoint(x: frame.midX, y: frame.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) else {
            return ClosedPin(image: image, displayID: nil, rectTopLeft: nil, pixelsPerPoint: pixelsPerPoint)
        }
        let rect = CGRect(
            x: frame.minX - screen.frame.minX,
            y: screen.frame.maxY - frame.maxY,
            width: frame.width,
            height: frame.height
        )
        return ClosedPin(
            image: image,
            displayID: ScreenCaptureService.displayID(for: screen),
            rectTopLeft: rect,
            pixelsPerPoint: pixelsPerPoint
        )
    }
}
