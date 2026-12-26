import AppKit
import CoreGraphics
import Foundation

extension AnnotationItem {
    var toolKind: AnnotationToolKind {
        switch self {
        case .rect: return .rect
        case .ellipse: return .ellipse
        case .arrow: return .arrow
        case .freehand: return .freehand
        case .mosaic: return .mosaic
        case .highlight: return .highlight
        case .text: return .text
        case .counter: return .counter
        case .line: return .line
        case .ruler: return .ruler
        case .spotlight: return .spotlight
        case .magnifier: return .magnifier
        case .stamp: return .stamp
        }
    }

    /// Whether the selected annotation shows eight resize handles around its box. Arrows, lines,
    /// and rulers are changed by their ends instead, and a step number keeps its size.
    var hasResizeHandles: Bool {
        switch self {
        case .rect, .ellipse, .mosaic, .highlight, .freehand, .text, .spotlight, .magnifier, .stamp:
            return true
        case .arrow, .line, .ruler, .counter:
            return false
        }
    }

    /// The two ends of an arrow, line, or ruler, which are moved one at a time; nil for other kinds.
    var endpoints: (start: CGPoint, end: CGPoint)? {
        switch self {
        case let .arrow(start, end, _), let .line(start, end, _), let .ruler(start, end, _, _):
            return (CGPoint(x: CGFloat(start.x), y: CGFloat(start.y)), CGPoint(x: CGFloat(end.x), y: CGFloat(end.y)))
        default:
            return nil
        }
    }

    /// The same arrow, line, or ruler with new ends; any other kind is returned unchanged.
    func withEndpoints(start: CGPoint, end: CGPoint) -> AnnotationItem {
        let s = FfiPoint(x: Float(start.x), y: Float(start.y))
        let e = FfiPoint(x: Float(end.x), y: Float(end.y))
        switch self {
        case let .arrow(_, _, style): return .arrow(start: s, end: e, style: style)
        case let .line(_, _, style): return .line(start: s, end: e, style: style)
        case let .ruler(_, _, style, pxPerPt): return .ruler(start: s, end: e, style: style, px_per_pt: pxPerPt)
        default: return self
        }
    }

    var boundingBox: CGRect {
        switch self {
        case let .rect(r, _, _),
             let .ellipse(r, _),
             let .mosaic(r, _, _, _),
             let .highlight(r, _),
             let .spotlight(r, _),
             let .magnifier(r, _, _):
            return CGRect(
                x: CGFloat(min(r.min.x, r.max.x)),
                y: CGFloat(min(r.min.y, r.max.y)),
                width: CGFloat(abs(r.max.x - r.min.x)),
                height: CGFloat(abs(r.max.y - r.min.y))
            )
        case let .arrow(start, end, _), let .line(start, end, _), let .ruler(start, end, _, _):
            let minX = CGFloat(min(start.x, end.x))
            let minY = CGFloat(min(start.y, end.y))
            let maxX = CGFloat(max(start.x, end.x))
            let maxY = CGFloat(max(start.y, end.y))
            return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
        case let .freehand(points, _):
            guard let first = points.first else { return .zero }
            var minX = CGFloat(first.x)
            var minY = CGFloat(first.y)
            var maxX = minX
            var maxY = minY
            for p in points.dropFirst() {
                minX = min(minX, CGFloat(p.x))
                minY = min(minY, CGFloat(p.y))
                maxX = max(maxX, CGFloat(p.x))
                maxY = max(maxY, CGFloat(p.y))
            }
            return CGRect(x: minX, y: minY, width: max(8, maxX - minX), height: max(8, maxY - minY))
        case let .text(pos, content, style):
            let fontSize = max(ImageExportEngine.minimumDrawnTextSize, CGFloat(style.font_size))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: ImageExportEngine.annotationFont(size: fontSize, style: style)
            ]
            let measured = (content as NSString).size(withAttributes: attrs)
            let padX: CGFloat = style.text_background ? 8.0 : 4.0
            let padY: CGFloat = style.text_background ? 4.0 : 2.0
            return CGRect(
                x: CGFloat(pos.x) - padX,
                y: CGFloat(pos.y) - padY,
                width: max(24, measured.width + padX * 2),
                height: max(18, measured.height + padY * 2)
            )
        case let .counter(pos, _, _):
            return CGRect(x: CGFloat(pos.x) - 13, y: CGFloat(pos.y) - 13, width: 26, height: 26)
        case let .stamp(pos, symbol, size):
            return ImageExportEngine.stampBounds(
                center: CGPoint(x: CGFloat(pos.x), y: CGFloat(pos.y)),
                symbol: symbol,
                size: CGFloat(size)
            )
        }
    }

    /// `scale` is the size annotations are drawn at, below 1 while editing an image shown smaller.
    func hitTest(at pt: CGPoint, preferInterior: Bool = true, scale: CGFloat = 1) -> Bool {
        switch self {
        case let .rect(r, style, _):
            let rect = CGRect(
                x: CGFloat(min(r.min.x, r.max.x)),
                y: CGFloat(min(r.min.y, r.max.y)),
                width: CGFloat(abs(r.max.x - r.min.x)),
                height: CGFloat(abs(r.max.y - r.min.y))
            )
            let tol = max(8.0, CGFloat(style.stroke_width) * 0.5 + 5.0)
            let outer = rect.insetBy(dx: -tol, dy: -tol)
            guard outer.contains(pt) else { return false }
            if preferInterior { return true }
            let inner = rect.insetBy(dx: tol, dy: tol)
            return inner.isNull || inner.width <= 0 || inner.height <= 0 || !inner.contains(pt)

        case let .ellipse(r, style):
            let rect = CGRect(
                x: CGFloat(min(r.min.x, r.max.x)),
                y: CGFloat(min(r.min.y, r.max.y)),
                width: CGFloat(abs(r.max.x - r.min.x)),
                height: CGFloat(abs(r.max.y - r.min.y))
            )
            let tol = max(8.0, CGFloat(style.stroke_width) * 0.5 + 5.0)
            guard rect.insetBy(dx: -tol, dy: -tol).contains(pt) else { return false }
            let rx = max(1.0, rect.width * 0.5)
            let ry = max(1.0, rect.height * 0.5)
            let dx = pt.x - rect.midX
            let dy = pt.y - rect.midY
            let norm = (dx * dx) / (rx * rx) + (dy * dy) / (ry * ry)
            if preferInterior {
                return norm <= 1.35
            }
            let innerRx = max(1.0, rx - tol)
            let innerRy = max(1.0, ry - tol)
            let outerRx = rx + tol
            let outerRy = ry + tol
            let inOuter = (dx * dx) / (outerRx * outerRx) + (dy * dy) / (outerRy * outerRy) <= 1.0
            let inInner = (dx * dx) / (innerRx * innerRx) + (dy * dy) / (innerRy * innerRy) < 1.0
            return inOuter && !inInner

        case let .arrow(start, end, style):
            return ImageExportEngine.hitTestArrow(
                point: pt,
                start: CGPoint(x: CGFloat(start.x), y: CGFloat(start.y)),
                end: CGPoint(x: CGFloat(end.x), y: CGFloat(end.y)),
                strokeWidth: CGFloat(style.stroke_width),
                curved: style.curved_arrow,
                scale: scale
            )

        case let .line(start, end, style), let .ruler(start, end, style, _):
            let tol = max(9.0, CGFloat(style.stroke_width) * 0.8 + 5.0)
            return AnnotationItem.distanceFromPointToSegment(
                pt,
                CGPoint(x: CGFloat(start.x), y: CGFloat(start.y)),
                CGPoint(x: CGFloat(end.x), y: CGFloat(end.y))
            ) <= tol

        case .spotlight:
            // Only its edge: the clear area holds what the other annotations point at, and a click
            // there should reach them.
            let rect = boundingBox
            guard rect.insetBy(dx: -8, dy: -8).contains(pt) else { return false }
            let inner = rect.insetBy(dx: 8, dy: 8)
            return inner.isNull || inner.width <= 0 || inner.height <= 0 || !inner.contains(pt)

        case .magnifier:
            let rect = boundingBox
            let rx = max(1.0, rect.width * 0.5)
            let ry = max(1.0, rect.height * 0.5)
            let dx = pt.x - rect.midX
            let dy = pt.y - rect.midY
            return (dx * dx) / (rx * rx) + (dy * dy) / (ry * ry) <= 1.15

        case .stamp:
            return boundingBox.insetBy(dx: -4, dy: -4).contains(pt)

        case let .freehand(points, style):
            guard points.count >= 2 else { return false }
            let tol = max(9.0, CGFloat(style.stroke_width) * 0.8 + 5.0)
            guard boundingBox.insetBy(dx: -tol, dy: -tol).contains(pt) else { return false }
            for i in 0..<(points.count - 1) {
                let a = CGPoint(x: CGFloat(points[i].x), y: CGFloat(points[i].y))
                let b = CGPoint(x: CGFloat(points[i + 1].x), y: CGFloat(points[i + 1].y))
                if AnnotationItem.distanceFromPointToSegment(pt, a, b) <= tol {
                    return true
                }
            }
            return false

        case let .mosaic(r, _, _, _):
            let rect = CGRect(
                x: CGFloat(min(r.min.x, r.max.x)),
                y: CGFloat(min(r.min.y, r.max.y)),
                width: CGFloat(abs(r.max.x - r.min.x)),
                height: CGFloat(abs(r.max.y - r.min.y))
            )
            return rect.contains(pt)

        case let .highlight(r, _):
            let rect = CGRect(
                x: CGFloat(min(r.min.x, r.max.x)),
                y: CGFloat(min(r.min.y, r.max.y)),
                width: CGFloat(abs(r.max.x - r.min.x)),
                height: CGFloat(abs(r.max.y - r.min.y))
            )
            return rect.contains(pt)

        case .text:
            return boundingBox.insetBy(dx: -4, dy: -4).contains(pt)

        case let .counter(pos, _, _):
            return hypot(pt.x - CGFloat(pos.x), pt.y - CGFloat(pos.y)) <= 16.0
        }
    }

    func translated(dx: CGFloat, dy: CGFloat) -> AnnotationItem {
        let fdx = Float(dx)
        let fdy = Float(dy)
        let shiftPt: (FfiPoint) -> FfiPoint = { FfiPoint(x: $0.x + fdx, y: $0.y + fdy) }
        let shiftRect: (FfiRect) -> FfiRect = { FfiRect(min: shiftPt($0.min), max: shiftPt($0.max)) }

        switch self {
        case let .rect(r, style, cr):
            return .rect(rect: shiftRect(r), style: style, corner_radius: cr)
        case let .ellipse(r, style):
            return .ellipse(rect: shiftRect(r), style: style)
        case let .arrow(start, end, style):
            return .arrow(start: shiftPt(start), end: shiftPt(end), style: style)
        case let .freehand(points, style):
            return .freehand(points: points.map(shiftPt), style: style)
        case let .mosaic(r, blockSize, mode, opacity):
            return .mosaic(rect: shiftRect(r), block_size: blockSize, mode: mode, opacity: opacity)
        case let .highlight(r, color):
            return .highlight(rect: shiftRect(r), color: color)
        case let .text(pos, content, style):
            return .text(position: shiftPt(pos), content: content, style: style)
        case let .counter(pos, number, style):
            return .counter(position: shiftPt(pos), number: number, style: style)
        case let .line(start, end, style):
            return .line(start: shiftPt(start), end: shiftPt(end), style: style)
        case let .ruler(start, end, style, pxPerPt):
            return .ruler(start: shiftPt(start), end: shiftPt(end), style: style, px_per_pt: pxPerPt)
        case let .spotlight(r, dim):
            return .spotlight(rect: shiftRect(r), dim: dim)
        case let .magnifier(r, zoom, style):
            return .magnifier(rect: shiftRect(r), zoom: zoom, style: style)
        case let .stamp(pos, symbol, size):
            return .stamp(position: shiftPt(pos), symbol: symbol, size: size)
        }
    }

    /// How far an annotation with the bounding box `box` moves when it is dragged by `delta`: it
    /// stays inside `area`, or, when it is larger, keeps covering it. One that already sticks out
    /// can stay where it is, so it never jumps at the first movement.
    static func limitedMove(_ delta: CGVector, of box: CGRect, within area: CGRect) -> CGVector {
        func limited(_ value: CGFloat, _ toMinEdge: CGFloat, _ toMaxEdge: CGFloat) -> CGFloat {
            max(min(toMinEdge, toMaxEdge, 0), min(max(toMinEdge, toMaxEdge, 0), value))
        }
        return CGVector(
            dx: limited(delta.dx, area.minX - box.minX, area.maxX - box.maxX),
            dy: limited(delta.dy, area.minY - box.minY, area.maxY - box.maxY)
        )
    }

    /// The annotation after one of its handles was dragged. Text and stamps have one size, which
    /// every handle changes: those at the sides by the width, the others by the height. The edges
    /// that were not dragged stay where they are.
    /// - Parameter scale: the size annotations are drawn at, below 1 while editing an image shown
    ///   smaller. The limits for text and stamp sizes are for the image itself.
    func resized(from oldRect: CGRect, to newRect: CGRect, scale: CGFloat = 1) -> AnnotationItem {
        /// Keeps a size within `range`, or no further outside it than it already is.
        func limited(_ size: Float, to range: ClosedRange<Float>, current: Float) -> Float {
            let lower = min(range.lowerBound * Float(scale), current)
            let upper = max(range.upperBound * Float(scale), current)
            return max(lower, min(upper, size))
        }
        /// How much larger the size becomes. `smallest` keeps a tiny box from exploding.
        func factor(smallest: CGFloat) -> CGFloat {
            let onlyWidthChanged = abs(newRect.height - oldRect.height) < 0.01
                && abs(newRect.width - oldRect.width) >= 0.01
            return onlyWidthChanged
                ? newRect.width / max(smallest, oldRect.width)
                : newRect.height / max(smallest, oldRect.height)
        }
        /// The item at its new size, moved so that the edges opposite the dragged ones stay put.
        func anchored(_ item: AnnotationItem) -> AnnotationItem {
            let box = item.boundingBox
            let draggedLeft = abs(newRect.minX - oldRect.minX) >= 0.01
            let draggedTop = abs(newRect.minY - oldRect.minY) >= 0.01
            return item.translated(
                dx: draggedLeft ? newRect.maxX - box.maxX : newRect.minX - box.minX,
                dy: draggedTop ? newRect.maxY - box.maxY : newRect.minY - box.minY
            )
        }
        let newFfiRect = FfiRect(
            min: FfiPoint(x: Float(newRect.minX), y: Float(newRect.minY)),
            max: FfiPoint(x: Float(newRect.maxX), y: Float(newRect.maxY))
        )
        switch self {
        case let .rect(_, style, cr):
            return .rect(rect: newFfiRect, style: style, corner_radius: cr)
        case let .ellipse(_, style):
            return .ellipse(rect: newFfiRect, style: style)
        case let .mosaic(_, blockSize, mode, opacity):
            return .mosaic(rect: newFfiRect, block_size: blockSize, mode: mode, opacity: opacity)
        case let .highlight(_, color):
            return .highlight(rect: newFfiRect, color: color)
        case let .freehand(points, style):
            let oldW = max(1.0, oldRect.width)
            let oldH = max(1.0, oldRect.height)
            let scaled = points.map { pt -> FfiPoint in
                let nx = (CGFloat(pt.x) - oldRect.minX) / oldW
                let ny = (CGFloat(pt.y) - oldRect.minY) / oldH
                return FfiPoint(
                    x: Float(newRect.minX + nx * newRect.width),
                    y: Float(newRect.minY + ny * newRect.height)
                )
            }
            return .freehand(points: scaled, style: style)
        case let .text(position, content, style):
            var updated = style
            updated.font_size = limited(
                Float(CGFloat(style.font_size) * factor(smallest: 12)),
                to: AnnotationStyleMemory.fontSizeRange,
                current: style.font_size
            )
            return anchored(.text(position: position, content: content, style: updated))
        case let .spotlight(_, dim):
            return .spotlight(rect: newFfiRect, dim: dim)
        case let .magnifier(_, zoom, style):
            return .magnifier(rect: newFfiRect, zoom: zoom, style: style)
        case let .stamp(position, symbol, size):
            return anchored(.stamp(
                position: position,
                symbol: symbol,
                size: limited(
                    Float(CGFloat(size) * factor(smallest: 8)),
                    to: AnnotationStyleMemory.stampSizeRange,
                    current: size
                )
            ))
        case .arrow, .counter, .line, .ruler:
            return self
        }
    }

    private static func distanceFromPointToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lenSq = dx * dx + dy * dy
        if lenSq < 0.0001 {
            return hypot(p.x - a.x, p.y - a.y)
        }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }
}
