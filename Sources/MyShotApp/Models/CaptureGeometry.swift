import CoreGraphics

/// Detects display changes (unplugged, resized, rearranged) that a capture session did not plan for.
enum DisplayLayout {
    /// The displays in `expected` (their CoreGraphics bounds when the session began) that are gone
    /// from `current` or whose bounds differ now.
    static func changedDisplays(
        expected: [CGDirectDisplayID: CGRect],
        current: [CGDirectDisplayID: CGRect]
    ) -> Set<CGDirectDisplayID> {
        Set(expected.compactMap { id, bounds in
            current[id] == bounds ? nil : id
        })
    }

    /// Whether enough of `area` (in the display's own top-left coordinates) to select is still on
    /// the display it was captured from.
    static func shows(_ area: CGRect, onDisplay id: CGDirectDisplayID, current: [CGDirectDisplayID: CGRect]) -> Bool {
        guard let bounds = current[id] else { return false }
        let visible = area.intersection(CGRect(origin: .zero, size: bounds.size))
        return !visible.isNull && visible.width >= 4 && visible.height >= 4
    }

    /// The captured display whose overlay gets the keys: the one with the selection, else the one
    /// under the pointer, else any.
    static func keyDisplay(
        selected: CGDirectDisplayID?,
        pointer: CGDirectDisplayID,
        captured: [CGDirectDisplayID]
    ) -> CGDirectDisplayID? {
        if let selected, captured.contains(selected) { return selected }
        return captured.contains(pointer) ? pointer : captured.first
    }
}

/// Conversion between a display's logical (point) coordinates and the pixel coordinates of its
/// captured image. Both use a top-left origin. On Retina displays one point covers several pixels,
/// and the factor is taken from the actual image size rather than `backingScaleFactor`, because
/// ScreenCaptureKit may return a different resolution than the screen reports.
struct CaptureGeometry: Equatable {
    let scaleX: CGFloat
    let scaleY: CGFloat
    let imageWidth: Int
    let imageHeight: Int

    init(imageWidth: Int, imageHeight: Int, logicalSize: CGSize) {
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.scaleX = CGFloat(imageWidth) / max(1.0, logicalSize.width)
        self.scaleY = CGFloat(imageHeight) / max(1.0, logicalSize.height)
    }

    init(image: CGImage, logicalSize: CGSize) {
        self.init(imageWidth: image.width, imageHeight: image.height, logicalSize: logicalSize)
    }

    var averageScale: CGFloat {
        (scaleX + scaleY) * 0.5
    }

    /// The image pixel under logical point `point`, clamped to the image.
    func clampedPixel(for point: CGPoint) -> (x: Int, y: Int) {
        let x = Int((point.x * scaleX).rounded())
        let y = Int((point.y * scaleY).rounded())
        return (max(0, min(imageWidth - 1, x)), max(0, min(imageHeight - 1, y)))
    }

    /// `logical` scaled to image pixels, unrounded and unclamped.
    func pixelRect(for logical: CGRect) -> CGRect {
        CGRect(
            x: logical.minX * scaleX,
            y: logical.minY * scaleY,
            width: logical.width * scaleX,
            height: logical.height * scaleY
        )
    }

    /// `pixelRect` rounded to whole pixels, with the origin kept inside the image and the size at
    /// least one pixel and no larger than what remains to the right of / below the origin.
    func clampedPixelRect(for logical: CGRect) -> CGRect {
        let px = pixelRect(for: logical)
        let x = px.origin.x.rounded()
        let y = px.origin.y.rounded()
        let width = CGFloat(imageWidth)
        let height = CGFloat(imageHeight)
        return CGRect(
            x: max(0, min(x, width - 1)),
            y: max(0, min(y, height - 1)),
            width: max(1, min(px.width.rounded(), width - max(0, x))),
            height: max(1, min(px.height.rounded(), height - max(0, y)))
        )
    }
}
