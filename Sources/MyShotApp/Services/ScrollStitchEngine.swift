import CoreGraphics
import Foundation

/// Vertical scroll stitching.
///
/// Scrolled content is usually pixel-identical to what it was before, only higher up. Each frame is
/// cut into rows, each row into a few blocks, and every block is hashed. A block of the new frame that
/// changed but equals a block of the previous frame `dy` rows lower votes for a scroll of `dy`; the
/// shift with a clear majority wins. A hover highlight, a blinking caret or an animation changes rows
/// without moving them and finds no consistent shift, so it is never stitched as a scroll.
/// Frames with no exact matches (fractional scroll offsets) fall back to grayscale band matching.
final class ScrollStitchEngine {
    private struct GrayBuffer {
        let width: Int
        let height: Int
        let pixels: [UInt8]
    }

    /// Hashes of every row, cut into `blocks` vertical blocks, row-major. Blocks keep a static sidebar
    /// or an overlay scroller from spoiling the whole row.
    private struct RowHashes {
        let rows: Int
        let blocks: Int
        let hashes: [UInt64]

        func rowUnchanged(_ row: Int, comparedTo other: RowHashes) -> Bool {
            let start = row * blocks
            for i in start..<(start + blocks) where hashes[i] != other.hashes[i] {
                return false
            }
            return true
        }
    }

    /// Top portion of frame 0 (up to `cutY`) + each newly revealed `[cutY - dy ..< cutY]` strip.
    private var bodySlices: [CGImage] = []
    private var lastFrame: CGImage?
    private var lastFullGray: GrayBuffer?
    private var lastCoarseGray: GrayBuffer?
    private var lastHashes: RowHashes?
    /// For each block of `lastHashes`: hash → rows that have it.
    private var lastIndex: [[UInt64: [Int]]] = []
    private var lastShift: Int = 0
    private var cutY: Int = 0

    private(set) var widthPx: Int = 0
    private(set) var totalHeightPx: Int = 0
    private(set) var frameCount: Int = 0

    private let coarseDiv: Int = 4
    /// A block seen more often than this in a frame (blank space, repeated borders) carries no position.
    private let maxDuplicateRows: Int = 8
    let maxTotalHeightPx: Int

    /// The smallest frame that can be stitched; smaller ones leave nothing to compare.
    static let minFrameWidthPx = 32
    static let minFrameHeightPx = 48

    /// The last frame shows something else than the last stitched one and could not be joined to it:
    /// it was scrolled too far at once, or back up. Scrolling back within reach carries on.
    private(set) var lostTrack = false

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
        guard fw >= Self.minFrameWidthPx, fh >= Self.minFrameHeightPx else { return false }

        if bodySlices.isEmpty {
            // Keep the top 82% as the initial body; the bottom 18% is appended from the final frame
            // so sticky footers never repeat in the middle of the stitched image. The first scroll
            // moves this cut up when it finds a taller footer.
            cutY = max(24, Int(Double(fh) * 0.82))
            guard let topSlice = frame.cropping(to: CGRect(x: 0, y: 0, width: fw, height: cutY)),
                  let hashGray = makeFullGray(from: frame),
                  let fullGray = makeGrayStrip(from: frame, scaleDiv: 1),
                  let coarseGray = makeGrayStrip(from: frame, scaleDiv: coarseDiv) else {
                return false
            }
            let hashes = makeRowHashes(hashGray)
            bodySlices.append(topSlice)
            lastFrame = frame
            lastFullGray = fullGray
            lastCoarseGray = coarseGray
            lastHashes = hashes
            lastIndex = makeIndex(hashes)
            lastShift = 0
            widthPx = fw
            totalHeightPx = fh
            frameCount = 1
            return true
        }

        guard totalHeightPx < maxTotalHeightPx,
              fw == widthPx,
              let last = lastFrame, last.height == fh,
              let prevHashes = lastHashes,
              let prevFull = lastFullGray,
              let prevCoarse = lastCoarseGray,
              let hashGray = makeFullGray(from: frame),
              let currFull = makeGrayStrip(from: frame, scaleDiv: 1),
              let currCoarse = makeGrayStrip(from: frame, scaleDiv: coarseDiv),
              prevFull.width == currFull.width,
              prevFull.height == currFull.height,
              prevCoarse.width == currCoarse.width,
              prevCoarse.height == currCoarse.height else {
            return false
        }
        let currHashes = makeRowHashes(hashGray)
        guard currHashes.rows == prevHashes.rows, currHashes.blocks == prevHashes.blocks else { return false }

        guard let shift = votedShift(prev: prevHashes, curr: currHashes)
            ?? bandMatchedShift(prevFull: prevFull, prevCoarse: prevCoarse, currFull: currFull, currCoarse: currCoarse, fh: fh)
        else {
            lostTrack = contentMovedAway(prev: prevHashes, curr: currHashes)
            return false
        }

        // Rows that did not change at all: a sticky header at the top, a sticky footer at the bottom.
        var headerRows = 0
        while headerRows < fh, currHashes.rowUnchanged(headerRows, comparedTo: prevHashes) {
            headerRows += 1
        }
        var cut = cutY
        if bodySlices.count == 1 {
            var footerTop = fh
            while footerTop > headerRows, currHashes.rowUnchanged(footerTop - 1, comparedTo: prevHashes) {
                footerTop -= 1
            }
            // A footer taller than the default tail would repeat in every strip: cut above it.
            if footerTop < cut {
                cut = max(footerTop, Int(Double(fh) * 0.45))
            }
        }

        // The new strip `[cut - shift ..< cut]` must not reach into a sticky header; a larger jump
        // means content scrolled past unseen, and stitching it would leave a seam.
        let minTop = max(Int(Double(fh) * 0.05), headerRows)
        guard shift >= 1, cut - shift >= minTop else {
            lostTrack = contentMovedAway(prev: prevHashes, curr: currHashes)
            return false
        }

        let stripRect = CGRect(x: 0, y: cut - shift, width: fw, height: shift)
        guard let strip = frame.cropping(to: stripRect) else {
            return false
        }
        if cut != cutY {
            guard let topSlice = last.cropping(to: CGRect(x: 0, y: 0, width: fw, height: cut)) else { return false }
            bodySlices[0] = topSlice
            cutY = cut
        }

        bodySlices.append(strip)
        lastFrame = frame
        lastFullGray = currFull
        lastCoarseGray = currCoarse
        lastHashes = currHashes
        lastIndex = makeIndex(currHashes)
        lastShift = shift
        lostTrack = false
        frameCount += 1
        totalHeightPx = bodySlices.reduce(0) { $0 + $1.height } + (fh - cutY)
        return true
    }

    /// Whether most of what the last stitched frame showed is no longer where it was. Blank and
    /// repeated blocks say nothing; a hover highlight or a small animation leaves most in place.
    private func contentMovedAway(prev: RowHashes, curr: RowHashes) -> Bool {
        guard lastIndex.count == prev.blocks else { return false }
        var known = 0
        var inPlace = 0
        for r in 0..<prev.rows {
            for b in 0..<prev.blocks {
                let hash = prev.hashes[r * prev.blocks + b]
                guard lastIndex[b][hash]?.count == 1 else { continue }
                known += 1
                if curr.hashes[r * prev.blocks + b] == hash { inPlace += 1 }
            }
        }
        return known >= 16 && inPlace * 2 < known
    }

    // MARK: - Exact matching

    /// The scroll shift that the changed blocks of `curr` agree on, or nil when they don't agree.
    private func votedShift(prev: RowHashes, curr: RowHashes) -> Int? {
        let rows = curr.rows
        let blocks = curr.blocks
        guard rows > 1, lastIndex.count == blocks else { return nil }
        // Blocks found once in the previous frame are unambiguous; repeated ones only break ties.
        var uniqueVotes = [Double](repeating: 0, count: rows)
        var sharedVotes = [Double](repeating: 0, count: rows)
        for r in 0..<rows {
            for b in 0..<blocks {
                let hash = curr.hashes[r * blocks + b]
                // Unchanged in place: static, or blank on both frames; it says nothing about the scroll.
                if hash == prev.hashes[r * blocks + b] { continue }
                guard let matches = lastIndex[b][hash], matches.count <= maxDuplicateRows else { continue }
                let weight = 1.0 / Double(matches.count)
                for p in matches where p > r {
                    if matches.count == 1 { uniqueVotes[p - r] += 1 }
                    sharedVotes[p - r] += weight
                }
            }
        }
        return pickShift(uniqueVotes) ?? pickShift(sharedVotes)
    }

    private func pickShift(_ votes: [Double]) -> Int? {
        guard votes.count > 1 else { return nil }
        var best = 1
        for d in 1..<votes.count where votes[d] > votes[best] {
            best = d
        }
        let bestVotes = votes[best]
        guard bestVotes >= 4 else { return nil }

        var second = 0.0
        for d in 1..<votes.count where abs(d - best) > 2 {
            second = max(second, votes[d])
        }
        if bestVotes >= 2 * second { return best }

        // Repeating content (identical list rows) fits several shifts: take the one closest to the
        // last scroll step, or none.
        guard lastShift > 0 else { return nil }
        var chosen = -1
        for d in 1..<votes.count where votes[d] >= 0.75 * bestVotes {
            if chosen < 0 || abs(d - lastShift) < abs(chosen - lastShift) {
                chosen = d
            }
        }
        guard chosen > 0, abs(chosen - lastShift) <= max(8, lastShift / 2) else { return nil }
        return chosen
    }

    private func makeRowHashes(_ gray: GrayBuffer) -> RowHashes {
        let w = gray.width
        let h = gray.height
        let blocks = max(1, min(8, w / 16))
        let blockW = w / blocks
        var hashes = [UInt64](repeating: 0, count: h * blocks)
        gray.pixels.withUnsafeBufferPointer { px in
            for r in 0..<h {
                let rowStart = r * w
                for b in 0..<blocks {
                    let x0 = b * blockW
                    let x1 = b == blocks - 1 ? w : x0 + blockW
                    // FNV-1a
                    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
                    for x in x0..<x1 {
                        hash = (hash ^ UInt64(px[rowStart + x])) &* 0x0000_0100_0000_01b3
                    }
                    hashes[r * blocks + b] = hash
                }
            }
        }
        return RowHashes(rows: h, blocks: blocks, hashes: hashes)
    }

    private func makeIndex(_ hashes: RowHashes) -> [[UInt64: [Int]]] {
        var index = [[UInt64: [Int]]]()
        index.reserveCapacity(hashes.blocks)
        for b in 0..<hashes.blocks {
            var map = [UInt64: [Int]](minimumCapacity: hashes.rows)
            for r in 0..<hashes.rows {
                map[hashes.hashes[r * hashes.blocks + b], default: []].append(r)
            }
            index.append(map)
        }
        return index
    }

    // MARK: - Approximate matching

    /// Grayscale band matching, for scrolls that leave no pixel-identical rows. Coarse search at 1/4
    /// resolution, then 1:1 refinement. Refuses when the band did not move, when the best shift is
    /// not clearly better than no shift, or when another shift fits about as well.
    private func bandMatchedShift(
        prevFull: GrayBuffer, prevCoarse: GrayBuffer,
        currFull: GrayBuffer, currCoarse: GrayBuffer,
        fh: Int
    ) -> Int? {
        // 1. Still stationary (shift == 0) on the middle band?
        let bandHFull = max(32, min(140, fh / 4))
        let prevBandTopFull = max(Int(Double(fh) * 0.25), cutY - bandHFull)
        let staticDiff = bandSAD(
            prev: prevFull, prevTop: prevBandTopFull,
            curr: currFull, currTop: prevBandTopFull,
            bandH: bandHFull, strideX: 2, strideY: 2
        )
        if staticDiff < 1.8 {
            return nil
        }

        // 2. Coarse search at 1/4 resolution
        let ch = prevCoarse.height
        let bandHCoarse = max(10, bandHFull / coarseDiv)
        let prevBandTopCoarse = min(ch - bandHCoarse - 1, prevBandTopFull / coarseDiv)
        let minTopCoarse = max(0, Int(Double(ch) * 0.05))
        let maxShiftCoarse = prevBandTopCoarse - minTopCoarse
        guard maxShiftCoarse >= 2 else { return nil }

        var coarseScores = [Double](repeating: .greatestFiniteMagnitude, count: maxShiftCoarse + 2)
        var bestCoarseShift = 0
        var bestCoarseScore = Double.greatestFiniteMagnitude
        for s in 1...maxShiftCoarse {
            let score = bandSAD(
                prev: prevCoarse, prevTop: prevBandTopCoarse,
                curr: currCoarse, currTop: prevBandTopCoarse - s,
                bandH: bandHCoarse, strideX: 1, strideY: 1
            )
            coarseScores[s] = score
            if score < bestCoarseScore {
                bestCoarseScore = score
                bestCoarseShift = s
            }
        }
        guard bestCoarseShift >= 1, bestCoarseScore < 28.0 else {
            return nil
        }
        // Another valley nearly as deep means repeating content: refuse to guess.
        for s in 2..<maxShiftCoarse where abs(s - bestCoarseShift) > 2 {
            let score = coarseScores[s]
            if score <= coarseScores[s - 1], score <= coarseScores[s + 1], score * 0.8 <= bestCoarseScore {
                return nil
            }
        }

        // 3. Fine 1:1 full-resolution refinement around bestCoarseShift * coarseDiv
        let approxShift = bestCoarseShift * coarseDiv
        let lo = max(4, approxShift - coarseDiv * 2)
        let hi = min(prevBandTopFull, approxShift + coarseDiv * 2)
        guard lo <= hi else { return nil }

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

        // A confident match, and one far better than not moving at all
        guard bestFineShift >= 4, bestFineShift < cutY, bestFineScore < 22.0, bestFineScore <= staticDiff * 0.5 else {
            return nil
        }
        return bestFineShift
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

    /// The whole frame in grayscale at full resolution, for exact row hashing.
    private func makeFullGray(from image: CGImage) -> GrayBuffer? {
        let w = image.width
        let h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else {
                return false
            }
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? GrayBuffer(width: w, height: h, pixels: pixels) : nil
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
