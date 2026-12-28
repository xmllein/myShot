import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ClipboardService {
    /// Serial queue for file exports: encoding a full-resolution image can take long enough to
    /// stall the UI, and a serial queue keeps unique-filename checks free of races.
    private static let saveQueue = DispatchQueue(label: "io.myshot.export.save", qos: .userInitiated)

    /// Returns whether the image is on the clipboard now. One that cannot be encoded (out of
    /// memory for a very long capture, say) leaves what was there before.
    static func copyImage(_ cgImage: CGImage, scaleFactor: CGFloat = 2.0, to pb: NSPasteboard = .general) -> Bool {
        let rep = NSBitmapImageRep(cgImage: cgImage)
        let logicalSize = NSSize(
            width: CGFloat(cgImage.width) / max(1.0, scaleFactor),
            height: CGFloat(cgImage.height) / max(1.0, scaleFactor)
        )
        rep.size = logicalSize

        let pngData = rep.representation(using: .png, properties: [:])
        let tiffData = rep.tiffRepresentation
        guard pngData != nil || tiffData != nil else { return false }
        pb.clearContents()
        var ok = false
        if let pngData, pb.setData(pngData, forType: .png) { ok = true }
        if let tiffData, pb.setData(tiffData, forType: .tiff) { ok = true }
        return ok
    }

    struct ClipboardImage {
        let image: CGImage
        /// Pixels per point when it is a Retina capture; nil when the image does not say.
        let captureScale: CGFloat?

        init?(_ source: NSImage) {
            guard let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            image = cg
            captureScale = ImageFileLoader.captureScale(pixelWidth: cg.width, pointWidth: source.size.width)
        }
    }

    static func readImage() -> ClipboardImage? {
        let pb = NSPasteboard.general
        // An image file copied in Finder: use the file itself. Finder also puts the file's icon
        // on the pasteboard as an image, which the checks below would otherwise pick up.
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier]
        ]) as? [URL],
           let url = urls.first,
           // NSImage applies the EXIF orientation of photos; a raw CGImageSource would not.
           let img = NSImage(contentsOf: url),
           let found = ClipboardImage(img) {
            return found
        }
        if let data = pb.data(forType: .png), let img = NSImage(data: data),
           let found = ClipboardImage(img) {
            return found
        }
        if let imgs = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let first = imgs.first,
           let found = ClipboardImage(first) {
            return found
        }
        return nil
    }

    /// Returns whether the text is on the clipboard now.
    static func copyText(_ text: String, to pb: NSPasteboard = .general) -> Bool {
        pb.clearContents()
        return pb.setString(text, forType: .string)
    }

    static func saveImage(
        _ cgImage: CGImage,
        directory: String,
        format: ImageFormatModel,
        filenameTemplate: String = FilenameTemplateFormatter.defaultTemplate,
        appName: String? = nil,
        lossyQuality: Double = 0.9,
        scaleFactor: CGFloat = 1
    ) -> URL? {
        SecurityScopedFolderAccess.shared.withAccess(toDirectory: directory) {
            let dirURL = URL(fileURLWithPath: directory, isDirectory: true)
            try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

            // Extension and encoder come from the same resolved format, so a WebP choice on a Mac
            // without a WebP encoder produces a real .png file instead of PNG bytes named .webp.
            let resolved = format.effectiveFormat
            let fileURL = FilenameTemplateFormatter.uniqueFileURL(
                in: dirURL,
                template: filenameTemplate,
                width: cgImage.width,
                height: cgImage.height,
                appName: appName,
                fileExtension: resolved.fileExtension
            )

            return writeImage(cgImage, to: fileURL, format: resolved, lossyQuality: lossyQuality, scaleFactor: scaleFactor) ? fileURL : nil
        }
    }

    /// The format a file name asks for by its extension, or nil when it names none myShot writes.
    static func format(forFileURL url: URL) -> ImageFormatModel? {
        let ext = url.pathExtension.lowercased()
        let named: ImageFormatModel? = ext == "jpeg"
            ? .Jpeg
            : ImageFormatModel.allCases.first(where: { $0.fileExtension == ext })
        return named?.effectiveFormat
    }

    /// Encodes `cgImage` as `format` into `fileURL`, replacing any file there.
    /// - Parameter scaleFactor: pixels per point of the capture. Above 1 it is written as the
    ///   resolution (144 dpi at 2×, as macOS screenshots are), so Preview, Keynote, Pages and
    ///   Word open the image at the size it had on screen rather than twice that.
    @discardableResult
    static func writeImage(
        _ cgImage: CGImage,
        to fileURL: URL,
        format: ImageFormatModel,
        lossyQuality: Double,
        scaleFactor: CGFloat = 1
    ) -> Bool {
        let resolved = format.effectiveFormat
        // JPEG has no alpha channel: transparent pixels (rounded corners, shadows, transparent
        // beautify backgrounds) would be written as black, so composite onto white first.
        let encodedImage = resolved == .Jpeg ? (flattenedOntoWhite(cgImage) ?? cgImage) : cgImage

        guard let dest = CGImageDestinationCreateWithURL(fileURL as CFURL, resolved.utTypeIdentifier as CFString, 1, nil) else {
            return false
        }
        var properties: [CFString: Any] = [:]
        // PNG is lossless; JPEG and WebP take the quality chosen in Settings.
        if resolved != .Png {
            properties[kCGImageDestinationLossyCompressionQuality] = min(1, max(0.1, lossyQuality))
        }
        if scaleFactor > 1, scaleFactor.isFinite {
            let dpi = Double(72 * scaleFactor)
            properties[kCGImagePropertyDPIWidth] = dpi
            properties[kCGImagePropertyDPIHeight] = dpi
        }
        CGImageDestinationAddImage(dest, encodedImage, properties.isEmpty ? nil : properties as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }

    /// Writes to a file the user chose (Save As), in the format its extension names, or
    /// `fallbackFormat` when it names none. `completion` runs on the main queue.
    static func writeImageInBackground(
        _ cgImage: CGImage,
        to fileURL: URL,
        fallbackFormat: ImageFormatModel,
        lossyQuality: Double,
        scaleFactor: CGFloat = 1,
        completion: @escaping (Bool) -> Void
    ) {
        saveQueue.async {
            let format = self.format(forFileURL: fileURL) ?? fallbackFormat
            let ok = writeImage(cgImage, to: fileURL, format: format, lossyQuality: lossyQuality, scaleFactor: scaleFactor)
            handoff.send {
                completion(ok)
            }
        }
    }

    /// Same as `saveImage`, but encodes and writes on a background queue and calls `completion`
    /// on the main queue with the saved file URL, or nil on failure.
    static func saveImageInBackground(
        _ cgImage: CGImage,
        directory: String,
        format: ImageFormatModel,
        filenameTemplate: String = FilenameTemplateFormatter.defaultTemplate,
        appName: String? = nil,
        lossyQuality: Double = 0.9,
        scaleFactor: CGFloat = 1,
        completion: @escaping (URL?) -> Void
    ) {
        saveQueue.async {
            let url = saveImage(
                cgImage,
                directory: directory,
                format: format,
                filenameTemplate: filenameTemplate,
                appName: appName,
                lossyQuality: lossyQuality,
                scaleFactor: scaleFactor
            )
            handoff.send {
                completion(url)
            }
        }
    }

    /// Brings finished exports back to the main queue.
    private static let handoff = MainQueueHandoff()

    /// Main queue only. Blocks until queued exports are written and what follows them (adding the
    /// capture to history, say) is done; call before the process exits.
    static func waitForPendingSaves() {
        saveQueue.sync {}
        handoff.runWaiting()
    }

    /// Returns an opaque copy of `image` composited over white, or `image` itself if it has no alpha.
    static func flattenedOntoWhite(_ image: CGImage) -> CGImage? {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return image
        default:
            break
        }
        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let space = (image.colorSpace?.model == .rgb) ? (image.colorSpace ?? srgb) : srgb
        guard let ctx = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return nil
        }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(rect)
        ctx.draw(image, in: rect)
        return ctx.makeImage()
    }
}
