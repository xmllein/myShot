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
        }
    }

    var boundingBox: CGRect {
        switch self {
        case let .rect(r, _, _),
             let .ellipse(r, _),
             let .mosaic(r, _, _, _),
             let .highlight(r, _):
            return CGRect(
                x: CGFloat(min(r.min.x, r.max.x)),
                y: CGFloat(min(r.min.y, r.max.y)),
                width: CGFloat(abs(r.max.x - r.min.x)),
                height: CGFloat(abs(r.max.y - r.min.y))
            )
        case let .arrow(start, end, _):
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
            let fontSize = max(12.0, CGFloat(style.font_size))
            let weight: NSFont.Weight = style.text_bold ? .bold : .medium
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: fontSize, weight: weight)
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
        }
    }

    func hitTest(at pt: CGPoint, preferInterior: Bool = true) -> Bool {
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
                curved: style.curved_arrow
            )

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
        }
    }

    func resized(from oldRect: CGRect, to newRect: CGRect) -> AnnotationItem {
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
        case let .text(_, content, style):
            let scaleY = newRect.height / max(12.0, oldRect.height)
            var updated = style
            updated.font_size = max(12.0, min(72.0, Float(CGFloat(style.font_size) * scaleY)))
            let padX: CGFloat = updated.text_background ? 8.0 : 4.0
            let padY: CGFloat = updated.text_background ? 4.0 : 2.0
            return .text(
                position: FfiPoint(x: Float(newRect.minX + padX), y: Float(newRect.minY + padY)),
                content: content,
                style: updated
            )
        case .arrow, .counter:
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
