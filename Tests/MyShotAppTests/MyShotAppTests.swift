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
        original.double_click_action = .pin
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
        XCTAssertEqual(decoded.double_click_action, .copy)
    }

    func testLocalizationHelper() {
        XCTAssertTrue(AppLanguage.en.resolvedIsEnglish)
        XCTAssertFalse(AppLanguage.zhHans.resolvedIsEnglish)
        XCTAssertEqual(L10n.t("中文", "English", isEnglish: true), "English")
        XCTAssertEqual(L10n.t("中文", "English", isEnglish: false), "中文")
        XCTAssertEqual(BeautifyPreset.transparent.displayName(isEnglish: true), "Transparent")
        XCTAssertEqual(BeautifyPreset.transparent.displayName(isEnglish: false), "透明背景")
        XCTAssertEqual(DeviceFrameStyle.macWindow.displayName(isEnglish: true), "macOS Window")
        XCTAssertEqual(SelectionDoubleClickAction.copy.displayName(isEnglish: false), "复制到剪贴板")
        XCTAssertEqual(SelectionDoubleClickAction.none.displayName(isEnglish: true), "Do Nothing (Disabled)")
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

    func testFilenameTemplateFormattingAndSanitization() throws {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 15
        comps.hour = 9
        comps.minute = 5
        comps.second = 3
        comps.timeZone = TimeZone.current
        let date = Calendar(identifier: .gregorian).date(from: comps)!

        let rendered = FilenameTemplateFormatter.renderBaseName(
            template: "{app}_{date}_{time}_{width}x{height}",
            width: 1920,
            height: 1080,
            appName: "Safari/Browser:1",
            format: "png",
            date: date
        )
        XCTAssertEqual(rendered, "Safari_Browser_1_2026-12-15_09-05-03_1920x1080")

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-template-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let firstURL = FilenameTemplateFormatter.uniqueFileURL(
            in: tempDir,
            template: "shot_{width}x{height}",
            width: 800,
            height: 600,
            appName: "Xcode",
            fileExtension: "png",
            date: date
        )
        XCTAssertEqual(firstURL.lastPathComponent, "shot_800x600.png")
        try Data([0x89, 0x50]).write(to: firstURL)

        let secondURL = FilenameTemplateFormatter.uniqueFileURL(
            in: tempDir,
            template: "shot_{width}x{height}",
            width: 800,
            height: 600,
            appName: "Xcode",
            fileExtension: "png",
            date: date
        )
        XCTAssertEqual(secondURL.lastPathComponent, "shot_800x600_1.png")
    }

    func testWatermarkRenderingAndConfigRoundTrip() throws {
        var config = AppConfigModel.defaultConfig()
        config.filename_template = "{app}_{datetime}"
        config.watermark_enabled = true
        config.watermark_text = "CONFIDENTIAL • {year}"
        config.watermark_position = .tiled
        config.watermark_opacity = 0.35
        config.watermark_font_size = 18
        config.watermark_angle = -22

        let encoded = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(AppConfigModel.self, from: encoded)
        XCTAssertEqual(decoded, config)

        guard let base = makePatternImage(width: 240, height: 160, scrollOffset: 0) else {
            return XCTFail("Failed to create synthetic image")
        }
        let watermarked = ImageExportEngine.applyWatermark(to: base, scale: 2.0, config: config)
        XCTAssertNotNil(watermarked)
        XCTAssertEqual(watermarked?.width, 240)
        XCTAssertEqual(watermarked?.height, 160)
    }

    func testVectorAnnotationHitTestTranslateAndResize() {
        let style = FfiAnnotationStyle(color: .red, stroke_width: 4, font_size: 20)
        let rectItem = AnnotationItem.rect(
            rect: FfiRect(min: FfiPoint(x: 20, y: 30), max: FfiPoint(x: 120, y: 130)),
            style: style,
            corner_radius: 0
        )
        XCTAssertEqual(rectItem.toolKind, .rect)
        XCTAssertTrue(rectItem.hitTest(at: CGPoint(x: 22, y: 50), preferInterior: false))
        XCTAssertFalse(rectItem.hitTest(at: CGPoint(x: 70, y: 80), preferInterior: false))
        XCTAssertTrue(rectItem.hitTest(at: CGPoint(x: 70, y: 80), preferInterior: true))

        let moved = rectItem.translated(dx: 15, dy: -10)
        XCTAssertEqual(moved.boundingBox.minX, 35, accuracy: 0.5)
        XCTAssertEqual(moved.boundingBox.minY, 20, accuracy: 0.5)

        let resized = moved.resized(from: moved.boundingBox, to: CGRect(x: 35, y: 20, width: 200, height: 150))
        XCTAssertEqual(resized.boundingBox.width, 200, accuracy: 0.5)
        XCTAssertEqual(resized.boundingBox.height, 150, accuracy: 0.5)

        let freehand = AnnotationItem.freehand(
            points: [FfiPoint(x: 10, y: 10), FfiPoint(x: 60, y: 10), FfiPoint(x: 60, y: 60)],
            style: style
        )
        XCTAssertTrue(freehand.hitTest(at: CGPoint(x: 35, y: 12)))
        let scaledFreehand = freehand.resized(from: freehand.boundingBox, to: CGRect(x: 10, y: 10, width: 100, height: 100))
        XCTAssertEqual(scaledFreehand.boundingBox.width, 100, accuracy: 1.0)

        let textItem = AnnotationItem.text(position: FfiPoint(x: 40, y: 40), content: "Hello", style: style)
        XCTAssertTrue(textItem.hitTest(at: CGPoint(x: 50, y: 48)))
        let scaledText = textItem.resized(from: textItem.boundingBox, to: CGRect(x: 40, y: 40, width: 120, height: textItem.boundingBox.height * 1.5))
        if case let .text(_, _, newStyle) = scaledText {
            XCTAssertGreaterThan(newStyle.font_size, style.font_size)
        } else {
            XCTFail("Expected text annotation")
        }
    }

    func testScreenshotHistoryStoreLifecycleAndSearch() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-history-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        guard let img = makePatternImage(width: 160, height: 100, scrollOffset: 0) else {
            return XCTFail("Failed to create synthetic image")
        }
        let sampleAnn = AnnotationItem.counter(
            position: FfiPoint(x: 20, y: 20),
            number: 1,
            style: FfiAnnotationStyle(color: .blue, stroke_width: 3, font_size: 18)
        )

        let rec1 = store.record(
            image: img,
            rawImage: img,
            annotations: [sampleAnn],
            scaleFactor: 2.0,
            actionKind: .save,
            sourceAppName: "Xcode",
            savedFilePath: "/tmp/Xcode_shot.png"
        )
        let rec2 = store.record(
            image: img,
            scaleFactor: 2.0,
            actionKind: .pin,
            sourceAppName: "Safari"
        )
        XCTAssertNotNil(rec1)
        XCTAssertNotNil(rec2)
        XCTAssertEqual(store.items.count, 2)
        XCTAssertGreaterThan(store.totalBytes, 0)

        XCTAssertEqual(store.filteredItems(query: "xcode", filter: .all).count, 1)
        XCTAssertEqual(store.filteredItems(query: "", filter: .annotated).count, 1)
        XCTAssertEqual(store.filteredItems(query: "", filter: .pinned).count, 1)

        if let id = rec2?.id {
            store.delete(id: id)
            XCTAssertEqual(store.items.count, 1)
        }

        store.clearAll()
        XCTAssertEqual(store.items.count, 0)
        XCTAssertEqual(store.totalBytes, 0)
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
