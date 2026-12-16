import CoreGraphics
import Foundation

/// Pixel-exact vertical scroll-stitching engine using 2-stage coarse-to-fine grayscale matching
/// on a lower-middle content band (avoiding sticky headers, sticky footers, and scrollbars).
final class ScrollStitchEngine {
    private struct GrayBuffer {
        let width: Int
        let height: Int
        let pixels: [UInt8]
    }

    /// Top portion of frame 0 (up to `cutY`) + each newly revealed `[cutY - dy ..< cutY]` strip.
    private var bodySlices: [CGImage] = []
    private var lastFrame: CGImage?
    private var lastFullGray: GrayBuffer?
    private var lastCoarseGray: GrayBuffer?
    private var cutY: Int = 0

    private(set) var widthPx: Int = 0
    private(set) var totalHeightPx: Int = 0
    private(set) var frameCount: Int = 0

    private let coarseDiv: Int = 4
    let maxTotalHeightPx: Int

    /// The stitched image reached `maxTotalHeightPx`; further frames are ignored.
    var isAtHeightLimit: Bool { frameCount > 0 && totalHeightPx >= maxTotalHeightPx }

    init(maxTotalHeightPx: Int = 26_000) {
        self.maxTotalHeightPx = maxTotalHeightPx
    }

    /// Feed a new cropped frame. Returns `true` if downward scroll was detected and stitched.
    @discardableResult
    func appendFrame(_ frame: CGImage) -> Bool {
        let fw = frame.width
        let fh = frame.height
        guard fw >= 32, fh >= 48 else { return false }

        if bodySlices.isEmpty {
            // Keep the top 82% as the initial body; the bottom 18% is appended from the final frame
            // so sticky footers never repeat in the middle of the stitched image.
            cutY = max(24, Int(Double(fh) * 0.82))
            guard let topSlice = frame.cropping(to: CGRect(x: 0, y: 0, width: fw, height: cutY)),
                  let fullGray = makeGrayStrip(from: frame, scaleDiv: 1),
                  let coarseGray = makeGrayStrip(from: frame, scaleDiv: coarseDiv) else {
                return false
            }
            bodySlices.append(topSlice)
            lastFrame = frame
            lastFullGray = fullGray
            lastCoarseGray = coarseGray
            widthPx = fw
            totalHeightPx = fh
            frameCount = 1
            return true
        }

        guard totalHeightPx < maxTotalHeightPx,
              fw == widthPx,
              let prevFull = lastFullGray,
              let prevCoarse = lastCoarseGray,
              let currFull = makeGrayStrip(from: frame, scaleDiv: 1),
              let currCoarse = makeGrayStrip(from: frame, scaleDiv: coarseDiv),
              prevFull.width == currFull.width,
              prevFull.height == currFull.height,
              prevCoarse.width == currCoarse.width,
              prevCoarse.height == currCoarse.height else {
            return false
        }

        // 1. Check if frame is still stationary (shift == 0) on the middle band
        let bandHFull = max(32, min(140, fh / 4))
        let prevBandTopFull = max(Int(Double(fh) * 0.25), cutY - bandHFull)
        let staticDiff = bandSAD(
            prev: prevFull, prevTop: prevBandTopFull,
            curr: currFull, currTop: prevBandTopFull,
            bandH: bandHFull, strideX: 2, strideY: 2
        )
        if staticDiff < 1.8 {
            return false
        }

        // 2. Coarse search at 1/4 resolution for speed
        let ch = prevCoarse.height
        let bandHCoarse = max(10, bandHFull / coarseDiv)
        let prevBandTopCoarse = min(ch - bandHCoarse - 1, prevBandTopFull / coarseDiv)
        let minTopCoarse = max(0, Int(Double(ch) * 0.05))
        let maxShiftCoarse = prevBandTopCoarse - minTopCoarse
        guard maxShiftCoarse >= 2 else { return false }

        var bestCoarseShift = 0
        var bestCoarseScore = Double.greatestFiniteMagnitude
        for s in 1...maxShiftCoarse {
            let score = bandSAD(
                prev: prevCoarse, prevTop: prevBandTopCoarse,
                curr: currCoarse, currTop: prevBandTopCoarse - s,
                bandH: bandHCoarse, strideX: 1, strideY: 1
            )
            if score < bestCoarseScore {
                bestCoarseScore = score
                bestCoarseShift = s
            }
        }

        guard bestCoarseShift >= 1, bestCoarseScore < 28.0 else {
            return false
        }

        // 3. Fine 1:1 full-resolution refinement around bestCoarseShift * coarseDiv
        let approxShift = bestCoarseShift * coarseDiv
        let lo = max(4, approxShift - coarseDiv * 2)
        let hi = min(prevBandTopFull, approxShift + coarseDiv * 2)
        guard lo <= hi else { return false }

        var bestFineShift = approxShift
        var bestFineScore = Double.greatestFiniteMagnitude
        for dy in lo...hi {
            let score = bandSAD(
                prev: prevFull, prevTop: prevBandTopFull,
                curr: currFull, currTop: prevBandTopFull - dy,
                bandH: bandHFull, strideX: 2, strideY: 2
            )
            if score < bestFineScore {
                bestFineScore = score
                bestFineShift = dy
            }
        }

        // Require confident match and meaningful downward motion
        guard bestFineShift >= 4, bestFineShift < cutY, bestFineScore < 22.0 else {
            return false
        }

        // Extract the exact newly scrolled strip `[cutY - dy ..< cutY]` from the new frame
        let stripRect = CGRect(x: 0, y: cutY - bestFineShift, width: fw, height: bestFineShift)
        guard let strip = frame.cropping(to: stripRect) else {
            return false
        }

        bodySlices.append(strip)
        lastFrame = frame
        lastFullGray = currFull
        lastCoarseGray = currCoarse
        frameCount += 1
        totalHeightPx = bodySlices.reduce(0) { $0 + $1.height } + (fh - cutY)
        return true
    }

    /// Composite all stitched body slices + the bottom tail of the last frame into one crisp CGImage.
    /// With `maxWidth`, the result is scaled down to that width: the live preview is drawn about
    /// 120 pt wide, and composing it at full size would allocate the whole image on every frame.
    func compositeImage(maxWidth: Int? = nil) -> CGImage? {
        guard let last = lastFrame, !bodySlices.isEmpty, widthPx > 0 else { return nil }
        if bodySlices.count == 1 { return last }
        let scale = maxWidth.map { min(1, CGFloat(max(1, $0)) / CGFloat(widthPx)) } ?? 1

        let tailH = max(0, last.height - cutY)
        let tailSlice = tailH > 0 ? last.cropping(to: CGRect(x: 0, y: cutY, width: last.width, height: tailH)) : nil

        var allSlices = bodySlices
        if let tail = tailSlice {
            allSlices.append(tail)
        }
        let finalH = allSlices.reduce(0) { $0 + $1.height }
        guard finalH > 0 else { return last }
        let outW = max(1, Int((CGFloat(widthPx) * scale).rounded()))
        let outH = max(1, Int((CGFloat(finalH) * scale).rounded()))

        let colorSpace = ImageExportEngine.renderingColorSpace(for: last)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return last
        }

        if scale < 1 {
            ctx.interpolationQuality = .medium
        }
        var cursorTop = 0
        for slice in allSlices {
            // Positions are computed in full-size pixels and then scaled, so slices meet exactly.
            let y = CGFloat(finalH - cursorTop - slice.height) * scale
            ctx.draw(slice, in: CGRect(
                x: 0,
                y: y,
                width: CGFloat(slice.width) * scale,
                height: CGFloat(slice.height) * scale
            ))
            cursorTop += slice.height
        }
        return ctx.makeImage()
    }

    /// Build a grayscale buffer from the horizontal center 72% of `image` (ignoring left/right scrollbars).
    private func makeGrayStrip(from image: CGImage, scaleDiv: Int) -> GrayBuffer? {
        let cropX = Int(Double(image.width) * 0.12)
        let cropW = max(24, Int(Double(image.width) * 0.72))
        let centerRect = CGRect(x: cropX, y: 0, width: min(cropW, image.width - cropX), height: image.height)
        guard let cropped = image.cropping(to: centerRect) else { return nil }

        // Cap horizontal width to 180px even at 1:1 vertical resolution so fine matching stays <1.5ms
        let targetW = max(24, min(180, cropped.width / max(1, scaleDiv)))
        let targetH = max(24, cropped.height / max(1, scaleDiv))

        var pixels = [UInt8](repeating: 0, count: targetW * targetH)
        let graySpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &pixels,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: targetW,
            space: graySpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = scaleDiv > 1 ? .low : .none
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        return GrayBuffer(width: targetW, height: targetH, pixels: pixels)
    }

    private func bandSAD(
        prev: GrayBuffer, prevTop: Int,
        curr: GrayBuffer, currTop: Int,
        bandH: Int, strideX: Int, strideY: Int
    ) -> Double {
        let w = prev.width
        var sum = 0
        var count = 0
        for row in stride(from: 0, to: bandH, by: strideY) {
            let pr = prevTop + row
            let cr = currTop + row
            if pr < 0 || pr >= prev.height || cr < 0 || cr >= curr.height { continue }
            let pOff = pr * w
            let cOff = cr * w
            for col in stride(from: 0, to: w, by: strideX) {
                sum += abs(Int(prev.pixels[pOff + col]) - Int(curr.pixels[cOff + col]))
                count += 1
            }
        }
        return count > 0 ? Double(sum) / Double(count) : 255.0
    }
}
