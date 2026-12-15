import CoreGraphics
import Foundation
import XCTest
@testable import MyShotApp

final class MyShotAppTests: XCTestCase {
    func testAppConfigRoundTripAndDefaults() throws {
        var original = AppConfigModel.defaultConfig()
        original.default_format = .Webp
        original.beautify_enabled = true
        original.beautify_preset = .aurora
        original.beautify_frame_style = .studioDisplay
        original.beautify_output_mode = .localFile
        original.record_format = .gif
        original.record_fps = 15
        original.language = .en
        original.hotkeys.capture_area = "Cmd + Shift + 4"

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(AppConfigModel.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    func testAppConfigDecodesPartialAndLegacyJSON() throws {
        let json = """
        {
          "beautify_frame_style": "macBookBezel",
          "hotkeys": {
            "capture_area": "Opt + Q"
          }
        }
        """
        let decoded = try JSONDecoder().decode(AppConfigModel.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.beautify_frame_style, .macBookPro14)
        XCTAssertEqual(decoded.hotkeys.capture_area, "Opt + Q")
        XCTAssertEqual(decoded.hotkeys.capture_ocr, "Opt + O")
        XCTAssertEqual(decoded.default_format, .Png)
        XCTAssertEqual(decoded.record_fps, 30)
    }

    func testLocalizationHelper() {
        XCTAssertTrue(AppLanguage.en.resolvedIsEnglish)
        XCTAssertFalse(AppLanguage.zhHans.resolvedIsEnglish)
        XCTAssertEqual(L10n.t("中文", "English", isEnglish: true), "English")
        XCTAssertEqual(L10n.t("中文", "English", isEnglish: false), "中文")
        XCTAssertEqual(BeautifyPreset.transparent.displayName(isEnglish: true), "Transparent")
        XCTAssertEqual(BeautifyPreset.transparent.displayName(isEnglish: false), "透明背景")
        XCTAssertEqual(DeviceFrameStyle.macWindow.displayName(isEnglish: true), "macOS Window")
    }

    func testFormatExtensions() {
        XCTAssertEqual(ImageFormatModel.Png.fileExtension, "png")
        XCTAssertEqual(ImageFormatModel.Jpeg.fileExtension, "jpg")
        XCTAssertEqual(ImageFormatModel.Webp.fileExtension, "webp")
        XCTAssertEqual(RecordFormat.mp4.fileExtension, "mp4")
        XCTAssertEqual(RecordFormat.mov.fileExtension, "mov")
        XCTAssertEqual(RecordFormat.gif.fileExtension, "gif")
    }

    func testScrollStitchEngineRejectsTooSmallFrame() {
        let engine = ScrollStitchEngine()
        guard let tiny = makePatternImage(width: 20, height: 20, scrollOffset: 0) else {
            return XCTFail("Failed to create tiny test image")
        }
        XCTAssertFalse(engine.appendFrame(tiny))
        XCTAssertEqual(engine.frameCount, 0)
        XCTAssertNil(engine.compositeImage())
    }

    func testScrollStitchEngineStitchesDownwardScrollAndIgnoresStatic() {
        let engine = ScrollStitchEngine()
        let width = 200
        let height = 300
        let scrollDelta = 48

        guard let frame1 = makePatternImage(width: width, height: height, scrollOffset: 0),
              let frame1Repeat = makePatternImage(width: width, height: height, scrollOffset: 0),
              let frame2 = makePatternImage(width: width, height: height, scrollOffset: scrollDelta) else {
            return XCTFail("Failed to create synthetic test frames")
        }

        XCTAssertTrue(engine.appendFrame(frame1))
        XCTAssertEqual(engine.frameCount, 1)
        XCTAssertEqual(engine.totalHeightPx, height)

        // Identical stationary frame should be ignored
        XCTAssertFalse(engine.appendFrame(frame1Repeat))
        XCTAssertEqual(engine.frameCount, 1)

        // Downward-scrolled frame should stitch cleanly
        XCTAssertTrue(engine.appendFrame(frame2))
        XCTAssertEqual(engine.frameCount, 2)
        XCTAssertEqual(engine.totalHeightPx, height + scrollDelta)

        let stitched = engine.compositeImage()
        XCTAssertNotNil(stitched)
        XCTAssertEqual(stitched?.width, width)
        XCTAssertEqual(stitched?.height, height + scrollDelta)
    }

    // MARK: - Helpers

    /// Generates a deterministic, non-repeating horizontal stripe texture shifted vertically by `scrollOffset`.
    private func makePatternImage(width: Int, height: Int, scrollOffset: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        var bytes = [UInt8](repeating: 255, count: width * height * 4)

        for y in 0..<height {
            let worldY = y + scrollOffset
            // Non-periodic multi-frequency luma pattern so coarse & fine SAD matching has a unique minimum
            let v1 = sin(Double(worldY) * 0.13) * 60.0
            let v2 = cos(Double(worldY) * 0.047) * 50.0
            let block = ((worldY / 11) * 73) % 90
            let gray = UInt8(max(0, min(255, Int(128.0 + v1 + v2) ^ block)))
            let rowStart = y * width * 4
            for x in 0..<width {
                let idx = rowStart + x * 4
                let xMod = UInt8((x * 3) % 29)
                bytes[idx] = gray &+ xMod
                bytes[idx + 1] = gray
                bytes[idx + 2] = gray &- xMod
                bytes[idx + 3] = 255
            }
        }

        let data = Data(bytes)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}
