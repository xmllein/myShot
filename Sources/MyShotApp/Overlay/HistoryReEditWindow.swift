import AppKit
import CoreGraphics

final class HistoryReEditWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let onClose: () -> Void

    init(
        rawImage: CGImage,
        annotations: [AnnotationItem],
        scaleFactor: CGFloat,
        config: AppConfigModel,
        onFinish: @escaping (CaptureOverlayResult) -> Void,
        onClose: @escaping () -> Void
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

        let displayW = max(240, (logicalW * fitScale).rounded())
        let displayH = max(180, (logicalH * fitScale).rounded())

        let toolbarReserveH: CGFloat = 112
        let padX: CGFloat = 24
        let padTop: CGFloat = 20
        let winW = max(620, displayW + padX * 2)
        let winH = displayH + padTop + toolbarReserveH

        let originX = visible.midX - winW * 0.5
        let originY = visible.midY - winH * 0.5
        let winRect = NSRect(x: originX, y: originY, width: winW, height: winH)

        let win = NSWindow(
            contentRect: winRect,
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("二次编辑标注 — myShot", "Re-Edit Annotations — myShot")
        win.backgroundColor = NSColor(white: 0.11, alpha: 1.0)
        win.isReleasedWhenClosed = false
        self.window = win
        super.init()
        win.delegate = self

        let imgOriginX = ((winW - displayW) * 0.5).rounded()
        let imgRect = CGRect(x: imgOriginX, y: padTop, width: displayW, height: displayH)

        // Composite the raw image onto a dark canvas sized to the window so CaptureCanvasView works identically
        let backdropCG = HistoryReEditWindowController.makeCanvasBackdrop(
            image: rawImage,
            canvasLogicalSize: CGSize(width: winW, height: winH),
            imageLogicalRect: imgRect,
            scale: sf
        ) ?? rawImage

        let displayID = ScreenCaptureService.displayID(for: screen)
        let syntheticCapture = DisplayCaptureResult(
            displayID: displayID,
            screenFrame: winRect,
            cgBounds: CGRect(origin: .zero, size: winRect.size),
            logicalWidth: winRect.width,
            logicalHeight: winRect.height,
            scaleFactor: sf,
            image: backdropCG
        )

        // Map saved local annotations into the centered image rect
        let mappedAnnotations: [AnnotationItem] = annotations.map { item in
            let scaled: AnnotationItem
            if abs(fitScale - 1.0) > 0.001 {
                let srcBox = item.boundingBox
                let dstBox = CGRect(
                    x: srcBox.minX * fitScale,
                    y: srcBox.minY * fitScale,
                    width: srcBox.width * fitScale,
                    height: srcBox.height * fitScale
                )
                if case let .arrow(s, e, style) = item {
                    scaled = .arrow(
                        start: FfiPoint(x: s.x * Float(fitScale), y: s.y * Float(fitScale)),
                        end: FfiPoint(x: e.x * Float(fitScale), y: e.y * Float(fitScale)),
                        style: style
                    )
                } else if case let .counter(p, n, style) = item {
                    scaled = .counter(
                        position: FfiPoint(x: p.x * Float(fitScale), y: p.y * Float(fitScale)),
                        number: n,
                        style: style
                    )
                } else {
                    scaled = item.resized(from: srcBox, to: dstBox)
                }
            } else {
                scaled = item
            }
            return scaled.translated(dx: imgRect.minX, dy: imgRect.minY)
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
            self?.window.orderOut(nil)
            onFinish(result)
            self?.onClose()
        }

        win.contentView = canvas
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(canvas)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window.orderOut(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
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
        let colorSpace = CGColorSpaceCreateDeviceRGB()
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
