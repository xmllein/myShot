import CoreGraphics
import Foundation

/// The outline of a window, read from an image of that window alone (transparent outside its
/// rounded corners), as a mask for a capture of the window taken from the whole screen.
///
/// Only the corners take the window's transparency; elsewhere the mask is opaque. A window with
/// a see-through background (a translucent terminal, say) then still keeps the desktop that the
/// screen capture shows behind it, and its corners are scaled against that background's alpha.
enum WindowShapeMask {
    /// How far from each corner, in points, the window's outline is followed. macOS window
    /// corners are 10–26 pt; the rest of every edge is straight.
    static let cornerReachPoints: CGFloat = 40

    /// - Parameters:
    ///   - windowImage: the window alone, covering `windowRect`.
    ///   - windowRect: the whole window, in the same top-left coordinates as `cropRect`.
    ///   - cropRect: the part of the window that was captured (the window can reach past the
    ///     display's edge).
    ///   - scale: pixels per point of the capture.
    /// - Returns: a white image with alpha, `cropRect` in size, to draw with
    ///   `CGBlendMode.destinationIn` over the capture; nil when the window image is mostly
    ///   transparent, which means it could not be read.
    static func make(windowImage: CGImage, windowRect: CGRect, cropRect: CGRect, scale: CGFloat) -> CGImage? {
        let width = Int((cropRect.width * scale).rounded())
        let height = Int((cropRect.height * scale).rounded())
        guard width >= 2, height >= 2, windowRect.width > 0, windowRect.height > 0 else { return nil }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let bytesPerRow = width * 4
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        // Top-left points to the context's bottom-left pixels.
        let drawRect = CGRect(
            x: (windowRect.minX - cropRect.minX) * scale,
            y: CGFloat(height) - (windowRect.maxY - cropRect.minY) * scale,
            width: windowRect.width * scale,
            height: windowRect.height * scale
        )
        ctx.interpolationQuality = .high
        ctx.draw(windowImage, in: drawRect)
        guard let data = ctx.data else { return nil }
        let window = data.bindMemory(to: UInt8.self, capacity: bytesPerRow * height)
        func alpha(_ x: Int, _ y: Int) -> Int { Int(window[y * bytesPerRow + x * 4 + 3]) }

        // The window's own alpha, from the middle third of the capture: 255 for an ordinary window.
        var samples: [Int] = []
        let grid = 9
        for gy in 1...grid {
            for gx in 1...grid {
                let x = min(width - 1, width * (grid + 1 + gx) / (3 * (grid + 1)))
                let y = min(height - 1, height * (grid + 1 + gy) / (3 * (grid + 1)))
                samples.append(alpha(x, y))
            }
        }
        samples.sort()
        let reference = samples[samples.count / 2]
        guard reference >= 32 else { return nil }

        let reach = max(1, min(Int((cornerReachPoints * scale).rounded()), width / 2, height / 2))
        var out = [UInt8](repeating: 255, count: bytesPerRow * height)
        for y in 0..<height where y < reach || y >= height - reach {
            for x in 0..<width where x < reach || x >= width - reach {
                let value = UInt8(min(255, alpha(x, y) * 255 / reference))
                let i = y * bytesPerRow + x * 4
                // Premultiplied white: every channel equals alpha.
                out[i] = value
                out[i + 1] = value
                out[i + 2] = value
                out[i + 3] = value
            }
        }

        guard let provider = CGDataProvider(data: Data(out) as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    /// `image` with everything outside `mask` made transparent; `mask` is stretched to fit.
    static func apply(_ mask: CGImage, to image: CGImage) -> CGImage? {
        let colorSpace = ImageExportEngine.renderingColorSpace(for: image)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.draw(image, in: rect)
        ctx.setBlendMode(.destinationIn)
        ctx.interpolationQuality = .high
        ctx.draw(mask, in: rect)
        return ctx.makeImage()
    }
}
