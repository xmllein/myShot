import AppKit

/// Centralized provider for myShot's unified application icon across the menu bar and in-app UI.
enum AppBrandIcon {
    /// Loads the app's macOS bundle icon (`AppIcon.icns`), falling back to `NSApp.applicationIconImage` when bundled.
    static func appIcon() -> NSImage? {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        if Bundle.main.bundlePath.hasSuffix(".app"),
           let image = NSApplication.shared.applicationIconImage {
            return image
        }
        return nil
    }

    /// Renders a solid monochrome template version of myShot's AppIcon for the macOS menu bar.
    /// Draws a 15pt rounded squircle inside an 18pt canvas with punched-out corner viewfinder
    /// brackets and camera lens ring around a solid lens core (`isTemplate = true`), keeping
    /// close fidelity to `AppIcon` while matching the solid weight of native macOS menu bar icons.
    static func menuBarIcon(pointSize: CGFloat = 18) -> NSImage {
        let size = NSSize(width: pointSize, height: pointSize)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            let scale = min(rect.width, rect.height) / 18.0
            let ox = rect.midX - 9.0 * scale
            let oy = rect.midY - 9.0 * scale
            func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
                NSPoint(x: ox + x * scale, y: oy + y * scale)
            }
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
                NSRect(x: ox + x * scale, y: oy + y * scale, width: w * scale, height: h * scale)
            }

            cg.saveGState()
            cg.beginTransparencyLayer(auxiliaryInfo: nil)

            // 1. Solid rounded squircle matching AppIcon's outer silhouette.
            NSColor.black.setFill()
            NSBezierPath(
                roundedRect: r(1.5, 1.5, 15.0, 15.0),
                xRadius: 3.8 * scale,
                yRadius: 3.8 * scale
            ).fill()

            // 2. Punched-out corner viewfinder brackets and circular lens opening.
            cg.setBlendMode(.clear)
            let minC: CGFloat = 3.85
            let maxC: CGFloat = 14.15
            let arm: CGFloat = 2.75
            let brackets = NSBezierPath()
            brackets.lineWidth = 1.3 * scale
            brackets.lineCapStyle = .round
            brackets.lineJoinStyle = .round

            let corners: [(NSPoint, NSPoint, NSPoint)] = [
                (pt(minC + arm, minC), pt(minC, minC), pt(minC, minC + arm)),
                (pt(maxC - arm, minC), pt(maxC, minC), pt(maxC, minC + arm)),
                (pt(minC + arm, maxC), pt(minC, maxC), pt(minC, maxC - arm)),
                (pt(maxC - arm, maxC), pt(maxC, maxC), pt(maxC, maxC - arm))
            ]
            for (start, corner, end) in corners {
                brackets.move(to: start)
                brackets.appendArc(from: corner, to: end, radius: 1.4 * scale)
                brackets.line(to: end)
            }
            brackets.stroke()

            NSBezierPath(ovalIn: r(5.8, 5.8, 6.4, 6.4)).fill()

            // 3. Solid center camera lens core.
            cg.setBlendMode(.normal)
            NSColor.black.setFill()
            NSBezierPath(ovalIn: r(7.35, 7.35, 3.3, 3.3)).fill()

            cg.endTransparencyLayer()
            cg.restoreGState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "myShot"
        return image
    }
}
