import AppKit
import CoreGraphics

final class HistoryReEditWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let onClose: (HistoryReEditWindowController) -> Void

    init(
        rawImage: CGImage,
        annotations: [AnnotationItem],
        scaleFactor: CGFloat,
        config: AppConfigModel,
        title: String? = nil,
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
        // identically. The canvas is rendered densely enough to keep the image's own pixels when it
        // is shown smaller than its size, so re-editing does not lower the resolution, within a
        // pixel budget for very long captures.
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

        // The editor works in display points; hand the result back in the coordinates of the
        // exported image at the original scale factor, so history stays consistent across re-edits.
        let outputAnnotationScale = backdropScale / sf
        let restore: (CaptureExportPayload) -> CaptureExportPayload = { payload in
            CaptureExportPayload(
                image: payload.image,
                rawCroppedImage: payload.rawCroppedImage,
                annotationsLocal: payload.annotationsLocal.map {
                    HistoryReEditWindowController.scaledAnnotation($0, by: outputAnnotationScale)
                },
                selection: payload.selection,
                displayID: payload.displayID,
                scaleFactor: sf,
                sourceAppName: payload.sourceAppName
            )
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
            switch result {
            case let .copy(payload): onFinish(.copy(restore(payload)))
            case let .pin(payload): onFinish(.pin(restore(payload)))
            case let .save(payload): onFinish(.save(restore(payload)))
            case let .saveAs(payload, url): onFinish(.saveAs(restore(payload), url))
            default: onFinish(result)
            }
            if let self { self.onClose(self) }
        }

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

    /// Scales an annotation's geometry about the origin; stroke widths and text sizes are kept.
    static func scaledAnnotation(_ item: AnnotationItem, by factor: CGFloat) -> AnnotationItem {
        guard abs(factor - 1.0) > 0.001 else { return item }
        let f = Float(factor)
        switch item {
        case let .arrow(s, e, style):
            return .arrow(
                start: FfiPoint(x: s.x * f, y: s.y * f),
                end: FfiPoint(x: e.x * f, y: e.y * f),
                style: style
            )
        case let .counter(p, n, style):
            return .counter(position: FfiPoint(x: p.x * f, y: p.y * f), number: n, style: style)
        case let .line(s, e, style):
            return .line(
                start: FfiPoint(x: s.x * f, y: s.y * f),
                end: FfiPoint(x: e.x * f, y: e.y * f),
                style: style
            )
        case let .ruler(s, e, style, pxPerPt):
            // Longer coordinates over the same pixels: each unit now covers fewer of them.
            return .ruler(
                start: FfiPoint(x: s.x * f, y: s.y * f),
                end: FfiPoint(x: e.x * f, y: e.y * f),
                style: style,
                px_per_pt: pxPerPt / f
            )
        case let .stamp(p, symbol, size):
            return .stamp(position: FfiPoint(x: p.x * f, y: p.y * f), symbol: symbol, size: size)
        default:
            let src = item.boundingBox
            let dst = CGRect(
                x: src.minX * factor,
                y: src.minY * factor,
                width: src.width * factor,
                height: src.height * factor
            )
            return item.resized(from: src, to: dst)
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
