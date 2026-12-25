import AppKit
import UniformTypeIdentifiers

/// Reads an image file to annotate or pin: one chosen with *Open Image…* in the menu bar menu, or
/// opened with myShot from Finder.
enum ImageFileLoader {
    struct LoadedImage {
        let image: CGImage
        /// Pixels per point, from the file's resolution: 2 for a Retina capture saved at 144 dpi,
        /// 1 for an image that does not say.
        let pixelsPerPoint: CGFloat
    }

    /// Whether `url` is a file myShot can open as an image.
    static func isImageFile(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        if let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType {
            return type.conforms(to: .image)
        }
        return UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }

    static func load(_ url: URL) -> LoadedImage? {
        // NSImage applies the EXIF orientation of photos; a raw CGImageSource would not.
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return LoadedImage(
            image: cgImage,
            pixelsPerPoint: pixelsPerPoint(pixelWidth: cgImage.width, pointWidth: image.size.width)
        )
    }

    /// The scale of a Retina capture (2 or 3), told by its resolution of 144 or 216 dpi; nil for any
    /// other image. Photos and scans say 240 or 300 dpi, which is meant for printing.
    static func captureScale(pixelWidth: Int, pointWidth: CGFloat) -> CGFloat? {
        guard pixelWidth > 0, pointWidth > 0 else { return nil }
        // Points are rounded in some files, which matters most in small images.
        let tolerance = max(0.01, 1 / pointWidth)
        let ratio = CGFloat(pixelWidth) / pointWidth
        return [2, 3].first { abs(ratio - $0) <= tolerance }
    }

    /// The file's pixels per point, to the nearest half, between 1 and 3. NSImage sizes a file in
    /// points from its resolution (72 dpi is one pixel per point).
    static func pixelsPerPoint(pixelWidth: Int, pointWidth: CGFloat) -> CGFloat {
        guard pixelWidth > 0, pointWidth > 0 else { return 1 }
        let ratio = CGFloat(pixelWidth) / pointWidth
        guard ratio.isFinite else { return 1 }
        return min(3, max(1, (ratio * 2).rounded() / 2))
    }
}
