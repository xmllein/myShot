import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ClipboardService {
    @discardableResult
    static func copyImage(_ cgImage: CGImage, scaleFactor: CGFloat = 2.0) -> Bool {
        let pb = NSPasteboard.general
        pb.clearContents()

        let rep = NSBitmapImageRep(cgImage: cgImage)
        let logicalSize = NSSize(
            width: CGFloat(cgImage.width) / max(1.0, scaleFactor),
            height: CGFloat(cgImage.height) / max(1.0, scaleFactor)
        )
        rep.size = logicalSize

        var ok = false
        if let pngData = rep.representation(using: .png, properties: [:]) {
            ok = pb.setData(pngData, forType: .png)
        }
        if let tiffData = rep.tiffRepresentation {
            pb.setData(tiffData, forType: .tiff)
            ok = true
        }
        return ok
    }

    static func readImage() -> CGImage? {
        let pb = NSPasteboard.general
        if let data = pb.data(forType: .png), let img = NSImage(data: data),
           let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return cg
        }
        if let imgs = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let first = imgs.first,
           let cg = first.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return cg
        }
        return nil
    }

    static func copyText(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    static func saveImage(
        _ cgImage: CGImage,
        directory: String,
        format: ImageFormatModel,
        filenameTemplate: String = FilenameTemplateFormatter.defaultTemplate,
        appName: String? = nil
    ) -> URL? {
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

        guard let dest = CGImageDestinationCreateWithURL(fileURL as CFURL, resolved.utTypeIdentifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }
        return fileURL
    }
}
