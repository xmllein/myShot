import AppKit
import CoreGraphics
import CoreImage
import Foundation

// MARK: - Native Swift Annotation Models

struct FfiPoint: Codable {
    let x: Float
    let y: Float
}

struct FfiRect: Codable {
    let min: FfiPoint
    let max: FfiPoint
}

// In an extension so the struct keeps its memberwise `init(r:g:b:a:)`.
extension FfiRgbaColor {
    /// An opaque sRGB color from any `NSColor` (the color panel, a SwiftUI `ColorPicker`);
    /// nil when it has no RGB form, such as a pattern.
    init?(opaque color: NSColor) {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(1, max(0, v)) * 255).rounded()) }
        self.init(r: byte(rgb.redComponent), g: byte(rgb.greenComponent), b: byte(rgb.blueComponent), a: 255)
    }
}

struct FfiRgbaColor: Codable, Equatable {
    let r: UInt8
    let g: UInt8
    let b: UInt8
    let a: UInt8

    static let red = FfiRgbaColor(r: 244, g: 63, b: 68, a: 255)
    static let orange = FfiRgbaColor(r: 249, g: 115, b: 22, a: 255)
    static let yellow = FfiRgbaColor(r: 250, g: 204, b: 21, a: 255)
    static let green = FfiRgbaColor(r: 34, g: 197, b: 94, a: 255)
    static let cyan = FfiRgbaColor(r: 6, g: 182, b: 212, a: 255)
    static let blue = FfiRgbaColor(r: 59, g: 130, b: 246, a: 255)
    static let purple = FfiRgbaColor(r: 168, g: 85, b: 247, a: 255)
    static let white = FfiRgbaColor(r: 255, g: 255, b: 255, a: 255)
    static let gray = FfiRgbaColor(r: 107, g: 114, b: 128, a: 255)
    static let black = FfiRgbaColor(r: 17, g: 17, b: 17, a: 255)

    /// Annotation palette, in toolbar order (two rows of five).
    static let annotationPalette: [FfiRgbaColor] = [
        .red, .orange, .yellow, .green, .cyan,
        .blue, .purple, .black, .gray, .white
    ]

    /// Short name for tooltips and VoiceOver; nil for colors outside the palette.
    var paletteName: String? {
        switch self {
        case .red: return L10n.t("红色", "Red")
        case .orange: return L10n.t("橙色", "Orange")
        case .yellow: return L10n.t("黄色", "Yellow")
        case .green: return L10n.t("绿色", "Green")
        case .cyan: return L10n.t("青色", "Cyan")
        case .blue: return L10n.t("蓝色", "Blue")
        case .purple: return L10n.t("紫色", "Purple")
        case .black: return L10n.t("黑色", "Black")
        case .gray: return L10n.t("灰色", "Gray")
        case .white: return L10n.t("白色", "White")
        default: return nil
        }
    }

    var nsColor: NSColor {
        NSColor(
            srgbRed: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: CGFloat(a) / 255.0
        )
    }

    func nsColor(opacity: Float) -> NSColor {
        let clamped = CGFloat(max(0.05, min(1.0, opacity)))
        return NSColor(
            srgbRed: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: (CGFloat(a) / 255.0) * clamped
        )
    }
}

/// The typeface of a text annotation: the system font in one of its designs.
enum AnnotationTextFont: String, Codable, CaseIterable, Identifiable {
    case system
    case rounded
    case serif
    case monospaced

    var id: String { rawValue }

    var design: NSFontDescriptor.SystemDesign {
        switch self {
        case .system: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .monospaced: return .monospaced
        }
    }

    var displayName: String {
        switch self {
        case .system: return L10n.t("系统", "System")
        case .rounded: return L10n.t("圆体", "Rounded")
        case .serif: return L10n.t("衬线", "Serif")
        case .monospaced: return L10n.t("等宽", "Mono")
        }
    }
}

struct FfiAnnotationStyle: Codable {
    var color: FfiRgbaColor
    var stroke_width: Float
    var font_size: Float
    var opacity: Float = 1.0
    var curved_arrow: Bool = false
    var text_bold: Bool = false
    var text_background: Bool = false
    /// Rectangles and ellipses: filled with the color instead of outlined.
    var filled: Bool = false
    var text_font: AnnotationTextFont = .system
    /// Text drawn with a contrasting outline, readable over any background.
    var text_outline: Bool = false
}

// In an extension so the struct keeps its memberwise initializer. Every field but the first three
// came later; history entries and settings saved before them must still read, so a missing (or,
// for the font, unknown) value falls back to its default instead of failing the whole file.
extension FfiAnnotationStyle {
    private enum CodingKeys: String, CodingKey {
        case color, stroke_width, font_size, opacity, curved_arrow, text_bold, text_background
        case filled, text_font, text_outline
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = try c.decode(FfiRgbaColor.self, forKey: .color)
        stroke_width = try c.decode(Float.self, forKey: .stroke_width)
        font_size = try c.decode(Float.self, forKey: .font_size)
        opacity = try c.decodeIfPresent(Float.self, forKey: .opacity) ?? 1.0
        curved_arrow = try c.decodeIfPresent(Bool.self, forKey: .curved_arrow) ?? false
        text_bold = try c.decodeIfPresent(Bool.self, forKey: .text_bold) ?? false
        text_background = try c.decodeIfPresent(Bool.self, forKey: .text_background) ?? false
        filled = try c.decodeIfPresent(Bool.self, forKey: .filled) ?? false
        text_font = ((try? c.decodeIfPresent(AnnotationTextFont.self, forKey: .text_font)) ?? nil) ?? .system
        text_outline = try c.decodeIfPresent(Bool.self, forKey: .text_outline) ?? false
    }
}

enum AnnotationToolKind: String, CaseIterable, Identifiable {
    case select
    case rect
    case ellipse
    case arrow
    case line
    case freehand
    case mosaic
    case highlight
    case text
    case counter
    case ruler
    case spotlight
    case magnifier
    case stamp

    var id: String { rawValue }
}

enum MosaicMode: String, Codable, Equatable {
    case pixelate
    case frostedGlass
}

enum AnnotationItem: Codable {
    case rect(rect: FfiRect, style: FfiAnnotationStyle, corner_radius: Float)
    case ellipse(rect: FfiRect, style: FfiAnnotationStyle)
    case arrow(start: FfiPoint, end: FfiPoint, style: FfiAnnotationStyle)
    case freehand(points: [FfiPoint], style: FfiAnnotationStyle)
    case mosaic(rect: FfiRect, block_size: UInt32, mode: MosaicMode = .pixelate, opacity: Float = 1.0)
    case highlight(rect: FfiRect, color: FfiRgbaColor)
    case text(position: FfiPoint, content: String, style: FfiAnnotationStyle)
    case counter(position: FfiPoint, number: UInt32, style: FfiAnnotationStyle)
    /// A straight line with no arrowhead.
    case line(start: FfiPoint, end: FfiPoint, style: FfiAnnotationStyle)
    /// A measuring line labeled with its length in the image's pixels. `px_per_pt` is how many
    /// image pixels one unit of these coordinates covers, so the label stays right however the
    /// coordinates are scaled (see `HistoryReEditWindowController.scaledAnnotation`).
    case ruler(start: FfiPoint, end: FfiPoint, style: FfiAnnotationStyle, px_per_pt: Float)
    /// An area left as it is while everything around it is dimmed by `dim` (0–1). Several
    /// spotlights share one dimmed backdrop.
    case spotlight(rect: FfiRect, dim: Float)
    /// A round lens over `rect` showing what is under its center enlarged `zoom` times, outlined in
    /// the style's color and width.
    case magnifier(rect: FfiRect, zoom: Float, style: FfiAnnotationStyle)
    /// An emoji or symbol centered on `position`, `size` points tall.
    case stamp(position: FfiPoint, symbol: String, size: Float)
}

extension AnnotationItem {
    var isSpotlight: Bool {
        if case .spotlight = self { return true }
        return false
    }

    /// The dimming shared by every spotlight: the strongest one asked for, and the areas left clear.
    static func spotlightLayer(in annotations: [AnnotationItem]) -> (dim: Float, rects: [FfiRect])? {
        var dim: Float = 0
        var rects: [FfiRect] = []
        for item in annotations {
            if case let .spotlight(rect, itemDim) = item {
                dim = max(dim, itemDim)
                rects.append(rect)
            }
        }
        return rects.isEmpty ? nil : (dim, rects)
    }
}

// MARK: - Pure Swift Native Image Export Engine (CoreGraphics + CoreImage)

enum ImageExportEngine {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Color space to render `image` into without converting its colors: the image's own RGB
    /// space (for example Display P3 from the capture) when an 8-bit RGBA bitmap can use it,
    /// otherwise sRGB.
    static func renderingColorSpace(for image: CGImage?) -> CGColorSpace {
        let fallback = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let space = image?.colorSpace, space.model == .rgb, space.supportsOutput else {
            return fallback
        }
        let probe = CGContext(
            data: nil,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        )
        return probe == nil ? fallback : space
    }

    /// Crop `source`, composite all vector annotations (including GPU CoreImage mosaic and crisp
    /// native CoreText), and optionally apply anti-aliased rounded corners and macOS drop shadow.
    /// The drop shadow is for window captures only, as in macOS: an area capture keeps its exact
    /// size instead of gaining a transparent margin.
    /// - Returns: nil when the image could not be made, so that it is not copied or saved without
    ///   what the annotations hide.
    static func renderExport(
        source: CGImage,
        cropPx: CGRect,
        annotations: [AnnotationItem],
        scale: Float,
        config: AppConfigModel,
        beautifyOverride: Bool? = nil,
        watermarkOverride: Bool? = nil,
        isWindowCapture: Bool = false,
        windowMask: CGImage? = nil
    ) -> CGImage? {
        let srcW = CGFloat(source.width)
        let srcH = CGFloat(source.height)
        let clampedCrop = CGRect(
            x: max(0, min(cropPx.origin.x.rounded(), srcW - 1)),
            y: max(0, min(cropPx.origin.y.rounded(), srcH - 1)),
            width: max(1, min(cropPx.width.rounded(), srcW - max(0, cropPx.origin.x.rounded()))),
            height: max(1, min(cropPx.height.rounded(), srcH - max(0, cropPx.origin.y.rounded())))
        )

        guard let cropped = source.cropping(to: clampedCrop) else { return nil }
        let w = cropped.width
        let h = cropped.height
        let s = CGFloat(max(1.0, scale))

        // 1. Render base cropped image + annotations into an RGBA bitmap context (top-left flipped)
        let colorSpace = renderingColorSpace(for: source)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            // Never the plain crop: it would pass for a finished image without its mosaics.
            return nil
        }

        // Draw cropped image right-side up in standard CG coordinates
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Flip to top-left origin so annotation logical coordinates map 1:1
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)

        let ox = clampedCrop.minX
        let oy = clampedCrop.minY
        let toLocal: (FfiPoint) -> CGPoint = { pt in
            CGPoint(x: CGFloat(pt.x) * s - ox, y: CGFloat(pt.y) * s - oy)
        }
        let toLocalRect: (FfiRect) -> CGRect = { r in
            let p0 = toLocal(r.min)
            let p1 = toLocal(r.max)
            return CGRect(x: min(p0.x, p1.x), y: min(p0.y, p1.y), width: abs(p1.x - p0.x), height: abs(p1.y - p0.y))
        }

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx

        // Spotlights dim the capture under every other annotation, so arrows and text pointing at
        // the bright area stay as bright as they were drawn.
        if let layer = AnnotationItem.spotlightLayer(in: annotations) {
            drawSpotlightDim(
                ctx: ctx,
                area: CGRect(x: 0, y: 0, width: w, height: h),
                clearRects: layer.rects.map(toLocalRect),
                dim: layer.dim,
                cornerRadius: spotlightCornerRadius * s
            )
        }

        // Rendered up front: a magnifier shows them too, whichever of the two was drawn first.
        var mosaicCovers: [Int: MosaicCover] = [:]
        for (index, item) in annotations.enumerated() {
            guard case let .mosaic(r, blockSize, mode, opacity) = item else { continue }
            let visible = toLocalRect(r).intersection(CGRect(x: 0, y: 0, width: w, height: h))
            guard !visible.isNull, visible.width >= 2, visible.height >= 2 else { continue }
            // Whole pixels, so the edge does not let half of the original through.
            let rect = visible.integral
            mosaicCovers[index] = MosaicCover(
                rectPx: rect,
                patch: renderMosaicPatch(source: cropped, cropRectPx: rect, blockSize: blockSize, mode: mode, scale: s),
                opacity: CGFloat(opacity)
            )
        }

        for (index, item) in annotations.enumerated() {
            switch item {
            case let .rect(r, style, cornerRadius):
                let rect = toLocalRect(r)
                drawShape(
                    ctx: ctx,
                    path: roundedRectPath(rect, cornerRadius: CGFloat(cornerRadius) * s),
                    style: style,
                    lineWidth: max(1.0, CGFloat(style.stroke_width) * s)
                )

            case let .ellipse(r, style):
                drawShape(
                    ctx: ctx,
                    path: CGPath(ellipseIn: toLocalRect(r), transform: nil),
                    style: style,
                    lineWidth: max(1.0, CGFloat(style.stroke_width) * s)
                )

            case let .line(start, end, style):
                drawStraightLine(
                    ctx: ctx,
                    start: toLocal(start),
                    end: toLocal(end),
                    strokeWidth: max(1.0, CGFloat(style.stroke_width) * s),
                    color: style.color.nsColor(opacity: style.opacity)
                )

            case let .ruler(start, end, style, pxPerPt):
                drawRuler(
                    ctx: ctx,
                    start: toLocal(start),
                    end: toLocal(end),
                    strokeWidth: max(1.0, CGFloat(style.stroke_width) * s),
                    color: style.color.nsColor(opacity: style.opacity),
                    label: rulerLabel(start: start, end: end, pxPerPt: pxPerPt),
                    scale: s
                )

            case .spotlight:
                break  // Drawn once, before the other annotations.

            case let .magnifier(r, zoom, style):
                let lens = toLocalRect(r)
                // `cropped` is in this context's pixels already, one to one.
                drawMagnifier(
                    ctx: ctx,
                    lens: lens,
                    source: cropped,
                    sourceRectPx: lens,
                    covers: mosaicCovers.sorted { $0.key < $1.key }.map { $0.value },
                    zoom: CGFloat(zoom),
                    borderColor: style.color.nsColor(opacity: style.opacity),
                    borderWidth: max(1.0, CGFloat(style.stroke_width) * s)
                )

            case let .stamp(pos, symbol, size):
                drawStamp(ctx: ctx, center: toLocal(pos), symbol: symbol, size: CGFloat(size) * s)

            case let .arrow(start, end, style):
                let p0 = toLocal(start)
                let p1 = toLocal(end)
                drawTaperedArrow(
                    ctx: ctx,
                    start: p0,
                    end: p1,
                    strokeWidth: max(1.0, CGFloat(style.stroke_width) * s),
                    color: style.color.nsColor(opacity: style.opacity),
                    curved: style.curved_arrow,
                    scale: s
                )

            case let .freehand(points, style):
                guard points.count >= 2 else { continue }
                ctx.setStrokeColor(style.color.nsColor(opacity: style.opacity).cgColor)
                ctx.setLineWidth(max(1.0, CGFloat(style.stroke_width) * s))
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.move(to: toLocal(points[0]))
                for pt in points.dropFirst() {
                    ctx.addLine(to: toLocal(pt))
                }
                ctx.strokePath()

            case .mosaic:
                if let cover = mosaicCovers[index] {
                    drawMosaicCover(cover, in: cover.rectPx, ctx: ctx)
                }

            case let .highlight(r, color):
                let rect = toLocalRect(r)
                ctx.setFillColor(color.nsColor.withAlphaComponent(0.37).cgColor)
                ctx.fill(rect)

            case let .text(pos, content, style):
                guard !content.isEmpty else { continue }
                let p = toLocal(pos)
                drawStyledText(ctx: ctx, at: p, content: content, style: style, scale: s)

            case let .counter(pos, number, style):
                let c = toLocal(pos)
                let radius = 12.0 * s
                let circleRect = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
                // The opacity set in the toolbar, as the capture canvas draws it.
                ctx.setFillColor(style.color.nsColor(opacity: style.opacity).cgColor)
                ctx.fillEllipse(in: circleRect)
                let numStr = "\(number)"
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 13.0 * s, weight: .bold),
                    .foregroundColor: contrastingColor(for: style.color)
                ]
                let sz = (numStr as NSString).size(withAttributes: attrs)
                (numStr as NSString).draw(
                    at: CGPoint(x: c.x - sz.width * 0.5, y: c.y - sz.height * 0.5),
                    withAttributes: attrs
                )
            }
        }

        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()

        guard var result = ctx.makeImage() else { return nil }

        // 1.5 Optional local text watermark (applied on screenshot before beautify / shadow)
        let useWatermark = watermarkOverride ?? config.watermark_enabled
        if useWatermark,
           let watermarked = applyWatermark(to: result, scale: s, config: config) {
            result = watermarked
        }

        // A window capture takes the window's own outline, so nothing from behind its rounded
        // corners is left in them. Without the outline (macOS 13, or the window could not be
        // read) it gets the chosen radius, or the usual macOS window corner.
        var shapedByWindow = false
        if isWindowCapture, let windowMask, let shaped = WindowShapeMask.apply(windowMask, to: result) {
            result = shaped
            shapedByWindow = true
        }

        // 2. Beautify / Device Frame mode OR standard rounded-corners + drop-shadow
        let useBeautify = beautifyOverride ?? config.beautify_enabled
        if useBeautify {
            if let beautified = applyBeautifyFrame(
                image: result,
                scale: s,
                preset: config.beautify_preset,
                paddingLogical: CGFloat(config.beautify_padding_px),
                frameStyle: config.beautify_frame_style,
                cornerRadiusLogical: CGFloat(max(12, config.corner_radius_px)),
                shapedByWindow: shapedByWindow
            ) {
                return beautified
            }
        }

        let roundEnabled = !shapedByWindow && config.auto_round_corners && config.corner_radius_px > 0
        let windowCornerFallback = isWindowCapture && !shapedByWindow && !roundEnabled
        let shadowEnabled = isWindowCapture && config.add_shadow && config.shadow_size_px > 0

        if roundEnabled || windowCornerFallback || shadowEnabled {
            let radiusPoints = roundEnabled ? CGFloat(config.corner_radius_px)
                : windowCornerFallback ? fallbackWindowCornerRadius : 0.0
            let radius = min(radiusPoints * s, min(CGFloat(w), CGFloat(h)) * 0.5)
            let blur = shadowEnabled ? max(4.0, min(80.0, CGFloat(config.shadow_size_px) * s * 1.15)) : 0.0
            let yOffset = shadowEnabled ? (blur * 0.25).rounded() : 0.0
            let padX = shadowEnabled ? Int((blur * 1.6).ceilToInt()) : 0
            let padTop = shadowEnabled ? Int((blur * 1.3).ceilToInt()) : 0
            let padBottom = shadowEnabled ? Int((blur * 1.6 + yOffset).ceilToInt()) : 0

            let outW = w + padX * 2
            let outH = h + padTop + padBottom

            if let postCtx = CGContext(
                data: nil,
                width: outW,
                height: outH,
                bitsPerComponent: 8,
                bytesPerRow: outW * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) {
                let targetRect = CGRect(x: padX, y: padBottom, width: w, height: h)
                let clipPath = radius > 0.5
                    ? clampedRoundedPath(targetRect, radius: radius)
                    : CGPath(rect: targetRect, transform: nil)

                if shapedByWindow {
                    // The shaped image casts its own shadow, following the window's corners.
                    postCtx.saveGState()
                    if shadowEnabled {
                        postCtx.setShadow(
                            offset: CGSize(width: 0, height: -yOffset),
                            blur: blur,
                            color: NSColor(white: 0, alpha: 0.42).cgColor
                        )
                    }
                    postCtx.draw(result, in: targetRect)
                    postCtx.restoreGState()
                } else {
                    if shadowEnabled {
                        postCtx.saveGState()
                        postCtx.setShadow(
                            offset: CGSize(width: 0, height: -yOffset),
                            blur: blur,
                            color: NSColor(white: 0, alpha: 0.42).cgColor
                        )
                        postCtx.setFillColor(NSColor.black.cgColor)
                        postCtx.addPath(clipPath)
                        postCtx.fillPath()
                        postCtx.restoreGState()
                    }

                    postCtx.saveGState()
                    postCtx.addPath(clipPath)
                    postCtx.clip()
                    postCtx.draw(result, in: targetRect)
                    postCtx.restoreGState()
                }

                if let finalCG = postCtx.makeImage() {
                    result = finalCG
                }
            }
        }

        return result
    }

    /// Corner radius, in points, of a window capture whose outline could not be read: that of
    /// macOS 11–15 windows.
    static let fallbackWindowCornerRadius: CGFloat = 10

    /// Composite multiple selected windows from `source` onto a transparent canvas preserving relative positions.
    /// - Parameter windowMasks: each window's outline (see `WindowShapeMask`), in the order of
    ///   `rectsPx`; a window without one gets the chosen radius, or the usual macOS window corner.
    static func renderMultiWindowExport(
        source: CGImage,
        rectsPx: [CGRect],
        windowMasks: [CGImage?] = [],
        scale: Float,
        config: AppConfigModel
    ) -> CGImage? {
        guard !rectsPx.isEmpty else { return nil }
        let srcBounds = CGRect(x: 0, y: 0, width: source.width, height: source.height)
        let windows: [(rect: CGRect, mask: CGImage?)] = rectsPx.enumerated().compactMap { index, rect in
            let r = rect.intersection(srcBounds)
            guard !r.isNull, r.width >= 2, r.height >= 2 else { return nil }
            return (r, index < windowMasks.count ? windowMasks[index] : nil)
        }
        guard let first = windows.first?.rect else { return nil }

        var unionRect = first
        for window in windows.dropFirst() {
            unionRect = unionRect.union(window.rect)
        }

        let s = CGFloat(max(1.0, scale))
        let shadowPad = config.add_shadow ? Int((CGFloat(config.shadow_size_px) * s * 1.5).ceilToInt()) : 0
        let outW = Int(unionRect.width.rounded()) + shadowPad * 2
        let outH = Int(unionRect.height.rounded()) + shadowPad * 2
        let colorSpace = renderingColorSpace(for: source)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        let radius = config.auto_round_corners ? CGFloat(config.corner_radius_px) * s : fallbackWindowCornerRadius * s
        let blur = config.add_shadow ? max(6.0, CGFloat(config.shadow_size_px) * s) : 0.0

        for (r, mask) in windows {
            guard let sub = source.cropping(to: r) else { continue }
            let localX = (r.minX - unionRect.minX) + CGFloat(shadowPad)
            // Convert top-left Y to bottom-left CGContext Y
            let localY = CGFloat(outH) - ((r.maxY - unionRect.minY) + CGFloat(shadowPad))
            let dst = CGRect(x: localX, y: localY, width: r.width, height: r.height)

            if let mask, let shaped = WindowShapeMask.apply(mask, to: sub) {
                // The shaped window casts its own shadow, following its corners.
                ctx.saveGState()
                if config.add_shadow {
                    ctx.setShadow(offset: CGSize(width: 0, height: -blur * 0.2), blur: blur, color: NSColor(white: 0, alpha: 0.38).cgColor)
                }
                ctx.draw(shaped, in: dst)
                ctx.restoreGState()
                continue
            }

            let cr = min(radius, min(dst.width, dst.height) * 0.5)
            let path = clampedRoundedPath(dst, radius: cr)

            if config.add_shadow {
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: -blur * 0.2), blur: blur, color: NSColor(white: 0, alpha: 0.38).cgColor)
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.addPath(path)
                ctx.fillPath()
                ctx.restoreGState()
            }

            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            ctx.draw(sub, in: dst)
            ctx.restoreGState()
        }

        guard let composite = ctx.makeImage() else { return nil }
        guard config.watermark_enabled else { return composite }

        // One watermark over all windows, as over a single capture. It is placed by the windows'
        // area, not the image's edge, which is only shadow.
        let area = CGRect(x: shadowPad, y: shadowPad, width: outW - shadowPad * 2, height: outH - shadowPad * 2)
        guard let windowsArea = composite.cropping(to: area),
              let marked = applyWatermark(to: windowsArea, scale: s, config: config) else { return composite }
        ctx.setBlendMode(.copy)
        ctx.draw(marked, in: area)
        return ctx.makeImage() ?? composite
    }

    /// Wrap an exported screenshot with a gradient/transparent backdrop and realistic Apple hardware mockup.
    /// - Parameter shapedByWindow: `image` is a window cut along its own outline, transparent in the
    ///   corners. Without a frame it is shown in that outline; in one, its corners are filled dark.
    static func applyBeautifyFrame(
        image: CGImage,
        scale: CGFloat,
        preset: BeautifyPreset,
        paddingLogical: CGFloat,
        frameStyle: DeviceFrameStyle,
        cornerRadiusLogical: CGFloat,
        shapedByWindow: Bool = false
    ) -> CGImage? {
        let imgW = CGFloat(image.width)
        let imgH = CGFloat(image.height)
        let pad = max(16.0, paddingLogical) * scale
        let colorSpace = renderingColorSpace(for: image)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        // Compute hardware geometry dimensions relative to the screenshot size
        let unit = max(scale, min(imgW, imgH) / 420.0)

        let screenBezelSide: CGFloat
        let screenBezelTop: CGFloat
        let screenBezelBottom: CGFloat
        let extraBottomH: CGFloat
        let extraSideW: CGFloat

        switch frameStyle {
        case .none:
            screenBezelSide = 0; screenBezelTop = 0; screenBezelBottom = 0
            extraBottomH = 0; extraSideW = 0
        case .macWindow:
            screenBezelSide = 0; screenBezelTop = 32.0 * unit; screenBezelBottom = 0
            extraBottomH = 0; extraSideW = 0
        case .macBookAir13:
            screenBezelSide = 14.0 * unit; screenBezelTop = 20.0 * unit; screenBezelBottom = 18.0 * unit
            extraBottomH = 18.0 * unit; extraSideW = max(24.0 * unit, imgW * 0.085)
        case .macBookAirM2:
            screenBezelSide = 11.0 * unit; screenBezelTop = 14.0 * unit; screenBezelBottom = 14.0 * unit
            extraBottomH = 16.0 * unit; extraSideW = max(22.0 * unit, imgW * 0.08)
        case .macBookPro14:
            screenBezelSide = 12.0 * unit; screenBezelTop = 14.0 * unit; screenBezelBottom = 16.0 * unit
            extraBottomH = 21.0 * unit; extraSideW = max(26.0 * unit, imgW * 0.09)
        case .macBookPro16:
            screenBezelSide = 11.0 * unit; screenBezelTop = 13.0 * unit; screenBezelBottom = 15.0 * unit
            extraBottomH = 22.0 * unit; extraSideW = max(28.0 * unit, imgW * 0.095)
        case .iMac24:
            screenBezelSide = 15.0 * unit; screenBezelTop = 15.0 * unit; screenBezelBottom = max(42.0 * unit, imgH * 0.12)
            extraBottomH = max(56.0 * unit, imgH * 0.16); extraSideW = 0
        case .studioDisplay:
            screenBezelSide = 14.0 * unit; screenBezelTop = 14.0 * unit; screenBezelBottom = 14.0 * unit
            extraBottomH = max(64.0 * unit, imgH * 0.18); extraSideW = 0
        case .iPhonePro:
            let b = max(14.0 * unit, min(imgW, imgH) * 0.042)
            screenBezelSide = b; screenBezelTop = b; screenBezelBottom = b
            extraBottomH = 0; extraSideW = 4.0 * unit
        case .iPadPro:
            let b = max(18.0 * unit, min(imgW, imgH) * 0.045)
            screenBezelSide = b; screenBezelTop = b; screenBezelBottom = b
            extraBottomH = 0; extraSideW = 0
        }

        let lidW = imgW + screenBezelSide * 2
        let lidH = imgH + screenBezelTop + screenBezelBottom
        let totalDeviceW = lidW + extraSideW * 2
        let totalDeviceH = lidH + extraBottomH

        let outW = Int((totalDeviceW + pad * 2).rounded())
        let outH = Int((totalDeviceH + pad * 2).rounded())

        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        // 1. Optional diagonal gradient backdrop (skipped for .transparent)
        if !preset.isTransparent,
           let gradient = CGGradient(colorsSpace: colorSpace, colors: preset.cgColors as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: CGFloat(outH)),
                end: CGPoint(x: CGFloat(outW), y: 0),
                options: []
            )
        }

        // Device bounding origins (bottom-left CG coordinate space)
        let lidRect = CGRect(
            x: pad + extraSideW,
            y: pad + extraBottomH,
            width: lidW,
            height: lidH
        )
        let screenRect = CGRect(
            x: lidRect.minX + screenBezelSide,
            y: lidRect.minY + screenBezelBottom,
            width: imgW,
            height: imgH
        )
        /// The screenshot on the frame's screen.
        func drawScreen() {
            if shapedByWindow {
                ctx.setFillColor(NSColor(srgbRed: 0.055, green: 0.058, blue: 0.068, alpha: 1.0).cgColor)
                ctx.fill(screenRect)
            }
            ctx.draw(image, in: screenRect)
        }
        let outerRadius = min(cornerRadiusLogical * unit, min(lidW, lidH) * 0.25)

        switch frameStyle {
        case .none where shapedByWindow:
            // The window casts the card's shadow itself, following its own corners.
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: -12.0 * unit),
                blur: 32.0 * unit,
                color: NSColor(white: 0, alpha: 0.44).cgColor
            )
            ctx.draw(image, in: lidRect)
            ctx.restoreGState()

        case .none:
            let cardPath = clampedRoundedPath(lidRect, radius: outerRadius)
            drawAmbientShadow(ctx: ctx, path: cardPath, scale: unit, alpha: 0.44)
            ctx.saveGState()
            ctx.addPath(cardPath)
            ctx.clip()
            ctx.draw(image, in: lidRect)
            ctx.restoreGState()
            ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.22).cgColor)
            ctx.setLineWidth(max(1.0, unit))
            ctx.addPath(cardPath)
            ctx.strokePath()

        case .macWindow:
            let cardPath = clampedRoundedPath(lidRect, radius: outerRadius)
            drawAmbientShadow(ctx: ctx, path: cardPath, scale: unit, alpha: 0.45)
            ctx.saveGState()
            ctx.addPath(cardPath)
            ctx.clip()

            let barRect = CGRect(x: lidRect.minX, y: lidRect.maxY - screenBezelTop, width: lidW, height: screenBezelTop)
            ctx.setFillColor(NSColor(srgbRed: 0.16, green: 0.17, blue: 0.20, alpha: 1.0).cgColor)
            ctx.fill(barRect)
            ctx.setFillColor(NSColor(white: 1.0, alpha: 0.09).cgColor)
            ctx.fill(CGRect(x: lidRect.minX, y: barRect.minY, width: lidW, height: max(1, unit * 0.6)))

            let dotColors: [NSColor] = [
                NSColor(srgbRed: 1.0, green: 0.37, blue: 0.34, alpha: 1),
                NSColor(srgbRed: 1.0, green: 0.74, blue: 0.18, alpha: 1),
                NSColor(srgbRed: 0.15, green: 0.79, blue: 0.25, alpha: 1)
            ]
            let dotSize = 11.5 * unit
            let dotY = barRect.midY - dotSize * 0.5
            for (idx, col) in dotColors.enumerated() {
                let dotX = lidRect.minX + 14.0 * unit + CGFloat(idx) * (dotSize + 8.0 * unit)
                ctx.setFillColor(col.cgColor)
                ctx.fillEllipse(in: CGRect(x: dotX, y: dotY, width: dotSize, height: dotSize))
            }

            drawScreen()
            ctx.restoreGState()

            ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.22).cgColor)
            ctx.setLineWidth(max(1.0, unit))
            ctx.addPath(cardPath)
            ctx.strokePath()

        case .macBookAir13, .macBookAirM2, .macBookPro14, .macBookPro16:
            let hasNotch = (frameStyle != .macBookAir13)
            let isMidnight = (frameStyle == .macBookAirM2)
            let isSpaceGray = (frameStyle == .macBookAir13)
            let lidRadius = (frameStyle == .macBookAir13 ? 16.0 : 18.0) * unit
            let lidPath = topRoundedRectPath(rect: lidRect, topRadius: lidRadius, bottomRadius: 3.0 * unit)

            // Base aluminum chassis below lid
            let baseH = extraBottomH * 0.74
            let footH = extraBottomH * 0.26
            let baseRect = CGRect(x: pad, y: pad + footH, width: totalDeviceW, height: baseH)
            let basePath = topRoundedRectPath(rect: baseRect, topRadius: 2.0 * unit, bottomRadius: baseH * 0.55)

            // Ground shadow under base + lid
            drawAmbientShadow(ctx: ctx, path: lidPath, scale: unit, alpha: 0.36)
            drawAmbientShadow(ctx: ctx, path: basePath, scale: unit, alpha: 0.46)

            // Rubber feet
            let footW = totalDeviceW * 0.065
            let footInset = totalDeviceW * 0.09
            ctx.setFillColor(NSColor(white: 0.14, alpha: 1.0).cgColor)
            for fx in [baseRect.minX + footInset, baseRect.maxX - footInset - footW] {
                let footRect = CGRect(x: fx, y: pad, width: footW, height: footH + 2 * unit)
                let fp = clampedRoundedPath(footRect, radius: footH * 0.45)
                ctx.addPath(fp)
                ctx.fillPath()
            }

            // Lid metallic shell & black glass bezel
            ctx.saveGState()
            ctx.addPath(lidPath)
            ctx.clip()
            ctx.setFillColor(NSColor(srgbRed: 0.055, green: 0.058, blue: 0.068, alpha: 1.0).cgColor)
            ctx.fill(lidRect)

            // Draw screenshot inside inner screen rect
            let innerR = max(3.0 * unit, (hasNotch ? 6.0 : 3.0) * unit)
            let innerPath = clampedRoundedPath(screenRect, radius: innerR)
            ctx.saveGState()
            ctx.addPath(innerPath)
            ctx.clip()
            drawScreen()
            ctx.restoreGState()

            if hasNotch {
                // Signature Apple camera notch at top center of screen
                let notchW = max(56.0 * unit, imgW * 0.135)
                let notchH = max(12.0 * unit, screenBezelTop * 0.95)
                let notchRect = CGRect(
                    x: screenRect.midX - notchW * 0.5,
                    y: screenRect.maxY - notchH,
                    width: notchW,
                    height: notchH + 4 * unit
                )
                let notchPath = topRoundedRectPath(rect: notchRect, topRadius: 0, bottomRadius: 5.5 * unit)
                ctx.setFillColor(NSColor(srgbRed: 0.055, green: 0.058, blue: 0.068, alpha: 1.0).cgColor)
                ctx.addPath(notchPath)
                ctx.fillPath()

                let camR = 2.4 * unit
                ctx.setFillColor(NSColor(srgbRed: 0.16, green: 0.22, blue: 0.34, alpha: 1.0).cgColor)
                ctx.fillEllipse(in: CGRect(x: notchRect.midX - camR, y: notchRect.minY + notchH * 0.36 - camR, width: camR * 2, height: camR * 2))
            } else {
                // Classic webcam dot in top bezel
                let camR = 2.6 * unit
                ctx.setFillColor(NSColor(white: 0.25, alpha: 1.0).cgColor)
                ctx.fillEllipse(in: CGRect(x: lidRect.midX - camR, y: screenRect.maxY + screenBezelTop * 0.5 - camR, width: camR * 2, height: camR * 2))
            }
            ctx.restoreGState()

            // Outer metallic lid rim
            let rimColor: NSColor = isMidnight
                ? NSColor(srgbRed: 0.28, green: 0.32, blue: 0.40, alpha: 0.95)
                : (isSpaceGray ? NSColor(white: 0.56, alpha: 0.9) : NSColor(white: 0.78, alpha: 0.95))
            ctx.setStrokeColor(rimColor.cgColor)
            ctx.setLineWidth(max(1.5, 2.2 * unit))
            ctx.addPath(lidPath)
            ctx.strokePath()

            // Aluminum base body with horizontal metallic gradient
            ctx.saveGState()
            ctx.addPath(basePath)
            ctx.clip()
            let baseColors: [CGColor] = isMidnight
                ? [
                    NSColor(srgbRed: 0.18, green: 0.21, blue: 0.27, alpha: 1).cgColor,
                    NSColor(srgbRed: 0.27, green: 0.31, blue: 0.39, alpha: 1).cgColor,
                    NSColor(srgbRed: 0.16, green: 0.19, blue: 0.25, alpha: 1).cgColor
                ]
                : (isSpaceGray
                    ? [
                        NSColor(white: 0.46, alpha: 1).cgColor,
                        NSColor(white: 0.66, alpha: 1).cgColor,
                        NSColor(white: 0.44, alpha: 1).cgColor
                    ]
                    : [
                        NSColor(white: 0.74, alpha: 1).cgColor,
                        NSColor(white: 0.90, alpha: 1).cgColor,
                        NSColor(white: 0.72, alpha: 1).cgColor
                    ])
            if let g = CGGradient(colorsSpace: colorSpace, colors: baseColors as CFArray, locations: [0.0, 0.5, 1.0]) {
                ctx.drawLinearGradient(
                    g,
                    start: CGPoint(x: baseRect.minX, y: baseRect.midY),
                    end: CGPoint(x: baseRect.maxX, y: baseRect.midY),
                    options: []
                )
            }
            // Top highlight bevel on base
            ctx.setFillColor(NSColor(white: 1.0, alpha: 0.35).cgColor)
            ctx.fill(CGRect(x: baseRect.minX, y: baseRect.maxY - max(1, 1.4 * unit), width: baseRect.width, height: max(1, 1.4 * unit)))

            // Center thumb-indent notch
            let thumbW = totalDeviceW * 0.14
            let thumbH = baseH * 0.44
            let thumbRect = CGRect(x: baseRect.midX - thumbW * 0.5, y: baseRect.maxY - thumbH, width: thumbW, height: thumbH + 2 * unit)
            let thumbPath = topRoundedRectPath(rect: thumbRect, topRadius: 0, bottomRadius: thumbH * 0.6)
            ctx.setFillColor(NSColor(white: 0.0, alpha: 0.24).cgColor)
            ctx.addPath(thumbPath)
            ctx.fillPath()
            ctx.restoreGState()

        case .iMac24:
            // Stand neck & flat foot
            let neckW = lidW * 0.21
            let neckH = extraBottomH * 0.88
            let footW = lidW * 0.29
            let footH = max(5.0 * unit, extraBottomH * 0.14)
            let neckRect = CGRect(x: lidRect.midX - neckW * 0.5, y: pad + footH * 0.5, width: neckW, height: neckH)
            let footRect = CGRect(x: lidRect.midX - footW * 0.5, y: pad, width: footW, height: footH)

            let standPath = CGMutablePath()
            standPath.addRect(neckRect)
            standPath.addPath(clampedRoundedPath(footRect, radius: footH * 0.45))
            drawAmbientShadow(ctx: ctx, path: standPath, scale: unit, alpha: 0.30)

            // Pastel blue iMac aluminum stand
            let standColors = [
                NSColor(srgbRed: 0.65, green: 0.78, blue: 0.88, alpha: 1).cgColor,
                NSColor(srgbRed: 0.79, green: 0.88, blue: 0.95, alpha: 1).cgColor,
                NSColor(srgbRed: 0.60, green: 0.74, blue: 0.85, alpha: 1).cgColor
            ]
            ctx.saveGState()
            ctx.addRect(neckRect)
            ctx.clip()
            if let g = CGGradient(colorsSpace: colorSpace, colors: standColors as CFArray, locations: [0, 0.5, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: neckRect.minX, y: neckRect.maxY), end: CGPoint(x: neckRect.minX, y: neckRect.minY), options: [])
            }
            ctx.restoreGState()
            let footPath = clampedRoundedPath(footRect, radius: footH * 0.45)
            ctx.setFillColor(NSColor(srgbRed: 0.72, green: 0.83, blue: 0.91, alpha: 1).cgColor)
            ctx.addPath(footPath)
            ctx.fillPath()

            // iMac display chassis (white bezel + pastel blue chin)
            let displayR = 16.0 * unit
            let displayPath = clampedRoundedPath(lidRect, radius: displayR)
            drawAmbientShadow(ctx: ctx, path: displayPath, scale: unit, alpha: 0.36)

            ctx.saveGState()
            ctx.addPath(displayPath)
            ctx.clip()
            // White bezel upper area
            ctx.setFillColor(NSColor(srgbRed: 0.96, green: 0.965, blue: 0.975, alpha: 1).cgColor)
            ctx.fill(lidRect)
            // Signature pastel blue chin
            let chinRect = CGRect(x: lidRect.minX, y: lidRect.minY, width: lidW, height: screenBezelBottom)
            ctx.setFillColor(NSColor(srgbRed: 0.74, green: 0.85, blue: 0.93, alpha: 1).cgColor)
            ctx.fill(chinRect)
            // Webcam dot
            let camR = 2.4 * unit
            ctx.setFillColor(NSColor(white: 0.55, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: lidRect.midX - camR, y: screenRect.maxY + screenBezelTop * 0.5 - camR, width: camR * 2, height: camR * 2))
            // Screen content
            drawScreen()
            ctx.restoreGState()

            ctx.setStrokeColor(NSColor(white: 0.0, alpha: 0.12).cgColor)
            ctx.setLineWidth(max(1.0, 1.2 * unit))
            ctx.addPath(displayPath)
            ctx.strokePath()

        case .studioDisplay:
            // Brushed silver stand
            let neckW = lidW * 0.19
            let neckH = extraBottomH * 0.90
            let footW = lidW * 0.28
            let footH = max(5.5 * unit, extraBottomH * 0.14)
            let neckRect = CGRect(x: lidRect.midX - neckW * 0.5, y: pad + footH * 0.5, width: neckW, height: neckH)
            let footRect = CGRect(x: lidRect.midX - footW * 0.5, y: pad, width: footW, height: footH)

            let silverStand = [
                NSColor(white: 0.68, alpha: 1).cgColor,
                NSColor(white: 0.88, alpha: 1).cgColor,
                NSColor(white: 0.72, alpha: 1).cgColor
            ]
            ctx.saveGState()
            ctx.addRect(neckRect)
            ctx.clip()
            if let g = CGGradient(colorsSpace: colorSpace, colors: silverStand as CFArray, locations: [0, 0.45, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: neckRect.minX, y: neckRect.maxY), end: CGPoint(x: neckRect.minX, y: neckRect.minY), options: [])
            }
            ctx.restoreGState()
            let footPath = clampedRoundedPath(footRect, radius: footH * 0.45)
            drawAmbientShadow(ctx: ctx, path: footPath, scale: unit, alpha: 0.30)
            ctx.setFillColor(NSColor(white: 0.80, alpha: 1).cgColor)
            ctx.addPath(footPath)
            ctx.fillPath()

            // Edge-to-edge black glass display
            let displayR = 12.0 * unit
            let displayPath = clampedRoundedPath(lidRect, radius: displayR)
            drawAmbientShadow(ctx: ctx, path: displayPath, scale: unit, alpha: 0.42)

            ctx.saveGState()
            ctx.addPath(displayPath)
            ctx.clip()
            ctx.setFillColor(NSColor(srgbRed: 0.05, green: 0.055, blue: 0.065, alpha: 1).cgColor)
            ctx.fill(lidRect)
            drawScreen()
            ctx.restoreGState()

            ctx.setStrokeColor(NSColor(white: 0.78, alpha: 0.92).cgColor)
            ctx.setLineWidth(max(1.5, 2.2 * unit))
            ctx.addPath(displayPath)
            ctx.strokePath()

        case .iPhonePro:
            let phoneR = min(44.0 * unit, min(lidW, lidH) * 0.14)
            let phonePath = clampedRoundedPath(lidRect, radius: phoneR)
            drawAmbientShadow(ctx: ctx, path: phonePath, scale: unit, alpha: 0.46)

            // Side hardware buttons (subtle titanium accents)
            ctx.setFillColor(NSColor(white: 0.46, alpha: 0.9).cgColor)
            let btnW = 2.6 * unit
            ctx.fill(CGRect(x: lidRect.maxX, y: lidRect.minY + lidH * 0.56, width: btnW, height: lidH * 0.13))
            ctx.fill(CGRect(x: lidRect.minX - btnW, y: lidRect.minY + lidH * 0.64, width: btnW, height: lidH * 0.08))
            ctx.fill(CGRect(x: lidRect.minX - btnW, y: lidRect.minY + lidH * 0.53, width: btnW, height: lidH * 0.08))

            // Outer black body
            ctx.saveGState()
            ctx.addPath(phonePath)
            ctx.clip()
            ctx.setFillColor(NSColor(srgbRed: 0.06, green: 0.065, blue: 0.075, alpha: 1).cgColor)
            ctx.fill(lidRect)

            // Inner rounded screen
            let innerR = max(6.0 * unit, phoneR - screenBezelSide * 0.65)
            let innerPath = clampedRoundedPath(screenRect, radius: innerR)
            ctx.saveGState()
            ctx.addPath(innerPath)
            ctx.clip()
            drawScreen()

            // Dynamic Island pill
            let islandW = min(screenRect.width * 0.30, max(54.0 * unit, screenRect.width * 0.26))
            let islandH = max(12.0 * unit, islandW * 0.27)
            let islandRect = CGRect(
                x: screenRect.midX - islandW * 0.5,
                y: screenRect.maxY - islandH - 8.0 * unit,
                width: islandW,
                height: islandH
            )
            let islandPath = clampedRoundedPath(islandRect, radius: islandH * 0.5)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(islandPath)
            ctx.fillPath()

            // Subtle home indicator bar
            let homeW = screenRect.width * 0.34
            let homeH = max(3.0 * unit, 4.0 * unit)
            let homeRect = CGRect(x: screenRect.midX - homeW * 0.5, y: screenRect.minY + 6.0 * unit, width: homeW, height: homeH)
            ctx.setFillColor(NSColor(white: 1.0, alpha: 0.72).cgColor)
            ctx.addPath(clampedRoundedPath(homeRect, radius: homeH * 0.5))
            ctx.fillPath()
            ctx.restoreGState()
            ctx.restoreGState()

            // Brushed titanium outer rim
            ctx.setStrokeColor(NSColor(srgbRed: 0.58, green: 0.57, blue: 0.54, alpha: 0.95).cgColor)
            ctx.setLineWidth(max(2.0, 3.2 * unit))
            ctx.addPath(phonePath)
            ctx.strokePath()

        case .iPadPro:
            let padR = min(28.0 * unit, min(lidW, lidH) * 0.08)
            let padPath = clampedRoundedPath(lidRect, radius: padR)
            drawAmbientShadow(ctx: ctx, path: padPath, scale: unit, alpha: 0.44)

            ctx.saveGState()
            ctx.addPath(padPath)
            ctx.clip()
            ctx.setFillColor(NSColor(srgbRed: 0.055, green: 0.06, blue: 0.07, alpha: 1).cgColor)
            ctx.fill(lidRect)

            let innerR = max(5.0 * unit, padR * 0.52)
            let innerPath = clampedRoundedPath(screenRect, radius: innerR)
            ctx.saveGState()
            ctx.addPath(innerPath)
            ctx.clip()
            drawScreen()
            ctx.restoreGState()

            // Front camera dot
            let camR = 2.6 * unit
            ctx.setFillColor(NSColor(white: 0.24, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: lidRect.midX - camR, y: screenRect.maxY + screenBezelTop * 0.5 - camR, width: camR * 2, height: camR * 2))
            ctx.restoreGState()

            ctx.setStrokeColor(NSColor(white: 0.65, alpha: 0.9).cgColor)
            ctx.setLineWidth(max(1.8, 2.6 * unit))
            ctx.addPath(padPath)
            ctx.strokePath()
        }

        return ctx.makeImage()
    }

    private static func drawAmbientShadow(ctx: CGContext, path: CGPath, scale: CGFloat, alpha: CGFloat) {
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -12.0 * scale),
            blur: 32.0 * scale,
            color: NSColor(white: 0, alpha: alpha).cgColor
        )
        ctx.setFillColor(NSColor(white: 0.08, alpha: 1.0).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private static func topRoundedRectPath(rect: CGRect, topRadius: CGFloat, bottomRadius: CGFloat) -> CGPath {
        let tr = min(topRadius, min(rect.width, rect.height) * 0.5)
        let br = min(bottomRadius, min(rect.width, rect.height) * 0.5)
        let path = CGMutablePath()
        // CGContext bottom-left origin: maxY is visual TOP, minY is visual BOTTOM
        path.move(to: CGPoint(x: rect.minX + br, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - br, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + br), radius: br)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - tr))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX - tr, y: rect.maxY), radius: tr)
        path.addLine(to: CGPoint(x: rect.minX + tr, y: rect.maxY))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY - tr), radius: tr)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + br))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + br, y: rect.minY), radius: br)
        path.closeSubpath()
        return path
    }

    // MARK: - Shared Mosaic / Frosted Glass & Arrow Hit-Test Helpers

    /// A mosaic as it covers the image: `rectPx` in the image's pixels (top-left origin).
    struct MosaicCover {
        let rectPx: CGRect
        /// Nil when it could not be rendered; the area is then covered with plain gray.
        let patch: CGImage?
        let opacity: CGFloat
    }

    /// Draws `cover` over `rect` in a flipped (top-left origin) context.
    ///
    /// The patch takes the place of what is there instead of being painted over it. Where the image
    /// is transparent the patch is too, and text on a transparent background would show through.
    static func drawMosaicCover(_ cover: MosaicCover, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.setAlpha(max(0.05, min(1.0, cover.opacity)))
        if let patch = cover.patch {
            ctx.translateBy(x: 0, y: rect.minY + rect.maxY)
            ctx.scaleBy(x: 1, y: -1)
            // Takes out as much as the patch then puts in: all of it, unless the mosaic was made
            // see-through.
            ctx.setBlendMode(.destinationOut)
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fill(rect)
            ctx.setBlendMode(.plusLighter)
            ctx.draw(patch, in: rect)
        } else {
            ctx.setFillColor(NSColor(white: 0.5, alpha: 1).cgColor)
            ctx.fill(rect)
        }
        ctx.restoreGState()
    }

    /// Render a GPU-accelerated mosaic (CIPixellate) or frosted glass (CIGaussianBlur) patch
    /// for `cropRectPx` in `source` pixel coordinates.
    static func renderMosaicPatch(
        source: CGImage,
        cropRectPx: CGRect,
        blockSize: UInt32,
        mode: MosaicMode,
        scale: CGFloat
    ) -> CGImage? {
        let srcBounds = CGRect(x: 0, y: 0, width: source.width, height: source.height)
        let rect = cropRectPx.integral.intersection(srcBounds)
        guard !rect.isNull, rect.width >= 2, rect.height >= 2 else { return nil }

        switch mode {
        case .pixelate:
            guard let sub = source.cropping(to: rect) else { return nil }
            let ciImg = CIImage(cgImage: sub)
            guard let filter = CIFilter(name: "CIPixellate") else { return nil }
            // Without the clamp, blocks at the edges would mix in the emptiness around the image and
            // turn partly transparent, showing what they are meant to hide.
            filter.setValue(ciImg.clampedToExtent(), forKey: kCIInputImageKey)
            filter.setValue(max(4.0, CGFloat(blockSize) * scale), forKey: kCIInputScaleKey)
            guard let output = filter.outputImage?.cropped(to: ciImg.extent) else { return nil }
            return ciContext.createCGImage(output, from: ciImg.extent)

        case .frostedGlass:
            let blurRadius = max(2.0, CGFloat(blockSize) * 1.15 * scale)
            let pad = ceil(blurRadius * 2.0)
            let paddedRect = rect.insetBy(dx: -pad, dy: -pad).integral.intersection(srcBounds)
            guard !paddedRect.isNull, paddedRect.width >= 2, paddedRect.height >= 2,
                  let sub = source.cropping(to: paddedRect) else { return nil }
            let ciImg = CIImage(cgImage: sub)
            let clamped = ciImg.clampedToExtent()
            guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
            filter.setValue(clamped, forKey: kCIInputImageKey)
            filter.setValue(blurRadius, forKey: kCIInputRadiusKey)
            // CIImage origin is bottom-left while CGImage cropping is top-left
            let offsetX = rect.minX - paddedRect.minX
            let offsetYTop = rect.minY - paddedRect.minY
            let offsetYBottom = paddedRect.height - offsetYTop - rect.height
            let targetExtent = CGRect(x: offsetX, y: offsetYBottom, width: rect.width, height: rect.height)
            guard let output = filter.outputImage?.cropped(to: targetExtent) else { return nil }
            return ciContext.createCGImage(output, from: targetExtent)
        }
    }

    /// Hit-test whether `point` lies on an arrow's shaft or arrowhead (supports both straight and curved arrows).
    static func hitTestArrow(
        point: CGPoint,
        start p0: CGPoint,
        end p1: CGPoint,
        strokeWidth: CGFloat,
        curved: Bool,
        scale: CGFloat = 1
    ) -> Bool {
        let dx = p1.x - p0.x
        let dy = p1.y - p0.y
        let len = hypot(dx, dy)
        guard len >= 3 else { return false }
        let threshold = max(11.0, strokeWidth * 2.0)

        if !curved {
            return distanceFromPointToSegment(point, p0, p1) <= threshold
        }

        let mid = CGPoint(x: (p0.x + p1.x) * 0.5, y: (p0.y + p1.y) * 0.5)
        let nx = -dy / len
        let ny = dx / len
        let arcOffset = min(maximumArrowArc * scale, len * 0.22)
        let ctrl = CGPoint(x: mid.x + nx * arcOffset, y: mid.y + ny * arcOffset)

        let steps = 16
        var prev = p0
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let inv = 1.0 - t
            let curr = CGPoint(
                x: inv * inv * p0.x + 2 * inv * t * ctrl.x + t * t * p1.x,
                y: inv * inv * p0.y + 2 * inv * t * ctrl.y + t * t * p1.y
            )
            if distanceFromPointToSegment(point, prev, curr) <= threshold {
                return true
            }
            prev = curr
        }
        return false
    }

    private static func distanceFromPointToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lenSq = dx * dx + dy * dy
        if lenSq < 0.0001 {
            return hypot(p.x - a.x, p.y - a.y)
        }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq))
        let projX = a.x + t * dx
        let projY = a.y + t * dy
        return hypot(p.x - projX, p.y - projY)
    }

    // MARK: - Shared Tapered / Curved Arrow & Styled Text Drawing

    /// How far a curved arrow's control point may move off its middle, in points.
    static let maximumArrowArc: CGFloat = 90

    /// Draw a sleek tapered solid-filled arrow (straight or smooth quadratic Bézier curve).
    /// `scale` is the context's units per point: the smallest head and the widest curve grow with
    /// it, so an arrow keeps its shape at every zoom and in the exported image.
    static func drawTaperedArrow(
        ctx: CGContext,
        start p0: CGPoint,
        end p1: CGPoint,
        strokeWidth: CGFloat,
        color: NSColor,
        curved: Bool,
        scale: CGFloat
    ) {
        let dx = p1.x - p0.x
        let dy = p1.y - p0.y
        let len = hypot(dx, dy)
        guard len >= 3 else { return }

        let lw = max(1.5 * scale, strokeWidth)
        let headLen = min(len * 0.62, max(13.0 * scale, lw * 3.8))
        let headHalfW = max(6.0 * scale, lw * 1.95)
        let neckHalfW = max(1.6 * scale, lw * 0.62)
        let tailHalfW = max(0.8 * scale, lw * 0.22)

        ctx.saveGState()
        ctx.setFillColor(color.cgColor)

        if !curved {
            let ux = dx / len
            let uy = dy / len
            let nx = -uy
            let ny = ux

            let neckDist = max(0, len - headLen * 0.78)
            let wingDist = max(0, len - headLen)
            let neckCenter = CGPoint(x: p0.x + ux * neckDist, y: p0.y + uy * neckDist)
            let wingCenter = CGPoint(x: p0.x + ux * wingDist, y: p0.y + uy * wingDist)

            let path = CGMutablePath()
            path.move(to: CGPoint(x: p0.x + nx * tailHalfW, y: p0.y + ny * tailHalfW))
            path.addLine(to: CGPoint(x: neckCenter.x + nx * neckHalfW, y: neckCenter.y + ny * neckHalfW))
            path.addLine(to: CGPoint(x: wingCenter.x + nx * headHalfW, y: wingCenter.y + ny * headHalfW))
            path.addLine(to: p1)
            path.addLine(to: CGPoint(x: wingCenter.x - nx * headHalfW, y: wingCenter.y - ny * headHalfW))
            path.addLine(to: CGPoint(x: neckCenter.x - nx * neckHalfW, y: neckCenter.y - ny * neckHalfW))
            path.addLine(to: CGPoint(x: p0.x - nx * tailHalfW, y: p0.y - ny * tailHalfW))
            path.closeSubpath()

            ctx.addPath(path)
            ctx.fillPath()
        } else {
            // Smooth quadratic Bézier curve with gentle perpendicular arc
            let mid = CGPoint(x: (p0.x + p1.x) * 0.5, y: (p0.y + p1.y) * 0.5)
            let ux = dx / len
            let uy = dy / len
            let nx = -uy
            let ny = ux
            let arcOffset = min(maximumArrowArc * scale, len * 0.22)
            let ctrl = CGPoint(x: mid.x + nx * arcOffset, y: mid.y + ny * arcOffset)

            // Tangent at tip (p1) is along (p1 - ctrl)
            let tdx = p1.x - ctrl.x
            let tdy = p1.y - ctrl.y
            let tLen = max(1.0, hypot(tdx, tdy))
            let tux = tdx / tLen
            let tuy = tdy / tLen
            let tnx = -tuy
            let tny = tux

            // Sample tapered ribbon along curve up to tEnd
            let tEnd = max(0.35, 1.0 - (headLen * 0.72) / max(len, 1.0))
            let steps = 16
            var leftPts: [CGPoint] = []
            var rightPts: [CGPoint] = []
            for i in 0...steps {
                let t = CGFloat(i) / CGFloat(steps) * tEnd
                let inv = 1.0 - t
                let pt = CGPoint(
                    x: inv * inv * p0.x + 2 * inv * t * ctrl.x + t * t * p1.x,
                    y: inv * inv * p0.y + 2 * inv * t * ctrl.y + t * t * p1.y
                )
                let dtx = 2 * inv * (ctrl.x - p0.x) + 2 * t * (p1.x - ctrl.x)
                let dty = 2 * inv * (ctrl.y - p0.y) + 2 * t * (p1.y - ctrl.y)
                let dtl = max(0.001, hypot(dtx, dty))
                let lnx = -dty / dtl
                let lny = dtx / dtl
                let halfW = tailHalfW + (neckHalfW - tailHalfW) * (CGFloat(i) / CGFloat(steps))
                leftPts.append(CGPoint(x: pt.x + lnx * halfW, y: pt.y + lny * halfW))
                rightPts.append(CGPoint(x: pt.x - lnx * halfW, y: pt.y - lny * halfW))
            }

            let wingBase = CGPoint(x: p1.x - tux * headLen, y: p1.y - tuy * headLen)
            let path = CGMutablePath()
            if let first = leftPts.first {
                path.move(to: first)
                for pt in leftPts.dropFirst() { path.addLine(to: pt) }
                path.addLine(to: CGPoint(x: wingBase.x + tnx * headHalfW, y: wingBase.y + tny * headHalfW))
                path.addLine(to: p1)
                path.addLine(to: CGPoint(x: wingBase.x - tnx * headHalfW, y: wingBase.y - tny * headHalfW))
                for pt in rightPts.reversed() { path.addLine(to: pt) }
                path.closeSubpath()
                ctx.addPath(path)
                ctx.fillPath()
            }
        }
        ctx.restoreGState()
    }

    /// Text on an image shown smaller than its size may be drawn below the smallest size offered,
    /// so that it covers the same part of the image as in the result.
    static let minimumDrawnTextSize: CGFloat = 4

    /// Draw styled text annotation (supports bold weight, opacity, and optional contrast pill background).
    static func drawStyledText(
        ctx: CGContext,
        at origin: CGPoint,
        content: String,
        style: FfiAnnotationStyle,
        scale: CGFloat
    ) {
        let fontSize = max(minimumDrawnTextSize, CGFloat(style.font_size) * scale)
        let textColor = style.color.nsColor(opacity: style.opacity)
        let font = annotationFont(size: fontSize, style: style)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        let sz = (content as NSString).size(withAttributes: attrs)

        if style.text_background {
            let padX = 8.0 * scale
            let padY = 4.0 * scale
            let bgRect = CGRect(x: origin.x - padX, y: origin.y - padY, width: sz.width + padX * 2, height: sz.height + padY * 2)
            let cr = 6.0 * scale
            let bgPath = clampedRoundedPath(bgRect, radius: cr)
            // Contrast-adaptive pill backdrop
            let luminance = 0.299 * Double(style.color.r) + 0.587 * Double(style.color.g) + 0.114 * Double(style.color.b)
            let bgColor = luminance > 160
                ? NSColor(white: 0.08, alpha: CGFloat(0.78 * style.opacity))
                : NSColor(white: 1.0, alpha: CGFloat(0.86 * style.opacity))
            ctx.saveGState()
            ctx.setFillColor(bgColor.cgColor)
            ctx.addPath(bgPath)
            ctx.fillPath()
            ctx.restoreGState()
        }

        if style.text_outline {
            // The outline first, as a wide stroke around each glyph; the fill drawn over it
            // covers the inner half, leaving a clean edge outside the letters.
            let outline: [NSAttributedString.Key: Any] = [
                .font: font,
                .strokeColor: contrastingColor(for: style.color).withAlphaComponent(CGFloat(style.opacity)),
                .strokeWidth: 24.0
            ]
            (content as NSString).draw(at: origin, withAttributes: outline)
        }
        (content as NSString).draw(at: origin, withAttributes: attrs)
    }

    /// The font a text annotation is drawn and typed in.
    static func annotationFont(size: CGFloat, style: FfiAnnotationStyle) -> NSFont {
        let weight: NSFont.Weight = style.text_bold ? .bold : .medium
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard style.text_font != .system,
              let descriptor = base.fontDescriptor.withDesign(style.text_font.design) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    /// Black for light colors, white for dark ones: an outline or label that stands out from `color`.
    static func contrastingColor(for color: FfiRgbaColor) -> NSColor {
        let luminance = 0.299 * Double(color.r) + 0.587 * Double(color.g) + 0.114 * Double(color.b)
        return luminance > 160 ? NSColor(white: 0.05, alpha: 1) : NSColor.white
    }

    // MARK: - Shapes, Lines, Rulers, Spotlights, Magnifiers, and Stamps

    // Shared by the capture canvas, pins, and the exported image, so all three draw them alike.
    // Each takes sizes already scaled to the context it draws into.

    /// Corner radius, in points, of the clear area a spotlight leaves.
    static let spotlightCornerRadius: CGFloat = 6

    /// A rectangle, with rounded corners when `cornerRadius` is set (held to half its shorter side).
    static func roundedRectPath(_ rect: CGRect, cornerRadius: CGFloat) -> CGPath {
        cornerRadius > 0.5
            ? clampedRoundedPath(rect, radius: cornerRadius)
            : CGPath(rect: rect.standardized, transform: nil)
    }

    /// Fills `path` with the style's color when the style is filled, and outlines it otherwise.
    static func drawShape(ctx: CGContext, path: CGPath, style: FfiAnnotationStyle, lineWidth: CGFloat) {
        let color = style.color.nsColor(opacity: style.opacity).cgColor
        ctx.saveGState()
        ctx.addPath(path)
        if style.filled {
            ctx.setFillColor(color)
            ctx.fillPath()
        } else {
            ctx.setStrokeColor(color)
            ctx.setLineWidth(lineWidth)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    static func drawStraightLine(ctx: CGContext, start: CGPoint, end: CGPoint, strokeWidth: CGFloat, color: NSColor) {
        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(strokeWidth)
        ctx.setLineCap(.round)
        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// A ruler's label: its length in image pixels, and the width and height when it is slanted.
    static func rulerLabel(start: FfiPoint, end: FfiPoint, pxPerPt: Float) -> String {
        let factor = CGFloat(max(0.01, pxPerPt))
        let dx = abs(CGFloat(end.x - start.x)) * factor
        let dy = abs(CGFloat(end.y - start.y)) * factor
        let length = Int(hypot(dx, dy).rounded())
        let w = Int(dx.rounded())
        let h = Int(dy.rounded())
        return w >= 2 && h >= 2 ? "\(length) px  \(w)×\(h)" : "\(length) px"
    }

    /// A measuring line: the line, a tick across each end, and its label in a pill at the middle.
    /// `scale` sizes the ticks and label (1 on screen in points, the pixel scale in an export).
    static func drawRuler(
        ctx: CGContext,
        start: CGPoint,
        end: CGPoint,
        strokeWidth: CGFloat,
        color: NSColor,
        label: String,
        scale: CGFloat
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = hypot(dx, dy)
        guard len >= 1 else { return }
        let nx = -dy / len
        let ny = dx / len
        let tick = max(6 * scale, strokeWidth * 2.5)

        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(strokeWidth)
        ctx.setLineCap(.butt)
        ctx.move(to: start)
        ctx.addLine(to: end)
        for p in [start, end] {
            ctx.move(to: CGPoint(x: p.x - nx * tick, y: p.y - ny * tick))
            ctx.addLine(to: CGPoint(x: p.x + nx * tick, y: p.y + ny * tick))
        }
        ctx.strokePath()
        ctx.restoreGState()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5 * scale, weight: .semibold),
            .foregroundColor: rulerLabelTextColor(on: color)
        ]
        let text = label as NSString
        let size = text.size(withAttributes: attrs)
        let padX = 6 * scale
        let padY = 2.5 * scale
        let pill = CGRect(
            x: (start.x + end.x) * 0.5 - size.width * 0.5 - padX,
            y: (start.y + end.y) * 0.5 - size.height * 0.5 - padY,
            width: size.width + padX * 2,
            height: size.height + padY * 2
        )
        ctx.saveGState()
        ctx.setFillColor(color.withAlphaComponent(max(0.85, color.alphaComponent)).cgColor)
        ctx.addPath(clampedRoundedPath(pill, radius: pill.height * 0.5))
        ctx.fillPath()
        ctx.restoreGState()
        text.draw(at: CGPoint(x: pill.minX + padX, y: pill.minY + padY), withAttributes: attrs)
    }

    private static func rulerLabelTextColor(on color: NSColor) -> NSColor {
        guard let rgb = color.usingColorSpace(.sRGB) else { return .white }
        let luminance = 0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent
        return luminance > 0.63 ? NSColor(white: 0.05, alpha: 1) : .white
    }

    /// Dims `area` by `dim` except inside `clearRects`. Drawn in a transparency layer, so where two
    /// clear areas overlap they stay clear.
    static func drawSpotlightDim(ctx: CGContext, area: CGRect, clearRects: [CGRect], dim: Float, cornerRadius: CGFloat) {
        guard dim > 0.01 else { return }
        ctx.saveGState()
        ctx.clip(to: area)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setFillColor(NSColor(white: 0, alpha: CGFloat(min(0.9, dim))).cgColor)
        ctx.fill(area)
        ctx.setBlendMode(.clear)
        for rect in clearRects {
            ctx.addPath(clampedRoundedPath(rect, radius: cornerRadius))
            ctx.fillPath()
        }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    /// A round lens over `lens` showing the middle of `sourceRectPx` (the same area, in `source`'s
    /// pixels) enlarged `zoom` times. `covers` are the mosaics on the image: the lens shows them in
    /// place of what they hide. The context is flipped (top-left origin), as every canvas here is.
    static func drawMagnifier(
        ctx: CGContext,
        lens: CGRect,
        source: CGImage,
        sourceRectPx: CGRect,
        covers: [MosaicCover],
        zoom: CGFloat,
        borderColor: NSColor,
        borderWidth: CGFloat
    ) {
        let box = lens.standardized
        guard box.width >= 4, box.height >= 4 else { return }
        let z = max(1.25, min(8, zoom))
        let src = sourceRectPx.standardized
        let viewW = max(1, min(CGFloat(source.width), src.width / z))
        let viewH = max(1, min(CGFloat(source.height), src.height / z))
        // Moved back inside the image near its edges, rather than cut, so the lens keeps its shape.
        let viewRect = CGRect(
            x: max(0, min(CGFloat(source.width) - viewW, src.midX - viewW * 0.5)),
            y: max(0, min(CGFloat(source.height) - viewH, src.midY - viewH * 0.5)),
            width: viewW,
            height: viewH
        ).integral
        let ellipse = CGPath(ellipseIn: box, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: max(5, borderWidth * 2), color: NSColor(white: 0, alpha: 0.4).cgColor)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.addPath(ellipse)
        ctx.fillPath()
        ctx.restoreGState()

        if let sub = source.cropping(to: viewRect) {
            ctx.saveGState()
            ctx.addPath(ellipse)
            ctx.clip()
            ctx.interpolationQuality = .high
            ctx.saveGState()
            ctx.translateBy(x: 0, y: box.minY + box.maxY)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(sub, in: box)
            ctx.restoreGState()
            let zoomX = box.width / viewRect.width
            let zoomY = box.height / viewRect.height
            for cover in covers where cover.rectPx.intersects(viewRect) {
                let shown = CGRect(
                    x: box.minX + (cover.rectPx.minX - viewRect.minX) * zoomX,
                    y: box.minY + (cover.rectPx.minY - viewRect.minY) * zoomY,
                    width: cover.rectPx.width * zoomX,
                    height: cover.rectPx.height * zoomY
                )
                drawMosaicCover(cover, in: shown, ctx: ctx)
            }
            // The lens stays white behind a mosaic that is partly transparent.
            ctx.setBlendMode(.destinationOver)
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(box)
            ctx.restoreGState()
        }

        ctx.saveGState()
        ctx.setStrokeColor(borderColor.cgColor)
        ctx.setLineWidth(borderWidth)
        ctx.addPath(ellipse)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func stampAttributes(size: CGFloat) -> [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: max(8, size))]
    }

    /// The area a stamp covers, centered on `center`.
    static func stampBounds(center: CGPoint, symbol: String, size: CGFloat) -> CGRect {
        let measured = (symbol as NSString).size(withAttributes: stampAttributes(size: size))
        return CGRect(
            x: center.x - measured.width * 0.5,
            y: center.y - measured.height * 0.5,
            width: max(8, measured.width),
            height: max(8, measured.height)
        )
    }

    static func drawStamp(ctx: CGContext, center: CGPoint, symbol: String, size: CGFloat) {
        let rect = stampBounds(center: center, symbol: symbol, size: size)
        (symbol as NSString).draw(at: rect.origin, withAttributes: stampAttributes(size: size))
    }

    // MARK: - Local Watermark Renderer

    static func applyWatermark(
        to image: CGImage,
        scale: CGFloat,
        config: AppConfigModel,
        date: Date = Date()
    ) -> CGImage? {
        let rawText = FilenameTemplateFormatter.expandWatermarkText(config.watermark_text, date: date)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawText.isEmpty else { return image }

        let w = image.width
        let h = image.height
        guard w >= 16, h >= 16 else { return image }

        let colorSpace = renderingColorSpace(for: image)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return image }

        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Flip to top-left coordinate space for crisp NSString drawing
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx

        let s = max(1.0, scale)
        let fontSize = max(10.0, CGFloat(config.watermark_font_size) * s)
        let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        let textColor = config.watermark_color.nsColor(opacity: config.watermark_opacity)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0.0, alpha: CGFloat(max(0.15, min(0.55, config.watermark_opacity * 0.75))))
        shadow.shadowOffset = NSSize(width: 0, height: -1.0 * s)
        shadow.shadowBlurRadius = 3.0 * s

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .shadow: shadow
        ]
        let nsText = rawText as NSString
        let sz = nsText.size(withAttributes: attrs)
        let margin = max(14.0 * s, min(CGFloat(w), CGFloat(h)) * 0.03)

        switch config.watermark_position {
        case .topLeft:
            nsText.draw(at: CGPoint(x: margin, y: margin), withAttributes: attrs)
        case .topRight:
            nsText.draw(at: CGPoint(x: max(margin, CGFloat(w) - sz.width - margin), y: margin), withAttributes: attrs)
        case .bottomLeft:
            nsText.draw(at: CGPoint(x: margin, y: max(margin, CGFloat(h) - sz.height - margin)), withAttributes: attrs)
        case .bottomRight:
            nsText.draw(
                at: CGPoint(
                    x: max(margin, CGFloat(w) - sz.width - margin),
                    y: max(margin, CGFloat(h) - sz.height - margin)
                ),
                withAttributes: attrs
            )
        case .center:
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(w) * 0.5, y: CGFloat(h) * 0.5)
            ctx.rotate(by: CGFloat(config.watermark_angle) * .pi / 180.0)
            nsText.draw(at: CGPoint(x: -sz.width * 0.5, y: -sz.height * 0.5), withAttributes: attrs)
            ctx.restoreGState()
        case .tiled:
            ctx.saveGState()
            let angleRad = CGFloat(config.watermark_angle) * .pi / 180.0
            let diag = hypot(CGFloat(w), CGFloat(h))
            ctx.translateBy(x: CGFloat(w) * 0.5, y: CGFloat(h) * 0.5)
            ctx.rotate(by: angleRad)
            let stepX = max(sz.width + 64.0 * s, 140.0 * s)
            let stepY = max(sz.height + 56.0 * s, 96.0 * s)
            let startX = -diag * 0.75
            let endX = diag * 0.75
            let startY = -diag * 0.75
            let endY = diag * 0.75
            var rowIdx = 0
            var y = startY
            while y <= endY {
                let rowShift = (rowIdx % 2 == 0) ? 0.0 : stepX * 0.5
                var x = startX + rowShift
                while x <= endX {
                    nsText.draw(at: CGPoint(x: x, y: y), withAttributes: attrs)
                    x += stepX
                }
                y += stepY
                rowIdx += 1
            }
            ctx.restoreGState()
        }

        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
        return ctx.makeImage() ?? image
    }
}

private extension CGFloat {
    func ceilToInt() -> Int {
        Int(Foundation.ceil(self))
    }
}

/// A rounded rectangle whose corner radius is held to half its shorter side. CGPath stops the
/// app when a corner does not fit, which tiny images (a 16 px icon) and very tall ones (a long
/// scrolling capture in a device frame) would otherwise reach.
func clampedRoundedPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    let box = rect.standardized
    let limit = max(0, min(box.width, box.height) * 0.5)
    let corner = radius.isFinite ? min(max(0, radius), limit) : 0
    return CGPath(roundedRect: box, cornerWidth: corner, cornerHeight: corner, transform: nil)
}
