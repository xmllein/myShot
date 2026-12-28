import AppKit
import CoreGraphics

/// The image being edited again and how it is shown. The result is made from the image itself
/// rather than from the canvas it is shown on, so it keeps every pixel, and its transparency,
/// however small the image is on screen.
struct ReEditedImage {
    let image: CGImage
    /// Pixels per point of the image.
    let scaleFactor: CGFloat
    /// Canvas points per point of the image; 1 when it is shown at full size.
    let shownScale: CGFloat
    /// The result of an earlier capture rather than its original: watermark and frame, if it was
    /// given them, are part of it.
    var isFinished = false

    /// Annotations drawn on the canvas over the image, which fills `rect`, in the image's points.
    func annotationsInImage(_ annotations: [AnnotationItem], shownIn rect: CGRect) -> [AnnotationItem] {
        annotations.map {
            HistoryReEditWindowController.scaledAnnotation(
                $0.translated(dx: -rect.minX, dy: -rect.minY),
                by: 1 / max(0.0001, shownScale)
            )
        }
    }

    /// The image with annotations given in its own points, finished as a new capture would be.
    func render(
        annotations: [AnnotationItem],
        config: AppConfigModel,
        beautify: Bool?,
        watermark: Bool?
    ) -> CGImage? {
        ImageExportEngine.renderExport(
            source: image,
            cropPx: CGRect(x: 0, y: 0, width: image.width, height: image.height),
            annotations: annotations,
            scale: Float(scaleFactor),
            config: config,
            beautifyOverride: beautify,
            watermarkOverride: watermark
        )
    }
}

final class HistoryReEditWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let onClose: (HistoryReEditWindowController) -> Void

    init(
        rawImage: CGImage,
        annotations: [AnnotationItem],
        scaleFactor: CGFloat,
        config: AppConfigModel,
        title: String? = nil,
        isFinished: Bool = false,
        onFinish: @escaping (CaptureOverlayResult) -> Void,
        onClose: @escaping (HistoryReEditWindowController) -> Void
    ) {
        self.onClose = onClose

        let screen = ScreenCaptureService.screenUnderCursor() ?? NSScreen.main ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let sf = max(1.0, scaleFactor)

        let logicalW = CGFloat(rawImage.width) / sf
        let logicalH = CGFloat(rawImage.height) / sf

        let maxCanvasW = max(560, visible.width * 0.84)
        let maxCanvasH = max(420, visible.height * 0.78)
        let fitScale = min(1.0, min(maxCanvasW / max(1, logicalW), maxCanvasH / max(1, logicalH)))

        // Keep the image's aspect ratio: a minimum size here would stretch small or very long
        // captures and pull them away from their annotations.
        let displayW = max(1, logicalW * fitScale)
        let displayH = max(1, logicalH * fitScale)

        let toolbarReserveH: CGFloat = 112
        let padX: CGFloat = 24
        let padTop: CGFloat = 20
        let minImageAreaH: CGFloat = 160
        let imageAreaH = max(minImageAreaH, displayH)
        let winW = max(620, displayW + padX * 2)
        let winH = imageAreaH + padTop + toolbarReserveH

        let originX = visible.midX - winW * 0.5
        let originY = visible.midY - winH * 0.5
        let winRect = NSRect(x: originX, y: originY, width: winW, height: winH)

        let win = NSWindow(
            contentRect: winRect,
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        // An image opened from a file is named by it; a capture from history is edited again.
        win.title = title.map { "\($0) — myShot" } ?? L10n.t("二次编辑标注 — myShot", "Re-Edit Annotations — myShot")
        win.backgroundColor = NSColor(white: 0.11, alpha: 1.0)
        win.isReleasedWhenClosed = false
        self.window = win
        super.init()
        win.delegate = self

        let imgOriginX = ((winW - displayW) * 0.5).rounded()
        let imgOriginY = (padTop + (imageAreaH - displayH) * 0.5).rounded()
        let imgRect = CGRect(x: imgOriginX, y: imgOriginY, width: displayW, height: displayH)

        // Composite the raw image onto a dark canvas sized to the window so CaptureCanvasView works
        // identically. The canvas is rendered densely enough to show the image's own pixels in the
        // loupe and the lens, within a pixel budget for very long captures. The result does not
        // come from it (see `ReEditedImage`).
        let canvasScale = HistoryReEditWindowController.canvasScale(
            imageScale: sf,
            fitScale: fitScale,
            canvasLogicalSize: CGSize(width: winW, height: winH)
        )
        var backdropScale = canvasScale
        var backdrop = HistoryReEditWindowController.makeCanvasBackdrop(
            image: rawImage,
            canvasLogicalSize: CGSize(width: winW, height: winH),
            imageLogicalRect: imgRect,
            scale: canvasScale
        )
        if backdrop == nil, canvasScale > sf {
            // Not enough memory for the dense canvas: edit at the image's own scale instead.
            backdropScale = sf
            backdrop = HistoryReEditWindowController.makeCanvasBackdrop(
                image: rawImage,
                canvasLogicalSize: CGSize(width: winW, height: winH),
                imageLogicalRect: imgRect,
                scale: sf
            )
        }
        if backdrop == nil { backdropScale = sf }
        let backdropCG = backdrop ?? rawImage

        // A second frame around the first is there for the asking in the toolbar, not by default.
        var config = config
        if isFinished { config.beautify_enabled = false }

        let displayID = ScreenCaptureService.displayID(for: screen)
        let syntheticCapture = DisplayCaptureResult(
            displayID: displayID,
            screenFrame: winRect,
            cgBounds: CGRect(origin: .zero, size: winRect.size),
            logicalWidth: winRect.width,
            logicalHeight: winRect.height,
            scaleFactor: backdropScale,
            image: backdropCG
        )

        // Map saved local annotations into the centered image rect
        let mappedAnnotations: [AnnotationItem] = annotations.map { item in
            HistoryReEditWindowController.scaledAnnotation(item, by: fitScale)
                .translated(dx: imgRect.minX, dy: imgRect.minY)
        }

        let canvas = CaptureCanvasView(
            frame: NSRect(origin: .zero, size: winRect.size),
            capture: syntheticCapture,
            windows: [],
            config: config,
            initialSelection: imgRect,
            initialAnnotations: mappedAnnotations,
            ocrMode: false,
            recordMode: false,
            beautifyMode: false,
            editOnlyMode: true,
            onSelectionStarted: { _ in }
        ) { [weak self] result in
            self?.dismissColorPanel()
            self?.window.orderOut(nil)
            onFinish(result)
            if let self { self.onClose(self) }
        }

        canvas.reEditedImage = ReEditedImage(image: rawImage, scaleFactor: sf, shownScale: fitScale, isFinished: isFinished)
        // A ruler measures the saved image's own pixels, not the editing canvas's.
        canvas.rulerPixelsPerPoint = sf / max(0.0001, fitScale)
        win.contentView = canvas
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(canvas)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        dismissColorPanel()
        window.orderOut(nil)
    }

    func bringToFront() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    /// Whether closing this window would lose changes.
    var hasUnsavedEdits: Bool {
        (window.contentView as? CaptureCanvasView)?.hasUnsavedEdits ?? false
    }

    /// Moves the window down and to the right, so it does not hide the ones still open behind it.
    func cascade(by steps: Int) {
        guard steps > 0 else { return }
        let offset = CGFloat(min(steps, 6)) * 26
        window.setFrameOrigin(NSPoint(x: window.frame.minX + offset, y: window.frame.minY - offset))
    }

    /// The red button asks before discarding changes, as Esc and the toolbar's ✕ do.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let canvas = window.contentView as? CaptureCanvasView, canvas.hasUnsavedEdits else { return true }
        return canvas.confirmsDiscard(viaButton: true)
    }

    func windowWillClose(_ notification: Notification) {
        dismissColorPanel()
        onClose(self)
    }

    private func dismissColorPanel() {
        (window.contentView as? CaptureCanvasView)?.dismissColorPanel()
    }

    /// Largest canvas, in pixels, rendered for re-editing (about 160 MB of RGBA).
    static let maxCanvasPixels: CGFloat = 40_000_000

    /// Pixels per point of the editing canvas: enough to keep the image at its own resolution
    /// (`imageScale / fitScale`), never below `imageScale`, and capped by `maxCanvasPixels`.
    static func canvasScale(imageScale: CGFloat, fitScale: CGFloat, canvasLogicalSize: CGSize) -> CGFloat {
        let native = imageScale / max(0.0001, fitScale)
        let area = max(1, canvasLogicalSize.width * canvasLogicalSize.height)
        let budget = (maxCanvasPixels / area).squareRoot()
        return max(imageScale, min(native, budget))
    }

    /// Scales an annotation about the origin, with its line width, corners, and text or stamp size,
    /// so it looks the same on an image shown at another size. Step numbers and mosaic blocks have
    /// no size of their own here: they keep theirs in the image's points, and the canvas shows
    /// them smaller (see `CaptureCanvasView.fixedSizeScale`).
    static func scaledAnnotation(_ item: AnnotationItem, by factor: CGFloat) -> AnnotationItem {
        guard abs(factor - 1.0) > 0.001 else { return item }
        let f = Float(factor)
        func point(_ p: FfiPoint) -> FfiPoint { FfiPoint(x: p.x * f, y: p.y * f) }
        func rect(_ r: FfiRect) -> FfiRect { FfiRect(min: point(r.min), max: point(r.max)) }
        func scaled(_ style: FfiAnnotationStyle) -> FfiAnnotationStyle {
            var result = style
            result.stroke_width *= f
            result.font_size *= f
            return result
        }
        switch item {
        case let .rect(r, style, cornerRadius):
            return .rect(rect: rect(r), style: scaled(style), corner_radius: cornerRadius * f)
        case let .ellipse(r, style):
            return .ellipse(rect: rect(r), style: scaled(style))
        case let .arrow(s, e, style):
            return .arrow(start: point(s), end: point(e), style: scaled(style))
        case let .freehand(points, style):
            return .freehand(points: points.map(point), style: scaled(style))
        case let .mosaic(r, blockSize, mode, opacity):
            return .mosaic(rect: rect(r), block_size: blockSize, mode: mode, opacity: opacity)
        case let .highlight(r, color):
            return .highlight(rect: rect(r), color: color)
        case let .text(p, content, style):
            return .text(position: point(p), content: content, style: scaled(style))
        case let .counter(p, n, style):
            return .counter(position: point(p), number: n, style: style)
        case let .line(s, e, style):
            return .line(start: point(s), end: point(e), style: scaled(style))
        case let .ruler(s, e, style, pxPerPt):
            // Longer coordinates over the same pixels: each unit now covers fewer of them.
            return .ruler(start: point(s), end: point(e), style: scaled(style), px_per_pt: pxPerPt / f)
        case let .spotlight(r, dim):
            return .spotlight(rect: rect(r), dim: dim)
        case let .magnifier(r, zoom, style):
            return .magnifier(rect: rect(r), zoom: zoom, style: scaled(style))
        case let .stamp(p, symbol, size):
            return .stamp(position: point(p), symbol: symbol, size: size * f)
        }
    }

    private static func makeCanvasBackdrop(
        image: CGImage,
        canvasLogicalSize: CGSize,
        imageLogicalRect: CGRect,
        scale: CGFloat
    ) -> CGImage? {
        let w = Int((canvasLogicalSize.width * scale).rounded())
        let h = Int((canvasLogicalSize.height * scale).rounded())
        guard w > 0, h > 0 else { return nil }
        let colorSpace = ImageExportEngine.renderingColorSpace(for: image)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        ctx.setFillColor(NSColor(white: 0.11, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        // Convert top-left logical imageLogicalRect to bottom-left CGContext pixels
        let pxX = imageLogicalRect.minX * scale
        let pxW = imageLogicalRect.width * scale
        let pxH = imageLogicalRect.height * scale
        let pxY = CGFloat(h) - (imageLogicalRect.minY + imageLogicalRect.height) * scale
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: pxX, y: pxY, width: pxW, height: pxH))
        return ctx.makeImage()
    }
}
