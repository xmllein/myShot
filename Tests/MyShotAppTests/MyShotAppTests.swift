import AppKit
import AVFoundation
import Carbon
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers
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
        original.show_action_feedback = false
        original.reveal_after_save = true
        original.language = .en
        original.hotkeys.capture_area = "Cmd + Shift + 4"
        original.hotkeys.capture_full_screen = "Opt + F"
        original.default_annotation_color = .blue
        original.default_font_size = 28
        original.default_mosaic_mode = .frostedGlass
        original.default_mosaic_block_size = 16
        original.remember_annotation_style = false
        original.record_quality = .compact
        original.record_retina = false
        original.record_countdown_seconds = 0
        original.record_gif_max_width = 640
        original.record_save_dir = "/tmp/recordings"
        original.record_show_cursor = false
        original.show_capture_thumbnail = false
        original.thumbnail_corner = .topLeft
        original.thumbnail_duration_seconds = 10
        original.lossy_quality = 0.7
        original.pin_double_click_closes = false
        original.overlay_dim_opacity = 0.6
        original.play_capture_sound = true
        original.hide_desktop_icons = true
        original.hide_menu_bar_icon = true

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
        // Configs written before the setting existed keep confirmations on.
        XCTAssertTrue(decoded.show_action_feedback)
        XCTAssertFalse(decoded.reveal_after_save)
        // Settings added later start at their defaults.
        XCTAssertEqual(decoded.hotkeys.capture_full_screen, "")
        XCTAssertEqual(decoded.default_annotation_color, .red)
        XCTAssertTrue(decoded.remember_annotation_style)
        XCTAssertEqual(decoded.record_quality, .high)
        XCTAssertTrue(decoded.record_retina)
        XCTAssertEqual(decoded.record_countdown_seconds, 3)
        XCTAssertTrue(decoded.record_show_cursor)
        XCTAssertEqual(decoded.effectiveRecordSaveDir, decoded.save_dir)
        XCTAssertTrue(decoded.show_capture_thumbnail)
        XCTAssertEqual(decoded.thumbnail_corner, .bottomRight)
        XCTAssertEqual(decoded.thumbnail_duration_seconds, 6)
        XCTAssertEqual(decoded.lossy_quality, 0.9)
        XCTAssertTrue(decoded.pin_double_click_closes)
        XCTAssertEqual(decoded.overlay_dim_opacity, 0.45)
        XCTAssertFalse(decoded.play_capture_sound)
        XCTAssertFalse(decoded.hide_desktop_icons)
        XCTAssertFalse(decoded.hide_menu_bar_icon)
    }

    func testSettingsPickersKeepASavedValueThatIsNoPreset() {
        // A preset in effect: the picker lists only the presets.
        XCTAssertEqual(PickerChoices.presets([50, 100, 200, 500], including: 200), [50, 100, 200, 500])
        // A value from a hand-edited or imported file is listed in order, so the picker isn't blank.
        XCTAssertEqual(PickerChoices.presets([50, 100, 200, 500], including: 1000), [50, 100, 200, 500, 1000])
        XCTAssertEqual(PickerChoices.presets([0, 3, 5], including: 2), [0, 2, 3, 5])
        XCTAssertEqual(PickerChoices.presets([1, 3, 5, 10] as [UInt32], including: 7), [1, 3, 5, 7, 10])
    }

    func testSettingsSearchFindsPagesInEitherLanguage() {
        XCTAssertEqual(PrefCategory.allCases.filter { $0.matches(search: "") }.count, PrefCategory.allCases.count)
        XCTAssertTrue(PrefCategory.beautify.matches(search: "Watermark"))
        XCTAssertTrue(PrefCategory.beautify.matches(search: "水印"))
        XCTAssertFalse(PrefCategory.output.matches(search: "watermark"))
        XCTAssertTrue(PrefCategory.output.matches(search: "thumbnail"))
        XCTAssertTrue(PrefCategory.advanced.matches(search: "导入"))
        XCTAssertTrue(PrefCategory.advanced.matches(search: "raycast"))
        XCTAssertFalse(PrefCategory.general.matches(search: "raycast"))
        XCTAssertTrue(PrefCategory.record.matches(search: "倒计时"))
        XCTAssertTrue(PrefCategory.capture.matches(search: "dim"))
        // The delayed capture's wait is set on the Capture page; the recording countdown stays on Recording.
        XCTAssertTrue(PrefCategory.capture.matches(search: "延时"))
        XCTAssertTrue(PrefCategory.capture.matches(search: "delay"))
        XCTAssertFalse(PrefCategory.capture.matches(search: "倒计时"))
        XCTAssertTrue(PrefCategory.general.matches(search: "menu bar"))
        XCTAssertFalse(PrefCategory.pin.matches(search: "watermark"))
        // The fixed keys for capturing, annotating, and pins are listed on the Hotkeys page.
        XCTAssertTrue(PrefCategory.hotkeys.matches(search: "取色"))
        XCTAssertTrue(PrefCategory.hotkeys.matches(search: "compare"))
        XCTAssertFalse(PrefCategory.capture.matches(search: "color picker"))
        // History settings live under Output.
        XCTAssertTrue(PrefCategory.output.matches(search: "history"))
        XCTAssertFalse(PrefCategory.capture.matches(search: "history"))
        XCTAssertTrue(PrefCategory.allCases.filter { $0.matches(search: "zzqx") }.isEmpty)
    }

    func testSettingsSearchPointsAtTheSetting() {
        XCTAssertEqual(SettingAnchor.firstMatch("watermark", in: .beautify), .watermark)
        XCTAssertEqual(SettingAnchor.firstMatch("水印", in: .beautify), .watermark)
        XCTAssertEqual(SettingAnchor.firstMatch("倒计时", in: .record), .countdown)
        XCTAssertEqual(SettingAnchor.firstMatch("file name", in: .output), .fileName)
        XCTAssertEqual(SettingAnchor.firstMatch("delay", in: .capture), .delay)
        XCTAssertNil(SettingAnchor.firstMatch("watermark", in: .output))
        // One Latin letter is too vague to mark settings; one Chinese character is not.
        XCTAssertTrue(SettingAnchor.matching("a").isEmpty)
        XCTAssertTrue(SettingAnchor.matching("").isEmpty)
        XCTAssertTrue(SettingAnchor.matching("色").contains(.annotationColor))
        // Every word has to match the same setting.
        XCTAssertTrue(SettingAnchor.matching("watermark countdown").isEmpty)
        // A page is listed for any setting on it the search finds.
        XCTAssertTrue(PrefCategory.record.matches(search: "pip"))
        XCTAssertTrue(PrefCategory.pin.matches(search: "transparency"))
    }

    func testFilenameTemplateTokensAndForbiddenCharacters() {
        XCTAssertEqual(FilenameTemplateFormatter.tokenInsertion("{date}", after: ""), "{date}")
        XCTAssertEqual(FilenameTemplateFormatter.tokenInsertion("{date}", after: "myShot"), "_{date}")
        XCTAssertEqual(FilenameTemplateFormatter.tokenInsertion("{date}", after: "myShot_"), "{date}")
        XCTAssertEqual(FilenameTemplateFormatter.tokenInsertion("{date}", after: "myShot-"), "{date}")
        XCTAssertEqual(FilenameTemplateFormatter.forbiddenCharacters(in: "myShot_{date}"), [])
        XCTAssertEqual(FilenameTemplateFormatter.forbiddenCharacters(in: "a/b:c/d"), ["/", ":"])
    }

    func testSettingsSidebarStartsWithGeneral() {
        XCTAssertEqual(PrefCategory.allCases.first, .general)
        XCTAssertEqual(PrefCategory.allCases.last, .about)
    }

    func testAnnotationStyleIsRememberedUntilADefaultChanges() {
        let saved = UserDefaults.standard.data(forKey: AnnotationStyleMemory.storageKey)
        defer {
            if let saved {
                UserDefaults.standard.set(saved, forKey: AnnotationStyleMemory.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AnnotationStyleMemory.storageKey)
            }
        }
        var config = AppConfigModel.defaultConfig()
        config.remember_annotation_style = true

        let first = OverlayToolbarState()
        first.restoreRemembered(config: config)
        first.selectedColor = .green
        first.fontSize = 40
        first.remember(config: config)
        // Stored for the next launch, too.
        XCTAssertNotNil(UserDefaults.standard.data(forKey: AnnotationStyleMemory.storageKey))

        let second = OverlayToolbarState()
        second.restoreRemembered(config: config)
        XCTAssertEqual(second.selectedColor, .green)
        XCTAssertEqual(second.fontSize, 40)

        // A changed default wins over the remembered style.
        config.default_annotation_color = .purple
        let third = OverlayToolbarState()
        third.restoreRemembered(config: config)
        XCTAssertEqual(third.selectedColor, .purple)
        XCTAssertEqual(third.fontSize, config.default_font_size)

        // Turned off: every capture starts from the defaults, and nothing is kept.
        config.remember_annotation_style = false
        third.remember(config: config)
        XCTAssertNil(AnnotationStyleMemory.lastUsed)
        let fourth = OverlayToolbarState()
        fourth.restoreRemembered(config: config)
        XCTAssertEqual(fourth.selectedColor, .purple)
    }

    func testRecordQualityBitratesAndFullScreenAutomation() throws {
        XCTAssertGreaterThan(RecordQuality.high.bitrate(width: 2880, height: 1800), RecordQuality.standard.bitrate(width: 2880, height: 1800))
        XCTAssertGreaterThan(RecordQuality.standard.bitrate(width: 2880, height: 1800), RecordQuality.compact.bitrate(width: 2880, height: 1800))
        // Small areas still get a usable floor.
        XCTAssertEqual(RecordQuality.compact.bitrate(width: 10, height: 10), 1_200_000)

        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://capture-fullscreen"))),
            .captureFullScreen
        )
        var hotkeys = HotkeyConfigModel()
        XCTAssertEqual(hotkeys[.captureFullScreen], "")
        hotkeys[.captureFullScreen] = "Opt + F"
        XCTAssertEqual(hotkeys.capture_full_screen, "Opt + F")
    }

    func testOverlayShortcutSheetListsEveryTool() {
        let rows = OverlayShortcutSheet.columns().flatMap { $0 }.flatMap(\.rows)
        XCTAssertFalse(rows.isEmpty)
        for row in rows {
            XCTAssertFalse(row.key.isEmpty)
            XCTAssertFalse(row.text.isEmpty)
        }
        let keys = rows.map(\.key).joined(separator: " ")
        for tool in AnnotationToolKind.allCases.map(\.shortcutKey) {
            XCTAssertTrue(keys.contains(tool), "missing \(tool)")
        }
    }

    func testLocalizationHelper() {
        L10n.sync(language: .zhHans)
        defer { L10n.sync(language: .system) }
        XCTAssertTrue(AppLanguage.en.resolvedIsEnglish)
        XCTAssertFalse(AppLanguage.zhHans.resolvedIsEnglish)
        XCTAssertEqual(L10n.t("中文", "English", isEnglish: true), "English")
        XCTAssertEqual(L10n.t("中文", "English", isEnglish: false), "中文")
        XCTAssertEqual(BeautifyPreset.transparent.displayName(isEnglish: true), "Transparent")
        XCTAssertEqual(BeautifyPreset.transparent.displayName(isEnglish: false), "透明背景")
        XCTAssertEqual(DeviceFrameStyle.macWindow.displayName(isEnglish: true), "macOS Window")
        XCTAssertEqual(SelectionDoubleClickAction.copy.displayName(isEnglish: false), "复制")
        XCTAssertEqual(SelectionDoubleClickAction.none.displayName(isEnglish: true), "None")
    }

    func testTraditionalChineseLanguage() {
        XCTAssertEqual(AppLanguage.resolve(preferredLanguage: "zh-Hant-TW"), .traditionalChinese)
        XCTAssertEqual(AppLanguage.resolve(preferredLanguage: "zh-HK"), .traditionalChinese)
        XCTAssertEqual(AppLanguage.resolve(preferredLanguage: "zh-Hans-CN"), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.resolve(preferredLanguage: "zh-CN"), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.resolve(preferredLanguage: "en-US"), .english)
        XCTAssertFalse(AppLanguage.zhHant.resolvedIsEnglish)
        XCTAssertEqual(AppLanguage.zhHant.displayName(isEnglish: true), "繁體中文")

        L10n.sync(language: .zhHant)
        defer { L10n.sync(language: .system) }
        XCTAssertTrue(L10n.isTraditionalChinese)
        XCTAssertEqual(L10n.t("截图历史", "History"), "截圖歷史")
        XCTAssertEqual(L10n.t("偏好设置…", "Settings…"), "偏好設定…")
        XCTAssertEqual(L10n.t("从剪贴板贴图", "Pin from Clipboard"), "從剪貼簿貼圖")
        XCTAssertEqual(L10n.t("保存后同时复制", "Also copy after saving"), "儲存後同時複製")
        XCTAssertEqual(L10n.t("截取光标下窗口", "Capture Window Under Cursor"), "截取游標下視窗")
        XCTAssertEqual(L10n.t("开始 / 停止录屏", "Start / Stop Recording"), "開始 / 停止錄影")
        XCTAssertEqual(L10n.t("缩略图位置", "Thumbnail Position"), "縮圖位置")
        XCTAssertEqual(L10n.t("隐藏菜单栏图标", "Hide Menu Bar Icon"), "隱藏選單列圖示")
        XCTAssertEqual(L10n.t("打开登录项", "Open Login Items"), "打開登入項目")
        XCTAssertEqual(L10n.t("按键与鼠标点击高亮提示", "Keystroke and Click Highlights"), "按鍵與滑鼠點按醒目提示")
        XCTAssertEqual(L10n.t("圆角、窗口阴影、设备外壳、背景和水印", "Corners, shadow, frame, backdrop, and watermark"), "圓角、視窗陰影、裝置外框、背景和浮水印")
        XCTAssertEqual(L10n.t("跟随系统", "Follow System", isEnglish: true), "Follow System")
        XCTAssertEqual(AppLanguage.zhHans.displayName(isEnglish: false), "简体中文")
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

    func testScrollStitchEngineScaledPreviewKeepsAspect() {
        let engine = ScrollStitchEngine()
        guard let frame1 = makePatternImage(width: 200, height: 300, scrollOffset: 0),
              let frame2 = makePatternImage(width: 200, height: 300, scrollOffset: 48) else {
            return XCTFail("Failed to create synthetic test frames")
        }
        XCTAssertTrue(engine.appendFrame(frame1))
        XCTAssertTrue(engine.appendFrame(frame2))

        let preview = engine.compositeImage(maxWidth: 100)
        XCTAssertEqual(preview?.width, 100)
        XCTAssertEqual(preview?.height, 174)

        // A limit wider than the image never scales up.
        let full = engine.compositeImage(maxWidth: 1000)
        XCTAssertEqual(full?.width, 200)
        XCTAssertEqual(full?.height, 348)
    }

    func testScrollStitchEngineStopsAtHeightLimit() {
        let engine = ScrollStitchEngine(maxTotalHeightPx: 320)
        guard let frame1 = makePatternImage(width: 200, height: 300, scrollOffset: 0),
              let frame2 = makePatternImage(width: 200, height: 300, scrollOffset: 48),
              let frame3 = makePatternImage(width: 200, height: 300, scrollOffset: 96) else {
            return XCTFail("Failed to create synthetic test frames")
        }
        XCTAssertFalse(engine.isAtHeightLimit)
        XCTAssertTrue(engine.appendFrame(frame1))
        XCTAssertFalse(engine.isAtHeightLimit)
        XCTAssertTrue(engine.appendFrame(frame2))
        XCTAssertTrue(engine.isAtHeightLimit)
        XCTAssertFalse(engine.appendFrame(frame3))
        XCTAssertEqual(engine.frameCount, 2)
    }

    func testScrollStitchKeepsStickyHeaderAndTallFooterOnce() throws {
        // A 20 px sticky header and an 80 px sticky footer, taller than the default 18% tail.
        let engine = ScrollStitchEngine()
        let tops = [0, 37, 89, 150]
        for top in tops {
            let frame = try XCTUnwrap(makeDocumentFrame(top: top, header: 20, footer: 80))
            XCTAssertTrue(engine.appendFrame(frame), "frame at \(top)")
        }
        let stitched = try XCTUnwrap(engine.compositeImage())
        let expected = Array(7000..<7020) + Array(20..<(150 + 220)) + Array(7500..<7580)
        XCTAssertEqual(documentRowIDs(of: stitched), expected)
    }

    func testScrollStitchIgnoresHighlightWithoutScrolling() throws {
        let engine = ScrollStitchEngine()
        XCTAssertTrue(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 0))))
        // A hover highlight under the auto-scroll cursor changes rows without moving them.
        XCTAssertFalse(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 0, highlight: 180..<204))))
        XCTAssertEqual(engine.frameCount, 1)

        // While scrolling, the highlight doesn't throw the match off.
        XCTAssertTrue(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 41, highlight: 100..<130))))
        XCTAssertEqual(engine.totalHeightPx, 341)
    }

    func testScrollStitchRefusesJumpPastTheOverlap() throws {
        let engine = ScrollStitchEngine()
        XCTAssertTrue(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 0))))
        // Content between the two frames was never on screen: stitching would leave a seam.
        XCTAssertFalse(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 260))))
        XCTAssertEqual(engine.frameCount, 1)
        // Scrolling back within reach carries on from the last stitched frame.
        XCTAssertTrue(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 60))))
        let stitched = try XCTUnwrap(engine.compositeImage())
        XCTAssertEqual(documentRowIDs(of: stitched), Array(0..<360))
    }

    func testScrollStitchSaysWhenThePageMovedOutOfReach() throws {
        let engine = ScrollStitchEngine()
        XCTAssertTrue(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 0))))
        // Nothing moved, or only a highlight: still in place.
        XCTAssertFalse(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 0))))
        XCTAssertFalse(engine.lostTrack)
        XCTAssertFalse(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 0, highlight: 180..<204))))
        XCTAssertFalse(engine.lostTrack)

        // Partly overlapping but too far, and no overlap at all.
        XCTAssertFalse(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 260))))
        XCTAssertTrue(engine.lostTrack)
        XCTAssertFalse(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 900))))
        XCTAssertTrue(engine.lostTrack)

        // Back within reach.
        XCTAssertTrue(engine.appendFrame(try XCTUnwrap(makeDocumentFrame(top: 60))))
        XCTAssertFalse(engine.lostTrack)
    }

    func testScrollCaptureAsksForAnAreaThatCanBeStitched() throws {
        for scale in [CGFloat(1), 1.5, 2, 3] {
            let size = CaptureCanvasView.minScrollCaptureSize(scaleFactor: scale)
            let frame = try XCTUnwrap(makePatternImage(
                width: Int(size.width * scale), height: Int(size.height * scale), scrollOffset: 0
            ))
            XCTAssertTrue(ScrollStitchEngine().appendFrame(frame), "at \(scale)x")
        }
    }

    func testScrollControlBarStaysOnScreenWhenItGrows() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let bar = CGSize(width: 700, height: 40)
        // Below the selection when there is room.
        let below = ScrollCaptureController.controlBarFrame(
            size: bar, selection: CGRect(x: 400, y: 300, width: 600, height: 400), screen: screen
        )
        XCTAssertEqual(below, CGRect(x: 350, y: 250, width: 700, height: 40))
        // At the screen's corner, and with nothing free below.
        let corner = ScrollCaptureController.controlBarFrame(
            size: bar, selection: CGRect(x: 1300, y: 10, width: 140, height: 800), screen: screen
        )
        XCTAssertTrue(screen.contains(corner))
    }

    func testReEditCanvasKeepsNativeResolutionWithinBudget() {
        // A 2x capture shown at 75%: the canvas is dense enough to keep every image pixel.
        let fitted = HistoryReEditWindowController.canvasScale(
            imageScale: 2, fitScale: 0.75, canvasLogicalSize: CGSize(width: 1200, height: 900)
        )
        XCTAssertEqual(fitted, 2 / 0.75, accuracy: 0.0001)

        // Shown at full size: the image's own scale.
        let full = HistoryReEditWindowController.canvasScale(
            imageScale: 2, fitScale: 1, canvasLogicalSize: CGSize(width: 620, height: 300)
        )
        XCTAssertEqual(full, 2, accuracy: 0.0001)

        // A very long capture shown at 5%: capped by the pixel budget, never below the image scale.
        let size = CGSize(width: 620, height: 900)
        let long = HistoryReEditWindowController.canvasScale(imageScale: 2, fitScale: 0.05, canvasLogicalSize: size)
        XCTAssertLessThan(long, 40)
        XCTAssertGreaterThanOrEqual(long, 2)
        XCTAssertLessThanOrEqual(size.width * long * size.height * long, HistoryReEditWindowController.maxCanvasPixels + 1)
    }

    func testReEditAnnotationScalingRoundTrips() {
        let style = FfiAnnotationStyle(color: .red, stroke_width: 4, font_size: 20)
        let rect = AnnotationItem.rect(
            rect: FfiRect(min: FfiPoint(x: 40, y: 20), max: FfiPoint(x: 140, y: 80)),
            style: style,
            corner_radius: 0
        )
        let arrow = AnnotationItem.arrow(start: FfiPoint(x: 10, y: 10), end: FfiPoint(x: 90, y: 50), style: style)

        let shrunk = HistoryReEditWindowController.scaledAnnotation(rect, by: 0.5)
        XCTAssertEqual(shrunk.boundingBox.minX, 20, accuracy: 0.01)
        XCTAssertEqual(shrunk.boundingBox.width, 50, accuracy: 0.01)
        let restored = HistoryReEditWindowController.scaledAnnotation(shrunk, by: 2)
        XCTAssertEqual(restored.boundingBox.minX, rect.boundingBox.minX, accuracy: 0.01)
        XCTAssertEqual(restored.boundingBox.maxY, rect.boundingBox.maxY, accuracy: 0.01)

        guard case let .arrow(start, end, _) = HistoryReEditWindowController.scaledAnnotation(arrow, by: 0.5) else {
            return XCTFail("Arrow should stay an arrow")
        }
        XCTAssertEqual(start.x, 5, accuracy: 0.01)
        XCTAssertEqual(end.y, 25, accuracy: 0.01)
    }

    func testReEditScalesLineWidthsAndSizesWithTheImage() {
        let style = FfiAnnotationStyle(color: .red, stroke_width: 4, font_size: 20)
        let origin = FfiPoint(x: 10, y: 10)

        guard case let .rect(_, rectStyle, radius) = HistoryReEditWindowController.scaledAnnotation(
            .rect(rect: FfiRect(min: origin, max: FfiPoint(x: 50, y: 50)), style: style, corner_radius: 10), by: 0.5
        ) else { return XCTFail("still a rectangle") }
        XCTAssertEqual(rectStyle.stroke_width, 2, accuracy: 0.001)
        XCTAssertEqual(radius, 5, accuracy: 0.001)

        // Down to the canvas and back: the size chosen is not rounded up on the way.
        let text = AnnotationItem.text(position: origin, content: "Hi", style: style)
        let shown = HistoryReEditWindowController.scaledAnnotation(text, by: 0.25)
        guard case let .text(position, _, textStyle) = HistoryReEditWindowController.scaledAnnotation(shown, by: 4) else {
            return XCTFail("still text")
        }
        XCTAssertEqual(textStyle.font_size, 20, accuracy: 0.001)
        XCTAssertEqual(position.x, 10, accuracy: 0.001)

        guard case let .stamp(_, _, size) = HistoryReEditWindowController.scaledAnnotation(
            .stamp(position: origin, symbol: "✅", size: 40), by: 0.25
        ) else { return XCTFail("still a stamp") }
        XCTAssertEqual(size, 10, accuracy: 0.001)
    }

    func testReEditedImageKeepsItsPixelsAndTransparency() throws {
        // A transparent 400×200 image at 2x, shown at a quarter of its size at (30, 40).
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let edited = ReEditedImage(image: try XCTUnwrap(ctx.makeImage()), scaleFactor: 2, shownScale: 0.25)
        let shownIn = CGRect(x: 30, y: 40, width: 50, height: 25)

        var style = FfiAnnotationStyle(color: .red, stroke_width: 1, font_size: 20)
        style.filled = true
        let drawn = AnnotationItem.rect(
            rect: FfiRect(min: FfiPoint(x: 40, y: 45), max: FfiPoint(x: 60, y: 55)), style: style, corner_radius: 0
        )
        let local = edited.annotationsInImage([drawn], shownIn: shownIn)
        XCTAssertEqual(try XCTUnwrap(local.first).boundingBox.minX, 40, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(local.first).boundingBox.width, 80, accuracy: 0.01)

        var config = AppConfigModel.defaultConfig()
        config.auto_round_corners = false
        let result = try XCTUnwrap(edited.render(annotations: local, config: config, beautify: false, watermark: false))
        XCTAssertEqual(result.width, 400)
        XCTAssertEqual(result.height, 200)
        let bitmap = NSBitmapImageRep(cgImage: result)
        XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x: 5, y: 5)).alphaComponent, 0, accuracy: 0.01)
        // The rectangle covers x 80–240 and y 40–120 of the image's pixels.
        XCTAssertGreaterThan(try XCTUnwrap(bitmap.colorAt(x: 160, y: 80)).alphaComponent, 0.9)
        XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x: 300, y: 80)).alphaComponent, 0, accuracy: 0.01)
    }

    func testOCRMergeLinesJoinsChineseWithoutSpaces() {
        XCTAssertEqual(OCRTextMerger.merge("截图工具\n本机识别文字\n"), "截图工具本机识别文字")
        XCTAssertEqual(OCRTextMerger.merge("第一行，\n第二行。"), "第一行，第二行。")
        XCTAssertEqual(OCRTextMerger.merge("使用\nSwift 编写"), "使用Swift 编写")
    }

    func testOCRMergeLinesJoinsEnglishWithSpacesAndRejoinsHyphenatedWords() {
        XCTAssertEqual(OCRTextMerger.merge("A fast and\n  private tool"), "A fast and private tool")
        XCTAssertEqual(OCRTextMerger.merge("on-device recog-\nnition"), "on-device recognition")
        XCTAssertEqual(OCRTextMerger.merge("\n\n"), "")
    }

    func testOCRMergeLinesKeepsParagraphsSetApartByHand() {
        XCTAssertEqual(OCRTextMerger.merge("第一段\n还是第一段\n\n第二段\n"), "第一段还是第一段\n\n第二段")
        XCTAssertEqual(OCRTextMerger.merge("One\ntwo\n \n\nThree"), "One two\n\nThree")
    }

    func testRecognizedTextIsReadRowByRowAtAnyImageHeight() {
        func box(_ x: CGFloat, _ midY: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: x, y: midY - height / 2, width: 0.2, height: height)
        }
        // A long scrolling capture: lines 0.002 of its height apart, each starting further left.
        let long = (0..<5).map { box(0.5 - CGFloat($0) * 0.1, 0.9 - CGFloat($0) * 0.002, 0.001) }
        XCTAssertEqual(OCRReadingOrder.order(of: long), [0, 1, 2, 3, 4])
        XCTAssertEqual(OCRReadingOrder.order(of: Array(long.reversed())), [4, 3, 2, 1, 0])

        // A single line of a small area: its pieces are not quite level.
        XCTAssertEqual(OCRReadingOrder.order(of: [box(0.6, 0.55, 0.5), box(0.1, 0.5, 0.5)]), [1, 0])
        // Small text level with a heading is on its row.
        XCTAssertEqual(OCRReadingOrder.order(of: [box(0.7, 0.52, 0.03), box(0.1, 0.5, 0.1)]), [1, 0])
        // Two lines beside something tall stay in their order.
        XCTAssertEqual(OCRReadingOrder.order(of: [box(0.4, 0.45, 0.04), box(0.5, 0.55, 0.04), box(0.1, 0.5, 0.2)]), [2, 1, 0])
        XCTAssertEqual(OCRReadingOrder.order(of: []), [])
    }

    func testOCRResultStateMergeRestoreAndEdits() {
        let state = OCRResultState()
        state.finish(with: "第一行\n第二行")

        state.toggleMergeLines()
        XCTAssertTrue(state.mergeLines)
        XCTAssertEqual(state.text, "第一行第二行")
        state.toggleMergeLines()
        XCTAssertFalse(state.mergeLines)
        XCTAssertEqual(state.text, "第一行\n第二行")

        // Edits made before merging come back when restoring.
        state.text = "第一行\n第二行！"
        state.toggleMergeLines()
        state.toggleMergeLines()
        XCTAssertEqual(state.text, "第一行\n第二行！")

        // Editing the merged text keeps the edit instead of offering to restore the old lines.
        state.toggleMergeLines()
        state.text = "改过的文字"
        XCTAssertFalse(state.mergeLines)
        XCTAssertEqual(state.text, "改过的文字")
    }

    func testOCRResultStateTellsNoTextFoundFromTextDeleted() {
        let state = OCRResultState()
        state.finish(with: " \n ")
        XCTAssertTrue(state.foundNoText)
        XCTAssertFalse(state.hasText, "spaces and line breaks alone are nothing to copy")

        state.finish(with: "Hello")
        XCTAssertFalse(state.foundNoText)
        XCTAssertTrue(state.hasText)

        // Deleting all the text keeps the editor (not "No Text Detected"), with nothing to copy.
        state.text = ""
        XCTAssertFalse(state.foundNoText)
        XCTAssertFalse(state.hasText)
    }

    func testOCRFailureKeepsTheTextAndIsNotCalledNoText() {
        let state = OCRResultState()
        state.fail()
        XCTAssertTrue(state.failed)
        XCTAssertFalse(state.isLoading)
        XCTAssertTrue(state.foundNoText, "nothing to edit yet")

        state.finish(with: "Hello")
        XCTAssertFalse(state.failed)
        state.text = "Hello, edited"
        state.fail()
        XCTAssertEqual(state.text, "Hello, edited")
        XCTAssertFalse(state.foundNoText, "the text stays to be edited and copied")
    }

    func testTextThatCouldNotBeCopiedStillCountsAsUncopied() throws {
        let state = OCRResultState()
        state.finish(with: "Hello")
        state.text = "Hello, edited"
        XCTAssertFalse(state.copyAll(using: { _ in false }))
        XCTAssertTrue(state.copyFailed)
        XCTAssertFalse(state.copiedToast)
        XCTAssertEqual(state.uncopiedEdits, "Hello, edited", "closing must still ask")

        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        XCTAssertTrue(state.copyAll(using: { ClipboardService.copyText($0, to: pasteboard) }))
        XCTAssertFalse(state.copyFailed)
        XCTAssertTrue(state.copiedToast)
        XCTAssertEqual(pasteboard.string(forType: .string), "Hello, edited")
        XCTAssertNil(state.uncopiedEdits)
    }

    func testOCRResultStateOffersBackEditsReplacedByReadingAgain() {
        let state = OCRResultState()
        state.finish(with: "Helo\nworld")
        XCTAssertNil(state.replacedEdits)

        // Reading again without edits, or after only merging lines, has nothing to offer back.
        state.toggleMergeLines()
        state.finish(with: "Helo\nworld!")
        XCTAssertNil(state.replacedEdits)

        state.text = "Hello\nworld!"
        state.finish(with: "")
        XCTAssertTrue(state.foundNoText)
        XCTAssertEqual(state.replacedEdits, "Hello\nworld!")
        // Trying one more language keeps the offer.
        state.finish(with: "He1o")
        XCTAssertEqual(state.replacedEdits, "Hello\nworld!")

        state.restoreEdits()
        XCTAssertEqual(state.text, "Hello\nworld!")
        XCTAssertFalse(state.foundNoText)
        XCTAssertNil(state.replacedEdits)
        // Restored text counts as edited, so the next reading offers it back again.
        state.finish(with: "He1o")
        XCTAssertEqual(state.replacedEdits, "Hello\nworld!")
    }

    func testClosingRecognizedTextAsksOnlyAboutEditsNotCopied() {
        let state = OCRResultState()
        state.finish(with: "Helo\nworld")
        XCTAssertNil(state.uncopiedEdits)
        state.toggleMergeLines()
        XCTAssertNil(state.uncopiedEdits, "lines can be merged again with one click")
        state.toggleMergeLines()

        state.text = "Hello\nworld"
        XCTAssertEqual(state.uncopiedEdits, "Hello\nworld")
        state.markCopied()
        XCTAssertNil(state.uncopiedEdits)
        state.text = "Hello\nworld!"
        XCTAssertEqual(state.uncopiedEdits, "Hello\nworld!", "edited again after copying")

        // Edits replaced by reading in another language are lost with the window, too.
        state.finish(with: "He1o")
        XCTAssertEqual(state.uncopiedEdits, "Hello\nworld!")
        // Copying the new text instead passes them over.
        state.markCopied()
        XCTAssertNil(state.uncopiedEdits)

        state.text = " "
        XCTAssertNil(state.uncopiedEdits, "nothing left to lose")
    }

    func testDiscardingNeedsTheSameRequestTwiceInAShortTime() {
        var confirmation = DiscardConfirmation()
        XCTAssertFalse(confirmation.confirms(.escape, now: 10))
        XCTAssertTrue(confirmation.confirms(.closeButton, now: 12), "Esc and ✕ do the same")
        XCTAssertFalse(confirmation.confirms(.escape, now: 13), "each time anew")
        XCTAssertFalse(confirmation.confirms(.record, now: 14), "something else than was asked about")
        XCTAssertFalse(confirmation.confirms(.record, now: 14 + DiscardConfirmation.interval + 1), "too late")
        confirmation.reset()
        XCTAssertFalse(confirmation.confirms(.record, now: 20))
    }

    func testScrollingCaptureAsksOnceSomethingWasStitched() {
        let state = ScrollCaptureState()
        state.frameCount = 1
        XCTAssertTrue(state.confirmsDiscard(.escape))
        XCTAssertNil(state.note)

        state.frameCount = 2
        XCTAssertFalse(state.confirmsDiscard(.escape))
        XCTAssertNotNil(state.note)
        XCTAssertFalse(state.confirmsDiscard(.newCapture))
        XCTAssertTrue(state.confirmsDiscard(.newCapture))
        XCTAssertNil(state.note)
    }

    func testScrollingCaptureLeavesTypingAndShortcutsToOtherWindows() {
        func action(_ key: UInt16, _ characters: String, _ modifiers: NSEvent.ModifierFlags = [], typing: Bool = false) -> ScrollCaptureController.KeyAction? {
            ScrollCaptureController.keyAction(key, characters: characters, modifiers: modifiers, isTyping: typing)
        }
        XCTAssertEqual(action(53, "\u{1b}"), .cancel)
        XCTAssertEqual(action(36, "\r"), .finish(.copy))
        XCTAssertEqual(action(49, " "), .finish(.save))
        XCTAssertEqual(action(31, "O", .shift), .finish(.ocr))
        XCTAssertEqual(action(17, "t"), .finish(.pin))
        XCTAssertNil(action(0, "a"))
        // Correcting recognized text in its window, and ⌘O or ⌘T there.
        for (key, characters) in [(UInt16(53), "\u{1b}"), (36, "\r"), (49, " "), (31, "o"), (17, "t")] {
            XCTAssertNil(action(key, characters, typing: true), characters)
            XCTAssertNil(action(key, characters, .command), characters)
        }
    }

    func testScrollingCaptureSaysWhenTheScreenCannotBeRead() {
        let state = ScrollCaptureState()
        for _ in 0..<4 { state.noteRead(succeeded: false) }
        XCTAssertFalse(state.cannotRead)
        state.noteRead(succeeded: false)
        XCTAssertTrue(state.cannotRead)
        state.noteRead(succeeded: true)
        XCTAssertFalse(state.cannotRead)
    }

    func testRecognizedTextIsHandedOnOnceWhicheverReadingFindsIt() {
        var texts: [String] = []
        let first = OCRFirstText { texts.append($0) }
        // Nothing found in the first language, then found in the second.
        first.finish(first.beginReading(), with: " \n")
        XCTAssertEqual(texts, [])
        first.finish(first.beginReading(), with: "Hello")
        XCTAssertEqual(texts, ["Hello"])
        // Reading again must not add the image a second time.
        first.finish(first.beginReading(), with: "Hallo")
        XCTAssertEqual(texts, ["Hello"])

        // The language was changed before the first reading ended: only the later one counts.
        texts = []
        let changed = OCRFirstText { texts.append($0) }
        let slow = changed.beginReading()
        let latest = changed.beginReading()
        changed.finish(slow, with: "He11o")
        XCTAssertEqual(texts, [])
        changed.finish(latest, with: "Hello")
        XCTAssertEqual(texts, ["Hello"])
    }

    @MainActor
    func testTextIsReadWithTheScaleOfItsCapture() throws {
        var scale: CGFloat?
        let canvas = try makeTestCanvas(selection: CGRect(x: 50, y: 50, width: 300, height: 200)) { result in
            if case let .ocr(_, scaleFactor) = result { scale = scaleFactor }
        }
        canvas.keyDown(with: try keyEvent("o", 31))
        XCTAssertEqual(scale, 1, "the test display's, whatever the main screen's is")
    }

    func testWindowFillingTheDisplayIsTold() {
        let display = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        XCTAssertTrue(ScreenCaptureService.fillsDisplay(display, displayBounds: display))
        XCTAssertFalse(ScreenCaptureService.fillsDisplay(
            CGRect(x: 1512, y: 25, width: 1920, height: 1000), displayBounds: display
        ))
    }

    func testPreferencesTabFromAutomationURL() throws {
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://preferences?tab=record"))),
            .openPreferences(tab: "record")
        )
        XCTAssertEqual(PrefCategory.fromAutomationTab("record"), .record)
        // Quick Start became the welcome window, shown from General.
        XCTAssertEqual(PrefCategory.fromAutomationTab(" Quick-Start "), .general)
        XCTAssertEqual(PrefCategory.fromAutomationTab("hotkeys"), .hotkeys)
        XCTAssertEqual(PrefCategory.fromAutomationTab("shortcuts"), .hotkeys)
        XCTAssertEqual(PrefCategory.fromAutomationTab("watermark"), .beautify)
        XCTAssertEqual(PrefCategory.fromAutomationTab("automation"), .advanced)
        XCTAssertEqual(PrefCategory.fromAutomationTab("settings-file"), .advanced)
        XCTAssertEqual(PrefCategory.fromAutomationTab("save"), .output)
        XCTAssertEqual(PrefCategory.fromAutomationTab("shadow"), .beautify)
        XCTAssertEqual(PrefCategory.fromAutomationTab("frames"), .beautify)
        XCTAssertEqual(PrefCategory.fromAutomationTab("privacy"), .general)
        XCTAssertEqual(PrefCategory.fromAutomationTab("color"), .hotkeys)
        XCTAssertEqual(PrefCategory.fromAutomationTab("history"), .output)
        XCTAssertNil(PrefCategory.fromAutomationTab("nope"))
        for category in PrefCategory.allCases {
            XCTAssertEqual(PrefCategory.fromAutomationTab(category.rawValue), category)
        }
    }

    func testHistorySearchFindsNotes() {
        var item = ScreenshotHistoryItem(
            id: UUID(),
            createdAt: Date(),
            width: 120,
            height: 80,
            scaleFactor: 2.0,
            sourceAppName: "Safari",
            actionKind: .copy,
            savedFilePath: nil,
            imageFileName: "a.png",
            rawImageFileName: nil,
            annotations: [],
            note: ""
        )
        XCTAssertFalse(item.matches(query: "报销", filter: .all))
        item.note = "三月报销单"
        XCTAssertTrue(item.matches(query: "报销", filter: .all))
        XCTAssertTrue(item.matches(query: "safari", filter: .all))
        // The size is found as the card shows it and as people type it.
        for size in [item.dimensionText, "120x80", "120 x 80", "120×80"] {
            XCTAssertTrue(item.matches(query: size, filter: .all), size)
        }
    }

    func testHistoryEmptyStateTellsNoMatchFromNoHistory() {
        XCTAssertEqual(HistoryEmptyReason(itemCount: 3, isHistoryEnabled: true), .noMatch)
        XCTAssertEqual(HistoryEmptyReason(itemCount: 3, isHistoryEnabled: false), .noMatch)
        XCTAssertEqual(HistoryEmptyReason(itemCount: 0, isHistoryEnabled: true), .noneYet)
        XCTAssertEqual(HistoryEmptyReason(itemCount: 0, isHistoryEnabled: false), .turnedOff)
    }

    func testHistoryShiftRangeRunsFromAnchorToLead() {
        let ids = (0..<5).map { _ in UUID() }
        XCTAssertEqual(HistoryGridNavigation.range(in: ids, from: ids[1], to: ids[3]), Set(ids[1...3]))
        // Moving back toward the anchor shrinks the range, and past it goes the other way.
        XCTAssertEqual(HistoryGridNavigation.range(in: ids, from: ids[1], to: ids[1]), [ids[1]])
        XCTAssertEqual(HistoryGridNavigation.range(in: ids, from: ids[1], to: ids[0]), Set(ids[0...1]))
        XCTAssertNil(HistoryGridNavigation.range(in: ids, from: UUID(), to: ids[2]))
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

    func testLongChineseFileNamesStayWithinTheSystemLimit() throws {
        let long = String(repeating: "截图", count: 60) // 120 characters, 360 bytes
        let base = FilenameTemplateFormatter.sanitize(long)
        XCTAssertLessThanOrEqual(base.utf8.count, FilenameTemplateFormatter.maxBaseNameBytes)
        XCTAssertEqual(base.count, FilenameTemplateFormatter.maxBaseNameBytes / 3)
        XCTAssertTrue(long.hasPrefix(base))
        // Latin names under the limit are untouched.
        XCTAssertEqual(FilenameTemplateFormatter.sanitize("myShot_2026-12-15"), "myShot_2026-12-15")

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-longname-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let img = try XCTUnwrap(makePatternImage(width: 16, height: 16, scrollOffset: 0))
        XCTAssertNotNil(ClipboardService.saveImage(img, directory: tempDir.path, format: .Png, filenameTemplate: long))
    }

    func testExportKeepsTheCaptureColorSpace() throws {
        let p3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let ctx = try XCTUnwrap(CGContext(
            data: nil,
            width: 120,
            height: 80,
            bitsPerComponent: 8,
            bytesPerRow: 120 * 4,
            space: p3,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        ctx.setFillColor(CGColor(colorSpace: p3, components: [1, 0, 0, 1])!)
        ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        let source = try XCTUnwrap(ctx.makeImage())

        var config = AppConfigModel.defaultConfig()
        config.watermark_enabled = true
        config.watermark_text = "myShot"
        let exported = try XCTUnwrap(ImageExportEngine.renderExport(
            source: source,
            cropPx: CGRect(x: 10, y: 10, width: 80, height: 50),
            annotations: [],
            scale: 2,
            config: config,
            beautifyOverride: false
        ))
        XCTAssertEqual(exported.colorSpace?.name as String?, CGColorSpace.displayP3 as String)

        // An image without a usable RGB space renders as sRGB.
        XCTAssertEqual(ImageExportEngine.renderingColorSpace(for: nil).name as String?, CGColorSpace.sRGB as String)
    }

    func testDropShadowIsOnlyAddedToWindowCaptures() throws {
        let ctx = try XCTUnwrap(CGContext(
            data: nil,
            width: 120,
            height: 80,
            bitsPerComponent: 8,
            bytesPerRow: 120 * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        ctx.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        let source = try XCTUnwrap(ctx.makeImage())

        var config = AppConfigModel.defaultConfig()
        config.add_shadow = true
        config.shadow_size_px = 18
        config.auto_round_corners = false
        config.watermark_enabled = false

        // An area capture keeps the exact size of the selection: no transparent shadow margin.
        let area = try XCTUnwrap(ImageExportEngine.renderExport(
            source: source,
            cropPx: CGRect(x: 10, y: 10, width: 80, height: 50),
            annotations: [],
            scale: 1,
            config: config,
            beautifyOverride: false
        ))
        XCTAssertEqual(area.width, 80)
        XCTAssertEqual(area.height, 50)

        // A window capture gets the shadow, which makes the image larger.
        let window = try XCTUnwrap(ImageExportEngine.renderExport(
            source: source,
            cropPx: CGRect(x: 10, y: 10, width: 80, height: 50),
            annotations: [],
            scale: 1,
            config: config,
            beautifyOverride: false,
            isWindowCapture: true
        ))
        XCTAssertGreaterThan(window.width, 80)
        XCTAssertGreaterThan(window.height, 50)
    }

    func testWindowShapeMaskFollowsTheWindowCorners() throws {
        let window = try makeWindowImage(width: 100, height: 60, radius: 12, alpha: 1)
        let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
        let mask = try XCTUnwrap(WindowShapeMask.make(windowImage: window, windowRect: rect, cropRect: rect, scale: 1))
        XCTAssertEqual(mask.width, 100)
        XCTAssertEqual(mask.height, 60)
        XCTAssertEqual(try alphaAt(mask, x: 0, y: 0), 0)
        XCTAssertEqual(try alphaAt(mask, x: 99, y: 59), 0)
        XCTAssertEqual(try alphaAt(mask, x: 50, y: 30), 255)
        XCTAssertEqual(try alphaAt(mask, x: 0, y: 30), 255)

        // A see-through window keeps its whole inside; only its corners are cut.
        let glass = try makeWindowImage(width: 100, height: 60, radius: 12, alpha: 0.5)
        let glassMask = try XCTUnwrap(WindowShapeMask.make(windowImage: glass, windowRect: rect, cropRect: rect, scale: 1))
        XCTAssertEqual(try alphaAt(glassMask, x: 20, y: 20), 255)
        XCTAssertEqual(try alphaAt(glassMask, x: 0, y: 0), 0)

        // A window reaching past the display's left edge keeps square corners where it is cut off.
        let clipped = try XCTUnwrap(WindowShapeMask.make(
            windowImage: window,
            windowRect: CGRect(x: -20, y: 0, width: 100, height: 60),
            cropRect: CGRect(x: 0, y: 0, width: 80, height: 60),
            scale: 1
        ))
        XCTAssertEqual(clipped.width, 80)
        XCTAssertEqual(try alphaAt(clipped, x: 0, y: 0), 255)
        XCTAssertEqual(try alphaAt(clipped, x: 79, y: 0), 0)

        // An image that is mostly transparent is not taken for the window.
        let empty = try makeWindowImage(width: 100, height: 60, radius: 12, alpha: 0)
        XCTAssertNil(WindowShapeMask.make(windowImage: empty, windowRect: rect, cropRect: rect, scale: 1))
    }

    func testWindowCaptureCornersAreTransparent() throws {
        let source = try makeWindowImage(width: 120, height: 80, radius: 0, alpha: 1)
        var config = AppConfigModel.defaultConfig()
        config.add_shadow = false
        config.auto_round_corners = false
        config.watermark_enabled = false
        let crop = CGRect(x: 10, y: 10, width: 100, height: 60)

        // With the window's outline, its corners are cut along it.
        let window = try makeWindowImage(width: 100, height: 60, radius: 12, alpha: 1)
        let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
        let mask = try XCTUnwrap(WindowShapeMask.make(windowImage: window, windowRect: rect, cropRect: rect, scale: 1))
        let shaped = try XCTUnwrap(ImageExportEngine.renderExport(
            source: source, cropPx: crop, annotations: [], scale: 1, config: config,
            beautifyOverride: false, isWindowCapture: true, windowMask: mask
        ))
        XCTAssertEqual(shaped.width, 100)
        XCTAssertEqual(try alphaAt(shaped, x: 0, y: 0), 0)
        XCTAssertEqual(try alphaAt(shaped, x: 50, y: 30), 255)

        // Without it, a window capture still gets the usual window corner.
        let fallback = try XCTUnwrap(ImageExportEngine.renderExport(
            source: source, cropPx: crop, annotations: [], scale: 1, config: config,
            beautifyOverride: false, isWindowCapture: true
        ))
        XCTAssertEqual(fallback.width, 100)
        XCTAssertEqual(try alphaAt(fallback, x: 0, y: 0), 0)

        // An area capture with rounding off keeps square corners, and ignores a window outline.
        let area = try XCTUnwrap(ImageExportEngine.renderExport(
            source: source, cropPx: crop, annotations: [], scale: 1, config: config,
            beautifyOverride: false, windowMask: mask
        ))
        XCTAssertEqual(try alphaAt(area, x: 0, y: 0), 255)
    }

    func testBeautifiedWindowShowsNothingFromBehindItsCorners() throws {
        // Green everywhere: what is left in the window's corners came from behind it.
        let source = try makeSolidImage(width: 120, height: 80, red: 0, green: 255, blue: 0)
        let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
        let window = try makeWindowImage(width: 100, height: 60, radius: 26, alpha: 1)
        let mask = try XCTUnwrap(WindowShapeMask.make(windowImage: window, windowRect: rect, cropRect: rect, scale: 1))
        var config = AppConfigModel.defaultConfig()
        config.watermark_enabled = false
        config.corner_radius_px = 0
        config.beautify_padding_px = 16
        config.beautify_preset = .transparent
        config.beautify_frame_style = .none
        let framed = try XCTUnwrap(ImageExportEngine.renderExport(
            source: source, cropPx: CGRect(x: 10, y: 10, width: 100, height: 60), annotations: [], scale: 1,
            config: config, beautifyOverride: true, isWindowCapture: true, windowMask: mask
        ))
        XCTAssertEqual(framed.width, 132)
        // Inside a 12 px card corner, outside the window's 26 px one.
        XCTAssertLessThan(try rgbaAt(framed, x: 16 + 5, y: 16 + 5)[1], 60)
        XCTAssertGreaterThan(try rgbaAt(framed, x: 16 + 50, y: 16 + 30)[1], 200)

        config.beautify_frame_style = .iPadPro
        let device = try XCTUnwrap(ImageExportEngine.renderExport(
            source: source, cropPx: CGRect(x: 10, y: 10, width: 100, height: 60), annotations: [], scale: 1,
            config: config, beautifyOverride: true, isWindowCapture: true, windowMask: mask
        ))
        let screenX = (device.width - 100) / 2
        let screenY = (device.height - 60) / 2
        XCTAssertLessThan(try rgbaAt(device, x: screenX + 6, y: screenY + 6)[1], 60)
        XCTAssertGreaterThan(try rgbaAt(device, x: device.width / 2, y: device.height / 2)[1], 200)
    }

    func testSeveralWindowsGetTheWatermarkToo() throws {
        let source = try makeSolidImage(width: 400, height: 200, red: 0, green: 0, blue: 0)
        let rects = [CGRect(x: 0, y: 0, width: 180, height: 200), CGRect(x: 200, y: 0, width: 200, height: 200)]
        var config = AppConfigModel.defaultConfig()
        config.add_shadow = true
        config.shadow_size_px = 20
        config.watermark_text = "WWWW"
        config.watermark_position = .bottomRight
        config.watermark_opacity = 1
        config.watermark_font_size = 24
        config.watermark_color = .white

        func brightPixels(in image: CGImage) throws -> [(x: Int, y: Int)] {
            let bytes = try rgbaBytes(of: image)
            return (0..<image.width * image.height).filter { bytes[$0 * 4] > 200 }.map { (x: $0 % image.width, y: $0 / image.width) }
        }
        config.watermark_enabled = false
        let plain = try XCTUnwrap(ImageExportEngine.renderMultiWindowExport(source: source, rectsPx: rects, scale: 1, config: config))
        XCTAssertTrue(try brightPixels(in: plain).isEmpty)

        config.watermark_enabled = true
        let marked = try XCTUnwrap(ImageExportEngine.renderMultiWindowExport(source: source, rectsPx: rects, scale: 1, config: config))
        XCTAssertEqual(marked.width, plain.width)
        let text = try brightPixels(in: marked)
        XCTAssertFalse(text.isEmpty)
        // At the bottom right of the windows, clear of the shadow around them.
        let pad = (marked.width - 400) / 2
        XCTAssertGreaterThan(pad, 0)
        XCTAssertTrue(text.allSatisfy { $0.x > pad + 200 && $0.x < pad + 400 && $0.y > pad + 100 && $0.y < pad + 200 })
    }

    func testBuiltInWatermarkPresetNamesFollowTheLanguage() {
        for preset in WatermarkPreset.builtInPresets() {
            let english = preset.displayName(isEnglish: true)
            XCTAssertTrue(english.allSatisfy(\.isASCII), english)
            var renamed = preset
            renamed.name = "我的水印"
            XCTAssertEqual(renamed.displayName(isEnglish: true), "我的水印")
        }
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

    func testSideHandlesResizeTextAndStamps() {
        let style = FfiAnnotationStyle(color: .red, stroke_width: 4, font_size: 20)
        let items: [AnnotationItem] = [
            .text(position: FfiPoint(x: 140, y: 140), content: "Hello", style: style),
            .stamp(position: FfiPoint(x: 200, y: 150), symbol: StampSymbols.all[0], size: 40)
        ]
        for item in items {
            let box = item.boundingBox
            // Right handle: wider, and the left edge stays.
            let right = item.resized(
                from: box, to: CGRect(x: box.minX, y: box.minY, width: box.width * 1.5, height: box.height)
            ).boundingBox
            XCTAssertGreaterThan(right.width, box.width * 1.2)
            XCTAssertGreaterThan(right.height, box.height * 1.2)
            XCTAssertEqual(right.minX, box.minX, accuracy: 0.1)
            XCTAssertEqual(right.minY, box.minY, accuracy: 0.1)
            // Left handle: wider too, and the right edge stays.
            let left = item.resized(
                from: box,
                to: CGRect(x: box.minX - box.width * 0.5, y: box.minY, width: box.width * 1.5, height: box.height)
            ).boundingBox
            XCTAssertEqual(left.width, right.width, accuracy: 0.1)
            XCTAssertEqual(left.maxX, box.maxX, accuracy: 0.1)
            // Top handle, down to the smallest size: the bottom edge stays instead of moving along.
            let top = item.resized(
                from: box, to: CGRect(x: box.minX, y: box.maxY - 8, width: box.width, height: 8)
            ).boundingBox
            XCTAssertLessThan(top.height, box.height)
            XCTAssertEqual(top.maxY, box.maxY, accuracy: 0.1)
            XCTAssertEqual(top.minX, box.minX, accuracy: 0.1)
        }
    }

    func testDraggingAnAnnotationThatSticksOutDoesNotMakeItJump() {
        let area = CGRect(x: 100, y: 100, width: 200, height: 100)
        func move(_ dx: CGFloat, _ dy: CGFloat, _ box: CGRect) -> CGVector {
            AnnotationItem.limitedMove(CGVector(dx: dx, dy: dy), of: box, within: area)
        }
        // Inside: stops at the edges.
        let inside = CGRect(x: 150, y: 120, width: 50, height: 20)
        XCTAssertEqual(move(10, -5, inside), CGVector(dx: 10, dy: -5))
        XCTAssertEqual(move(-500, 500, inside), CGVector(dx: -50, dy: 60))
        // Past both sides, as after making the selection smaller: moves with the pointer, and
        // keeps covering the selection.
        let wide = CGRect(x: 80, y: 120, width: 260, height: 20)
        XCTAssertEqual(move(3, 0, wide), CGVector(dx: 3, dy: 0))
        XCTAssertEqual(move(-3, 0, wide), CGVector(dx: -3, dy: 0))
        XCTAssertEqual(move(500, 0, wide), CGVector(dx: 20, dy: 0))
        XCTAssertEqual(move(-500, 0, wide), CGVector(dx: -40, dy: 0))
        // Past one side: goes back in freely, but no further out.
        let left = CGRect(x: 80, y: 120, width: 50, height: 20)
        XCTAssertEqual(move(1, 0, left), CGVector(dx: 1, dy: 0))
        XCTAssertEqual(move(-5, 0, left), CGVector(dx: 0, dy: 0))
    }

    func testResizingTextOnAnImageShownSmallerDoesNotJump() {
        func fontSize(_ item: AnnotationItem) -> Float {
            guard case let .text(_, _, style) = item else { return -1 }
            return style.font_size
        }
        // 20 pt text on an image shown at a quarter of its size.
        let shown = AnnotationItem.text(
            position: FfiPoint(x: 40, y: 40), content: "Hello",
            style: FfiAnnotationStyle(color: .red, stroke_width: 1, font_size: 5)
        )
        let box = shown.boundingBox
        func resized(by factor: CGFloat, scale: CGFloat) -> AnnotationItem {
            shown.resized(
                from: box,
                to: CGRect(x: box.minX, y: box.minY, width: box.width * factor, height: box.height * factor),
                scale: scale
            )
        }
        XCTAssertEqual(fontSize(resized(by: 1.2, scale: 0.25)), 6, accuracy: 0.01)
        XCTAssertEqual(fontSize(resized(by: 0.1, scale: 0.25)), 3, accuracy: 0.01, "12 pt in the image")
        XCTAssertEqual(fontSize(resized(by: 100, scale: 0.25)), 18, accuracy: 0.01, "72 pt in the image")

        // The scroll wheel goes on from the size there is, too.
        let range = AnnotationStyleMemory.fontSizeRange
        XCTAssertEqual(AnnotationStyleMemory.stepped(5, by: 2, in: range), 7)
        XCTAssertEqual(AnnotationStyleMemory.stepped(5, by: -2, in: range), 5)
        XCTAssertEqual(AnnotationStyleMemory.stepped(13, by: -2, in: range), 12)
        XCTAssertEqual(AnnotationStyleMemory.stepped(71, by: 2, in: range), 72)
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

        let rec1 = recordAndWait(
            store,
            image: img,
            rawImage: img,
            annotations: [sampleAnn],
            actionKind: .save,
            sourceAppName: "Xcode",
            savedFilePath: "/tmp/Xcode_shot.png"
        )
        let rec2 = recordAndWait(
            store,
            image: img,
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

        // Saving an entry from history later on is remembered, also after a relaunch.
        XCTAssertEqual(store.filteredItems(query: "", filter: .saved).count, 1)
        if let id = rec2?.id {
            store.markSaved(id: id, path: "/tmp/Safari_shot.png")
            XCTAssertEqual(store.filteredItems(query: "", filter: .saved).count, 2)
            store.waitForPendingWrites()
            let reopened = ScreenshotHistoryStore(directoryURL: tempDir)
            XCTAssertEqual(reopened.items.first(where: { $0.id == id })?.savedFilePath, "/tmp/Safari_shot.png")
        }

        if let id = rec2?.id {
            let bytesBefore = store.totalBytes
            store.delete(id: id)
            XCTAssertEqual(store.items.count, 1)
            XCTAssertLessThan(store.totalBytes, bytesBefore)
            XCTAssertGreaterThan(store.totalBytes, 0)
            XCTAssertEqual(store.undoableDeleteCount, 1)

            // Undo puts it back in its old place, files and size included.
            XCTAssertEqual(store.undoDelete(), 1)
            XCTAssertEqual(store.items.map(\.id).first, id)
            XCTAssertEqual(store.totalBytes, bytesBefore)
            XCTAssertEqual(store.undoableDeleteCount, 0)
            XCTAssertNotNil(store.loadImage(for: store.items[0]))

            // Once final, the files are gone and there is nothing left to undo.
            let url = store.imageURL(for: store.items[0])
            store.delete(ids: [id])
            store.waitForPendingWrites()
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
            XCTAssertEqual(store.undoDelete(), 0)
        }

        store.clearAll()
        XCTAssertEqual(store.items.count, 0)
        XCTAssertEqual(store.totalBytes, 0)
    }

    func testHistoryThumbnailLoadsOffMainAndIsShared() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-thumb-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        guard let img = makePatternImage(width: 1200, height: 800, scrollOffset: 0),
              let item = recordAndWait(store, image: img, actionKind: .copy) else {
            return XCTFail("Failed to record a history entry")
        }
        XCTAssertNil(store.cachedThumbnail(for: item), "Nothing is decoded until a card asks for it")

        // Two cards asking at once share one decode and both get the image.
        let first = expectation(description: "first thumbnail")
        let second = expectation(description: "second thumbnail")
        var images: [NSImage?] = []
        store.loadThumbnail(for: item) { image in
            XCTAssertTrue(Thread.isMainThread)
            images.append(image)
            first.fulfill()
        }
        store.loadThumbnail(for: item) { image in
            images.append(image)
            second.fulfill()
        }
        wait(for: [first, second], timeout: 10)

        XCTAssertEqual(images.count, 2)
        guard let thumb = images.first ?? nil else { return XCTFail("Thumbnail was not decoded") }
        XCTAssertTrue(images.last ?? nil === thumb)
        XCTAssertLessThanOrEqual(max(thumb.size.width, thumb.size.height), 520)
        XCTAssertTrue(store.cachedThumbnail(for: item) === thumb)
    }

    func testSavingFromTheThumbnailIsRememberedInHistory() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-link-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 80,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let image = try XCTUnwrap(ctx.makeImage())
        let first = try XCTUnwrap(recordAndWait(store, image: image, actionKind: .copy))
        let second = try XCTUnwrap(recordAndWait(store, image: image, actionKind: .copy))

        // Usually the entry is written long before Save is clicked, but it can be the other way round.
        let entryFirst = HistoryEntryLink(store: store)
        entryFirst.recorded(first)
        XCTAssertNil(store.items.first { $0.id == first.id }?.savedFilePath)
        entryFirst.saved(to: "/tmp/first.png")
        XCTAssertEqual(store.items.first { $0.id == first.id }?.savedFilePath, "/tmp/first.png")

        let saveFirst = HistoryEntryLink(store: store)
        saveFirst.saved(to: "/tmp/second.png")
        XCTAssertNil(store.items.first { $0.id == second.id }?.savedFilePath)
        saveFirst.recorded(second)
        XCTAssertEqual(store.items.first { $0.id == second.id }?.savedFilePath, "/tmp/second.png")

        // History turned off, or the entry could not be written: nothing to mark.
        let unrecorded = HistoryEntryLink(store: store)
        unrecorded.recorded(nil)
        unrecorded.saved(to: "/tmp/third.png")
        XCTAssertEqual(store.items.count, 2)
    }

    func testTextReadFromAScrollingCaptureIsAddedToItsEntry() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-note-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))
        let item = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .scroll))

        // Reading can end before the entry is written, or long after.
        let textFirst = HistoryEntryLink(store: store)
        textFirst.recognized("quarterly report")
        XCTAssertTrue(store.filteredItems(query: "quarterly", filter: .all).isEmpty)
        textFirst.recorded(item)
        XCTAssertEqual(store.filteredItems(query: "quarterly", filter: .all).map(\.id), [item.id])

        let entryFirst = HistoryEntryLink(store: store)
        entryFirst.recorded(item)
        entryFirst.recognized("annual report")
        XCTAssertEqual(store.items.first?.note, "annual report")
    }

    func testClearingHistoryIncludesACaptureStillBeingWritten() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-clear-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))

        var cleared: ScreenshotHistoryItem?
        var completions = 0
        store.record(image: img, actionKind: .copy) { cleared = $0; completions += 1 }
        store.clearAll()
        store.record(image: img, actionKind: .save)
        store.waitForPendingWrites()

        XCTAssertEqual(completions, 1)
        XCTAssertNil(cleared)
        XCTAssertEqual(store.items.map(\.actionKind), [.save], "one taken after clearing stays")
        let images = try FileManager.default.contentsOfDirectory(atPath: tempDir.path).filter { $0.hasSuffix(".png") }
        XCTAssertEqual(images, store.items.map(\.imageFileName), "its image is gone too")
    }

    func testCountdownSaysHowToCancelOnlyWhenItCanBe() throws {
        let withHotkey = try XCTUnwrap(CountdownHUDController.cancelHint(hotkey: "Ctrl + Shift + D", hidesMenuBarIcon: true))
        XCTAssertTrue(withHotkey.contains("⌃⇧D"), withHotkey)
        XCTAssertNotNil(CountdownHUDController.cancelHint(hotkey: "", hidesMenuBarIcon: false))
        XCTAssertNil(CountdownHUDController.cancelHint(hotkey: "", hidesMenuBarIcon: true))
    }

    func testHistoryKeepsDamagedIndexAndReportsIt() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-index-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let indexURL = tempDir.appendingPathComponent("history.json")
        try Data("{ not json".utf8).write(to: indexURL)

        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: indexURL.path), "The damaged index is moved aside, not overwritten")
        let backups = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
            .filter { $0.hasPrefix("history.damaged-") && $0.hasSuffix(".json") }
        XCTAssertEqual(backups.count, 1)
        if let backup = backups.first {
            let kept = try Data(contentsOf: tempDir.appendingPathComponent(backup))
            XCTAssertEqual(String(decoding: kept, as: UTF8.self), "{ not json")
        }

        // Found before anyone listened: reported as soon as a handler is set, and only once.
        var messages: [String] = []
        store.onProblem = { messages.append($0) }
        store.onProblem = { messages.append($0) }
        XCTAssertEqual(messages.count, 1)
        XCTAssertTrue(messages.first?.contains("history.damaged-") == true)
    }

    func testHistoryKeepsReadableEntriesWhenOneIsDamaged() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-partial-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fm = FileManager.default
        let indexURL = tempDir.appendingPathComponent("history.json")
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))

        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let good = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .copy))
        let bad = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .copy))
        store.waitForPendingWrites()

        // An entry this version cannot read, such as one written by a later version.
        var entries = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: indexURL)) as? [[String: Any]])
        let badIndex = try XCTUnwrap(entries.firstIndex { $0["id"] as? String == bad.id.uuidString })
        entries[badIndex]["actionKind"] = "hologram"
        try JSONSerialization.data(withJSONObject: entries).write(to: indexURL)

        var messages: [String] = []
        let reopened = ScreenshotHistoryStore(directoryURL: tempDir)
        reopened.onProblem = { messages.append($0) }
        reopened.waitForPendingWrites()
        XCTAssertEqual(reopened.items.map(\.id), [good.id])
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(DamagedFile.backups(of: indexURL).count, 1)

        // The index is whole again, so it is not reported again. The image only the kept copy
        // lists survives the cleanup of unlisted images.
        messages = []
        let third = ScreenshotHistoryStore(directoryURL: tempDir)
        third.onProblem = { messages.append($0) }
        third.waitForPendingWrites()
        XCTAssertEqual(third.items.map(\.id), [good.id])
        XCTAssertTrue(messages.isEmpty)
        XCTAssertEqual(DamagedFile.backups(of: indexURL).count, 1)
        XCTAssertTrue(fm.fileExists(atPath: tempDir.appendingPathComponent(bad.imageFileName).path))

        // Clearing history lets go of the copy, and its images go at the next launch.
        third.clearAll()
        third.waitForPendingWrites()
        XCTAssertTrue(DamagedFile.backups(of: indexURL).isEmpty)
        let fourth = ScreenshotHistoryStore(directoryURL: tempDir)
        fourth.waitForPendingWrites()
        XCTAssertFalse(fm.fileExists(atPath: tempDir.appendingPathComponent(bad.imageFileName).path))
    }

    func testCaptureTakenJustBeforeQuittingStaysInHistory() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-quit-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))
        let store = ScreenshotHistoryStore(directoryURL: tempDir)

        // As on quitting: the main queue runs nothing between the capture and the exit.
        var completions = 0
        store.record(image: img, actionKind: .copy) { _ in completions += 1 }
        ClipboardService.saveImageInBackground(img, directory: tempDir.path, format: .Png, filenameTemplate: "saved") { url in
            store.record(image: img, actionKind: .save, savedFilePath: url?.path)
        }
        ClipboardService.waitForPendingSaves()
        store.waitForPendingWrites()
        XCTAssertEqual(completions, 1)
        XCTAssertEqual(store.items.map(\.actionKind), [.save, .copy])

        let reopened = ScreenshotHistoryStore(directoryURL: tempDir)
        reopened.waitForPendingWrites()
        XCTAssertEqual(reopened.items.map(\.id), store.items.map(\.id))
        XCTAssertNotNil(reopened.items.last.flatMap { reopened.loadImage(for: $0) })

        // What was already done on quitting is not done again.
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(completions, 1)
        XCTAssertEqual(store.items.count, 2)
    }

    func testUnreadableIndexThatCannotBeMovedIsNotOverwritten() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-locked-\(UUID().uuidString)", isDirectory: true)
        let fm = FileManager.default
        let indexURL = tempDir.appendingPathComponent("history.json")
        defer {
            try? fm.setAttributes([.immutable: false], ofItemAtPath: indexURL.path)
            try? fm.removeItem(at: tempDir)
        }
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: indexURL)
        // Locked in Finder: it can be neither moved nor replaced.
        try fm.setAttributes([.immutable: true], ofItemAtPath: indexURL.path)

        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        XCTAssertTrue(DamagedFile.backups(of: indexURL).isEmpty)
        XCTAssertThrowsError(try DamagedFile.keepBeforeSaving(indexURL))
        XCTAssertFalse(AppConfigStore.load(from: indexURL).isKept)

        // Once it can be, the next save keeps it first.
        try fm.setAttributes([.immutable: false], ofItemAtPath: indexURL.path)
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))
        let kept = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .copy))
        store.waitForPendingWrites()
        let backup = try XCTUnwrap(DamagedFile.backups(of: indexURL).first)
        XCTAssertEqual(try String(contentsOf: backup, encoding: .utf8), "{ not json")
        XCTAssertEqual(ScreenshotHistoryStore(directoryURL: tempDir).items.map(\.id), [kept.id])
    }

    func testDamagedCopiesFromTheSameSecondAreAllKept() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-copies-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let url = tempDir.appendingPathComponent("config.json")
        let now = Date()
        for text in ["one", "two", "three"] {
            try Data(text.utf8).write(to: url)
            XCTAssertNotNil(DamagedFile.moveAside(url, date: now))
        }
        let kept = try DamagedFile.backups(of: url).map { try String(contentsOf: $0, encoding: .utf8) }
        XCTAssertEqual(Set(kept), ["one", "two", "three"])
    }

    func testHistoryRemovesImagesNoEntryListsAtLaunch() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-orphans-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))

        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let kept = try XCTUnwrap(recordAndWait(store, image: img, rawImage: img, actionKind: .copy))
        store.waitForPendingWrites()

        // Left behind by a force-quit while a delete could still be undone.
        let orphanID = UUID().uuidString
        let fm = FileManager.default
        for name in ["\(orphanID).png", "\(orphanID)_raw.png", "notes.txt", "holiday.png"] {
            try Data([0x89, 0x50]).write(to: tempDir.appendingPathComponent(name))
        }

        let reopened = ScreenshotHistoryStore(directoryURL: tempDir)
        reopened.waitForPendingWrites()
        XCTAssertEqual(reopened.items.map(\.id), [kept.id])
        XCTAssertFalse(fm.fileExists(atPath: tempDir.appendingPathComponent("\(orphanID).png").path))
        XCTAssertFalse(fm.fileExists(atPath: tempDir.appendingPathComponent("\(orphanID)_raw.png").path))
        // Listed images, the index, and files myShot did not name are left alone.
        XCTAssertTrue(fm.fileExists(atPath: tempDir.appendingPathComponent(kept.imageFileName).path))
        XCTAssertTrue(fm.fileExists(atPath: tempDir.appendingPathComponent(try XCTUnwrap(kept.rawImageFileName)).path))
        XCTAssertTrue(fm.fileExists(atPath: tempDir.appendingPathComponent("history.json").path))
        XCTAssertTrue(fm.fileExists(atPath: tempDir.appendingPathComponent("notes.txt").path))
        XCTAssertTrue(fm.fileExists(atPath: tempDir.appendingPathComponent("holiday.png").path))

        XCTAssertTrue(ScreenshotHistoryStore.isHistoryImageFileName("\(orphanID)_raw.png"))
        XCTAssertFalse(ScreenshotHistoryStore.isHistoryImageFileName("\(orphanID).jpg"))
    }

    func testCaptureTheIndexMissedIsListedAgain() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-missed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fm = FileManager.default
        let indexURL = tempDir.appendingPathComponent("history.json")
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))
        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let listed = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .save))
        let missed = try XCTUnwrap(recordAndWait(store, image: img, rawImage: img, actionKind: .copy))
        let deleted = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .copy))
        store.waitForPendingWrites()

        // As left by an index that could not be written after `missed` was taken; `deleted` was
        // taken out of it before.
        try JSONEncoder().encode([listed]).write(to: indexURL)
        let now = Date()
        func setAge(_ seconds: TimeInterval, _ name: String) throws {
            try fm.setAttributes([.modificationDate: now.addingTimeInterval(-seconds)], ofItemAtPath: tempDir.appendingPathComponent(name).path)
        }
        try setAge(300, deleted.imageFileName)
        try setAge(200, "history.json")
        try setAge(100, missed.imageFileName)
        // Cut off while it was being written.
        let cutOff = "\(UUID().uuidString).png"
        try Data([0x89, 0x50]).write(to: tempDir.appendingPathComponent(cutOff))

        // While another instance may still be writing, nothing is touched.
        let waiting = ScreenshotHistoryStore(directoryURL: tempDir, settlesImages: false)
        waiting.waitForPendingWrites()
        XCTAssertEqual(waiting.items.map(\.id), [listed.id])
        XCTAssertTrue(fm.fileExists(atPath: tempDir.appendingPathComponent(deleted.imageFileName).path))

        waiting.settleUnlistedImages()
        waiting.waitForPendingWrites()
        XCTAssertEqual(Set(waiting.items.map(\.id)), [listed.id, missed.id])
        let recovered = try XCTUnwrap(waiting.items.first { $0.id == missed.id })
        XCTAssertEqual(recovered.width, 32)
        XCTAssertEqual(recovered.height, 24)
        XCTAssertEqual(recovered.scaleFactor, 2, accuracy: 0.001)
        XCTAssertNil(recovered.rawImageFileName)
        XCTAssertNotNil(waiting.loadImage(for: recovered))
        XCTAssertFalse(fm.fileExists(atPath: tempDir.appendingPathComponent(deleted.imageFileName).path))
        XCTAssertFalse(fm.fileExists(atPath: tempDir.appendingPathComponent(cutOff).path))

        let reopened = ScreenshotHistoryStore(directoryURL: tempDir)
        XCTAssertEqual(reopened.items.map(\.id), waiting.items.map(\.id))
    }

    func testHistoryIsListedAgainWhenItsIndexIsGone() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-lost-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let indexURL = tempDir.appendingPathComponent("history.json")
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))
        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        var messages: [String] = []
        store.onProblem = { messages.append($0) }
        XCTAssertTrue(messages.isEmpty, "a new history has no index, which is not a problem")
        let first = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .copy))
        let second = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .copy))
        store.waitForPendingWrites()

        try FileManager.default.removeItem(at: indexURL)
        let reopened = ScreenshotHistoryStore(directoryURL: tempDir)
        reopened.onProblem = { messages.append($0) }
        reopened.waitForPendingWrites()
        XCTAssertEqual(Set(reopened.items.map(\.id)), [first.id, second.id])
        XCTAssertGreaterThan(reopened.totalBytes, 0)
        XCTAssertEqual(messages.count, 1)

        // One that could not be read is kept, and the captures are listed all the same.
        try Data("{ not json".utf8).write(to: indexURL)
        messages = []
        let damaged = ScreenshotHistoryStore(directoryURL: tempDir)
        damaged.onProblem = { messages.append($0) }
        damaged.waitForPendingWrites()
        XCTAssertEqual(Set(damaged.items.map(\.id)), [first.id, second.id])
        XCTAssertEqual(messages.count, 1)
        XCTAssertTrue(messages.first?.contains("history.damaged-") == true)

        // Cleared history stays empty.
        damaged.clearAll()
        damaged.waitForPendingWrites()
        XCTAssertTrue(ScreenshotHistoryStore(directoryURL: tempDir).items.isEmpty)
    }

    func testIndexThatCouldNotBeSavedIsTriedAgainOnQuitting() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-retry-\(UUID().uuidString)", isDirectory: true)
        let fm = FileManager.default
        let indexURL = tempDir.appendingPathComponent("history.json")
        defer {
            try? fm.setAttributes([.immutable: false], ofItemAtPath: indexURL.path)
            try? fm.removeItem(at: tempDir)
        }
        let img = try XCTUnwrap(makePatternImage(width: 32, height: 24, scrollOffset: 0))
        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        _ = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .copy))
        store.waitForPendingWrites()

        try fm.setAttributes([.immutable: true], ofItemAtPath: indexURL.path)
        _ = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .save))
        store.waitForPendingWrites()
        let listed = { try JSONDecoder().decode([ScreenshotHistoryItem].self, from: Data(contentsOf: indexURL)).count }
        XCTAssertEqual(try listed(), 1)

        try fm.setAttributes([.immutable: false], ofItemAtPath: indexURL.path)
        store.waitForPendingWrites()
        XCTAssertEqual(try listed(), 2)
    }

    func testConfigKeepsDamagedFileAndReportsIt() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-config-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let configURL = tempDir.appendingPathComponent("config.json")

        // No file yet: defaults, nothing to report.
        let missing = AppConfigStore.load(from: configURL)
        XCTAssertNil(missing.problem)
        XCTAssertEqual(missing.config.save_dir, AppConfigModel.defaultConfig().save_dir)

        // A saved config reads back as written.
        var custom = AppConfigModel.defaultConfig()
        custom.save_dir = "/tmp/myshot-custom"
        try AppConfigStore.write(custom, to: configURL)
        let saved = AppConfigStore.load(from: configURL)
        XCTAssertNil(saved.problem)
        XCTAssertEqual(saved.config.save_dir, "/tmp/myshot-custom")

        // Not valid JSON: defaults, the file is kept aside, and the problem names the backup.
        try Data("{ \"save_dir\": ".utf8).write(to: configURL)
        let damaged = AppConfigStore.load(from: configURL)
        XCTAssertEqual(damaged.config.save_dir, AppConfigModel.defaultConfig().save_dir)
        XCTAssertFalse(FileManager.default.fileExists(atPath: configURL.path), "The damaged config is moved aside, not overwritten")
        let backups = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
            .filter { $0.hasPrefix("config.damaged-") && $0.hasSuffix(".json") }
        XCTAssertEqual(backups.count, 1)
        XCTAssertTrue(damaged.problem?.contains(backups.first ?? "-") == true)
    }

    func testConfigThatCannotBeReadIsKeptAside() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-unreadable-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        // A folder in its place exists but cannot be read as a file.
        let configURL = tempDir.appendingPathComponent("config.json")
        try FileManager.default.createDirectory(at: configURL, withIntermediateDirectories: true)

        let loaded = AppConfigStore.load(from: configURL)
        XCTAssertFalse(FileManager.default.fileExists(atPath: configURL.path), "The next save must not replace it")
        let backup = try XCTUnwrap(DamagedFile.backups(of: configURL).first)
        XCTAssertTrue(loaded.problem?.contains(backup.lastPathComponent) == true)
    }

    func testOneUnreadableWatermarkPresetKeepsTheOthers() throws {
        func presets(_ json: String) throws -> [WatermarkPreset] {
            try JSONDecoder().decode(AppConfigModel.self, from: Data(#"{"watermark_presets":\#(json)}"#.utf8)).watermark_presets
        }
        let builtIn = AppConfigModel.defaultConfig().watermark_presets

        let mixed = try presets(#"[{"name":"Mine","text":"© me","position":"sideways","opacity":0.4},{"name":"No text"},7]"#)
        XCTAssertEqual(mixed.map(\.name), ["Mine"])
        XCTAssertEqual(mixed.first?.position, .bottomRight, "an unknown position reads as the usual one")
        XCTAssertEqual(mixed.first?.opacity, 0.4)

        XCTAssertEqual(try presets("[]"), [], "an empty list stays empty")
        XCTAssertEqual(try presets(#"[{"name":"No text"}]"#), builtIn)
        XCTAssertEqual(try presets("7"), builtIn)

        let saved = try JSONEncoder().encode(builtIn)
        XCTAssertEqual(try JSONDecoder().decode([WatermarkPreset].self, from: saved), builtIn)
    }

    func testHistoryNeverStoresUnredactedRawImage() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-history-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let img = try XCTUnwrap(makePatternImage(width: 160, height: 100, scrollOffset: 0))
        let mosaic = AnnotationItem.mosaic(
            rect: FfiRect(min: FfiPoint(x: 10, y: 10), max: FfiPoint(x: 80, y: 40)),
            block_size: 12
        )

        let redacted = try XCTUnwrap(recordAndWait(
            store,
            image: img,
            rawImage: img,
            annotations: [mosaic],
            actionKind: .copy
        ))
        XCTAssertNil(redacted.rawImageFileName)
        XCTAssertTrue(redacted.annotations.isEmpty)
        let files = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
        XCTAssertFalse(files.contains { $0.hasSuffix("_raw.png") })
        // Re-edit falls back to the flattened (already redacted) image.
        let editable = try XCTUnwrap(store.loadEditable(for: redacted))
        XCTAssertTrue(editable.annotations.isEmpty)
    }

    func testEditingAgainWithoutTheOriginalDoesNotDrawAnnotationsTwice() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-history-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let finished = try XCTUnwrap(makePatternImage(width: 160, height: 100, scrollOffset: 0))
        let original = try XCTUnwrap(makePatternImage(width: 120, height: 80, scrollOffset: 0))
        let stamp = AnnotationItem.stamp(position: FfiPoint(x: 40, y: 40), symbol: StampSymbols.all[0], size: 40)
        let item = try XCTUnwrap(recordAndWait(
            store, image: finished, rawImage: original, annotations: [stamp], actionKind: .copy
        ))

        let whole = try XCTUnwrap(store.loadEditable(for: item))
        XCTAssertEqual(whole.image.width, 120)
        XCTAssertEqual(whole.annotations.count, 1)

        try FileManager.default.removeItem(at: tempDir.appendingPathComponent(try XCTUnwrap(item.rawImageFileName)))
        let flattened = try XCTUnwrap(store.loadEditable(for: item))
        XCTAssertEqual(flattened.image.width, 160)
        XCTAssertTrue(flattened.annotations.isEmpty, "they are in the image already")
    }

    func testCopiedImageReplacesTheClipboardAsPNGAndTIFF() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.setString("before", forType: .string))
        let image = try XCTUnwrap(makePatternImage(width: 160, height: 100, scrollOffset: 0))
        XCTAssertTrue(ClipboardService.copyImage(image, scaleFactor: 2, to: pasteboard))
        XCTAssertNil(pasteboard.string(forType: .string))
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            let copied = try XCTUnwrap(NSImage(data: try XCTUnwrap(pasteboard.data(forType: type))))
            XCTAssertEqual(copied.size.width, 80, accuracy: 0.5, "a Retina capture keeps its size on screen")
        }
    }

    func testHistoryMigrationRemovesLegacyUnredactedRawImage() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-history-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Simulate an entry written by an older version: final + raw PNG, mosaic annotation kept.
        let seed = ScreenshotHistoryStore(directoryURL: tempDir.appendingPathComponent("seed", isDirectory: true))
        let img = try XCTUnwrap(makePatternImage(width: 160, height: 100, scrollOffset: 0))
        let plain = try XCTUnwrap(recordAndWait(seed, image: img, rawImage: img, actionKind: .copy))
        let seedDir = seed.directoryURL
        let id = UUID()
        let finalName = "\(id.uuidString).png"
        let rawName = "\(id.uuidString)_raw.png"
        try FileManager.default.copyItem(at: seedDir.appendingPathComponent(plain.imageFileName), to: tempDir.appendingPathComponent(finalName))
        try FileManager.default.copyItem(at: seedDir.appendingPathComponent(try XCTUnwrap(plain.rawImageFileName)), to: tempDir.appendingPathComponent(rawName))

        let legacy = ScreenshotHistoryItem(
            id: id,
            createdAt: Date(),
            width: img.width,
            height: img.height,
            scaleFactor: 2.0,
            sourceAppName: "Safari",
            actionKind: .copy,
            savedFilePath: nil,
            imageFileName: finalName,
            rawImageFileName: rawName,
            annotations: [.mosaic(rect: FfiRect(min: FfiPoint(x: 0, y: 0), max: FfiPoint(x: 50, y: 50)), block_size: 10)],
            note: "keep me"
        )
        try JSONEncoder().encode([legacy]).write(to: tempDir.appendingPathComponent("history.json"))

        let store = ScreenshotHistoryStore(directoryURL: tempDir)
        let migrated = try XCTUnwrap(store.items.first)
        XCTAssertEqual(migrated.id, id)
        XCTAssertNil(migrated.rawImageFileName)
        XCTAssertTrue(migrated.annotations.isEmpty)
        XCTAssertEqual(migrated.note, "keep me")
        XCTAssertFalse(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent(rawName).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent(finalName).path))
    }

    func testImageFormatNeverWritesMismatchedExtension() throws {
        XCTAssertTrue(ImageFormatModel.Png.isEncodingSupported)
        XCTAssertTrue(ImageFormatModel.Jpeg.isEncodingSupported)
        XCTAssertEqual(ImageFormatModel.Webp.effectiveFormat, ImageFormatModel.Webp.isEncodingSupported ? .Webp : .Png)
        XCTAssertEqual(ImageFormatModel.selectableCases.contains(.Webp), ImageFormatModel.Webp.isEncodingSupported)

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-format-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let img = try XCTUnwrap(makePatternImage(width: 64, height: 48, scrollOffset: 0))

        for format in ImageFormatModel.allCases {
            let url = try XCTUnwrap(ClipboardService.saveImage(img, directory: tempDir.path, format: format, filenameTemplate: "shot_{date}_{time}"))
            let expected = format.effectiveFormat
            XCTAssertEqual(url.pathExtension, expected.fileExtension)
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
            XCTAssertEqual(CGImageSourceGetType(source) as String?, expected.utTypeIdentifier)
        }
    }

    func testSaveAsPicksTheFormatFromTheExtension() throws {
        XCTAssertEqual(ClipboardService.format(forFileURL: URL(fileURLWithPath: "/tmp/a.png")), .Png)
        XCTAssertEqual(ClipboardService.format(forFileURL: URL(fileURLWithPath: "/tmp/a.JPG")), .Jpeg)
        XCTAssertEqual(ClipboardService.format(forFileURL: URL(fileURLWithPath: "/tmp/a.jpeg")), .Jpeg)
        XCTAssertNil(ClipboardService.format(forFileURL: URL(fileURLWithPath: "/tmp/a.tiff")))

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-saveas-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let img = try XCTUnwrap(makePatternImage(width: 64, height: 48, scrollOffset: 0))
        let url = tempDir.appendingPathComponent("chosen.jpg")
        let written = expectation(description: "written")
        ClipboardService.writeImageInBackground(img, to: url, fallbackFormat: .Png, lossyQuality: 0.8) { ok in
            XCTAssertTrue(ok)
            written.fulfill()
        }
        wait(for: [written], timeout: 5)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, ImageFormatModel.Jpeg.utTypeIdentifier)
    }

    func testSavedRetinaCaptureRecordsItsResolution() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-dpi-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let img = try XCTUnwrap(makePatternImage(width: 64, height: 48, scrollOffset: 0))

        func dpi(of url: URL) throws -> Double? {
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            return (props?[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue
        }

        for format in [ImageFormatModel.Png, .Jpeg] {
            let retina = try XCTUnwrap(ClipboardService.saveImage(img, directory: tempDir.path, format: format, filenameTemplate: "retina", scaleFactor: 2))
            XCTAssertEqual(try XCTUnwrap(dpi(of: retina)), 144, accuracy: 0.5)
            // 1× captures keep the default resolution.
            let plain = try XCTUnwrap(ClipboardService.saveImage(img, directory: tempDir.path, format: format, filenameTemplate: "plain"))
            XCTAssertEqual(try dpi(of: plain) ?? 72, 72, accuracy: 0.5)
        }

        // History images too: they are the files dragged and exported from the history window.
        let store = ScreenshotHistoryStore(directoryURL: tempDir.appendingPathComponent("history", isDirectory: true))
        let entry = try XCTUnwrap(recordAndWait(store, image: img, actionKind: .copy))
        XCTAssertEqual(try XCTUnwrap(dpi(of: store.imageURL(for: entry))), 144, accuracy: 0.5)
        XCTAssertEqual(store.loadImage(for: entry)?.width, img.width, "the pixels stay the same")
    }

    // MARK: - v0.3.0 Tests

    func testV030RecordingConfigRoundTrip() throws {
        var config = AppConfigModel.defaultConfig()
        config.record_microphone = true
        config.record_camera_pip = true
        config.record_input_highlights = true

        let encoded = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(AppConfigModel.self, from: encoded)
        XCTAssertEqual(decoded.record_microphone, true)
        XCTAssertEqual(decoded.record_camera_pip, true)
        XCTAssertEqual(decoded.record_input_highlights, true)
    }

    func testDualAudioMixerMixingAndSoftClipping() {
        let mixer = DualAudioMixer()
        mixer.enqueueMicrophoneSamples([0.4, -0.4, 0.2, -0.2])
        let popped = mixer.dequeueMicrophoneSamples(count: 6)
        XCTAssertEqual(popped.count, 6)
        XCTAssertEqual(popped[0], 0.4, accuracy: 0.001)
        XCTAssertEqual(popped[4], 0.0, accuracy: 0.001)

        let mixed = DualAudioMixer.mixFloatSamples(
            system: [0.5, -0.9, 1.0, -1.0],
            mic: [0.2, -0.9, 1.0, -1.0],
            systemGain: 0.8,
            micGain: 1.0
        )
        XCTAssertEqual(mixed.count, 4)
        XCTAssertEqual(mixed[0], 0.6, accuracy: 0.001)
        // Soft-clipped peaks must remain strictly within (-1, 1)
        XCTAssertLessThan(abs(mixed[1]), 1.0)
        XCTAssertLessThan(abs(mixed[2]), 1.0)
        XCTAssertLessThan(abs(mixed[3]), 1.0)

        // Verify dual-buffer mixer outputs mic even when system audio buffer is completely empty (silent system)
        mixer.reset()
        mixer.enqueueMicrophoneSamples([0.5, 0.5, -0.5, -0.5])
        let micOnlyChunk = mixer.dequeueMixedChunk(frameCount: 2, includeSystem: true, includeMic: true)
        XCTAssertEqual(micOnlyChunk.count, 4)
        XCTAssertGreaterThan(micOnlyChunk[0], 0.4)
        XCTAssertLessThan(micOnlyChunk[2], -0.4)
    }

    func testSoundThatCameLateDoesNotStayBehindThePicture() {
        let mixer = DualAudioMixer()
        let tick = 960 * 2 // 20 ms
        func run(ticks: Int, isCaughtUp: Bool = true) {
            for _ in 0..<ticks {
                mixer.enqueueMicrophoneSamples([Float](repeating: 0.2, count: tick))
                _ = mixer.dequeueMixedChunk(frameCount: 960, includeSystem: false, includeMic: true)
                mixer.settleBacklog(isCaughtUp: isCaughtUp)
            }
        }
        /// Takes out what is still waiting (silence fills up the rest) and counts it.
        func drain() -> Int {
            mixer.dequeueMicrophoneSamples(count: tick * 100).filter { $0 != 0 }.count
        }

        // Half a second too much is cut within a second or so.
        mixer.enqueueMicrophoneSamples([Float](repeating: 0.2, count: tick * 25))
        run(ticks: DualAudioMixer.backlogWindowTicks)
        XCTAssertEqual(drain(), DualAudioMixer.backlogAfterCut)

        // While the file itself is behind, what waits is still needed.
        mixer.enqueueMicrophoneSamples([Float](repeating: 0.2, count: tick * 25))
        run(ticks: DualAudioMixer.backlogWindowTicks * 2, isCaughtUp: false)
        XCTAssertEqual(drain(), tick * 25)

        // A short wait, normal for sound that comes in pieces, is left alone.
        mixer.enqueueMicrophoneSamples([Float](repeating: 0.2, count: tick * 2))
        run(ticks: DualAudioMixer.backlogWindowTicks * 2)
        XCTAssertEqual(drain(), tick * 2)
    }

    func testSoftClippingHasNoJumpAndKeepsLouderSamplesLouder() {
        XCTAssertEqual(DualAudioMixer.softClip(0.5), 0.5)
        XCTAssertEqual(DualAudioMixer.softClip(-0.9), -0.9)
        // A jump in the curve is heard as a crackle on loud sound.
        var previous = DualAudioMixer.softClip(0)
        for step in 1...400 {
            let level = Float(step) * 0.005
            let value = DualAudioMixer.softClip(level)
            XCTAssertGreaterThanOrEqual(value, previous, "level \(level)")
            XCTAssertLessThan(value - previous, 0.0051, "level \(level)")
            XCTAssertLessThan(value, 1)
            XCTAssertEqual(DualAudioMixer.softClip(-level), -value)
            previous = value
        }
    }

    func testRecordingAreaIsCutToEvenPixelsNotSqueezed() {
        func area(_ width: CGFloat, _ height: CGFloat, scale: CGFloat, maxWidth: Int? = nil) -> (source: CGRect, width: Int, height: Int) {
            ScreenRecorderService.captureArea(
                selection: CGRect(x: 10, y: 20, width: width, height: height), pixelScale: scale, maxWidth: maxWidth
            )
        }
        // Odd on a 1× display: one pixel less, still one to one.
        let odd = area(301, 201, scale: 1)
        XCTAssertEqual(odd.source, CGRect(x: 10, y: 20, width: 300, height: 200))
        XCTAssertEqual(odd.width, 300)
        XCTAssertEqual(odd.height, 200)
        // On Retina whole points are always even.
        let retina = area(301, 201, scale: 2)
        XCTAssertEqual(retina.source, CGRect(x: 10, y: 20, width: 301, height: 201))
        XCTAssertEqual(retina.width, 602)
        XCTAssertEqual(retina.height, 402)
        // A GIF that is scaled down anyway keeps the whole selection.
        let gif = area(1201, 601, scale: 1, maxWidth: 960)
        XCTAssertEqual(gif.source, CGRect(x: 10, y: 20, width: 1201, height: 601))
        XCTAssertEqual(gif.width, 960)
        XCTAssertEqual(gif.height, 480)
    }

    func testRecordingUsesHEVCOnlyWhereH264CannotEncode() {
        let upTo4K: (CMVideoCodecType, Int, Int) -> Bool = { codec, width, _ in
            codec == kCMVideoCodecType_HEVC || width <= 4096
        }
        XCTAssertEqual(ScreenRecorderService.videoCodec(width: 1920, height: 1080, canEncode: upTo4K), .h264)
        XCTAssertEqual(ScreenRecorderService.videoCodec(width: 5120, height: 2880, canEncode: upTo4K), .hevc)
        // Neither: H.264, so that the writer reports what is wrong.
        XCTAssertEqual(ScreenRecorderService.videoCodec(width: 90_000, height: 90_000, canEncode: { _, _, _ in false }), .h264)
    }

    func testUnfinishedRecordingIsKeptOnlyIfItPlays() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-salvage-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        for name in ["broken.mp4", "broken.mov", "broken.gif"] {
            let url = tempDir.appendingPathComponent(name)
            try Data(repeating: 7, count: 4096).write(to: url)
            let salvaged = await ScreenRecorderService.salvagedRecording(at: url)
            XCTAssertNil(salvaged.playable, name)
            // Wherever a video went (some disks have no Trash), the user is told.
            XCTAssertEqual(salvaged.unplayable == nil, name == "broken.gif", name)
            if let note = salvaged.unplayable?.note { XCTAssertTrue(note.contains(name), note) }
        }
        let missing = await ScreenRecorderService.salvagedRecording(at: tempDir.appendingPathComponent("none.mov"))
        XCTAssertNil(missing.playable)
        XCTAssertNil(missing.unplayable)

        let good = tempDir.appendingPathComponent("good.mov")
        let writer = try ScreenRecorderService.makeWriter(url: good, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192_000
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let sample = try XCTUnwrap(DualAudioMixer.makeInterleavedStereoSampleBuffer(
            samples: [Float](repeating: 0.1, count: 96_000), pts: .zero
        ))
        XCTAssertTrue(input.append(sample))
        input.markAsFinished()
        await writer.finishWriting()
        let kept = await ScreenRecorderService.salvagedRecording(at: good)
        XCTAssertEqual(kept.playable, good)
        XCTAssertNil(kept.unplayable)
    }

    func testRecordingWriterLeavesAnOrdinaryFileWhenFinished() async throws {
        for (fileType, ext) in [(AVFileType.mp4, "mp4"), (AVFileType.mov, "mov")] {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("myShot-writer-\(UUID().uuidString).\(ext)")
            defer { try? FileManager.default.removeItem(at: url) }
            let writer = try ScreenRecorderService.makeWriter(url: url, fileType: fileType)
            XCTAssertEqual(writer.movieFragmentInterval.isValid, fileType == .mov)
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 192_000
            ])
            writer.add(input)
            XCTAssertTrue(writer.startWriting(), "\(ext): \(String(describing: writer.error))")
            writer.startSession(atSourceTime: .zero)
            // 25 seconds, so that at least two fragments are written.
            for second in 0..<25 {
                while !input.isReadyForMoreMediaData {
                    try await Task.sleep(nanoseconds: 2_000_000)
                }
                let sample = try XCTUnwrap(DualAudioMixer.makeInterleavedStereoSampleBuffer(
                    samples: [Float](repeating: 0.1, count: 96_000),
                    pts: CMTime(value: Int64(second), timescale: 1)
                ))
                XCTAssertTrue(input.append(sample))
            }
            input.markAsFinished()
            await writer.finishWriting()
            XCTAssertEqual(writer.status, .completed, "\(ext): \(String(describing: writer.error))")
            let duration = try await AVURLAsset(url: url).load(.duration)
            XCTAssertEqual(CMTimeGetSeconds(duration), 25, accuracy: 0.2)
            // Some players and editors cannot read fragmented files; a finished one must not be.
            // Look at the structure, not for the bytes "moof": the headers of fragments written on
            // the way may be left inside the media data, where players do not look.
            let data = try Data(contentsOf: url)
            let boxes = movieBoxes(in: data, range: 0..<data.count)
            let layout = boxes.map(\.type).joined(separator: " ")
            XCTAssertFalse(boxes.contains { $0.type == "moof" }, "\(ext) is still fragmented: \(layout)")
            let movie = try XCTUnwrap(boxes.first { $0.type == "moov" }, "\(ext): \(layout)")
            let movieParts = movieBoxes(in: data, range: movie.content).map(\.type)
            XCTAssertTrue(movieParts.contains("trak"), "\(ext): \(movieParts)")
            XCTAssertFalse(movieParts.contains("mvex"), "\(ext) still announces fragments: \(movieParts)")
        }
    }

    /// The boxes (atoms) directly inside `range` of an MP4 or MOV file.
    private func movieBoxes(in data: Data, range: Range<Int>) -> [(type: String, content: Range<Int>)] {
        func number(at offset: Int, bytes: Int) -> UInt64 {
            data[offset..<(offset + bytes)].reduce(0) { $0 << 8 | UInt64($1) }
        }
        var boxes: [(type: String, content: Range<Int>)] = []
        var offset = range.lowerBound
        while offset + 8 <= range.upperBound {
            var size = number(at: offset, bytes: 4)
            var header = 8
            let type = String(decoding: data[(offset + 4)..<(offset + 8)], as: UTF8.self)
            if size == 1, offset + 16 <= range.upperBound {
                size = number(at: offset + 8, bytes: 8)
                header = 16
            } else if size == 0 {
                size = UInt64(range.upperBound - offset)
            }
            guard size >= UInt64(header), size <= UInt64(range.upperBound - offset) else { break }
            let end = offset + Int(size)
            boxes.append((type: type, content: (offset + header)..<end))
            offset = end
        }
        return boxes
    }

    func testHeadsetMicrophone16kMonoResamplesTo48kStereo() throws {
        // Simulate a Bluetooth HFP headset mic (16kHz mono Float32)
        guard let inFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let outFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2, interleaved: true),
              let converter = AVAudioConverter(from: inFmt, to: outFmt),
              let inBuf = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: 320) else {
            return XCTFail("Failed to build audio formats for resampling test")
        }
        inBuf.frameLength = 320 // 20ms @ 16kHz
        if let ch = inBuf.floatChannelData?[0] {
            for i in 0..<320 {
                ch[i] = sinf(Float(i) * 0.25) * 0.6
            }
        }
        let converted = MicrophoneAudioCapturer.convertToInterleavedStereoFloat48k(
            buffer: inBuf,
            converter: converter,
            targetFormat: outFmt
        )
        XCTAssertNotNil(converted)
        // 320 frames @ 16kHz -> ~960 frames @ 48kHz -> ~1920 interleaved stereo samples
        XCTAssertGreaterThan(converted?.count ?? 0, 1500)
        let peak = converted?.map { abs($0) }.max() ?? 0
        XCTAssertGreaterThan(peak, 0.3)
    }

    func testKeystrokeFormatterOutput() {
        XCTAssertEqual(
            KeystrokeFormatter.format(keyCode: 8, charactersIgnoringModifiers: "c", modifiers: [.command]),
            "⌘ C"
        )
        XCTAssertEqual(
            KeystrokeFormatter.format(keyCode: 21, charactersIgnoringModifiers: "4", modifiers: [.command, .shift]),
            "⇧ ⌘ 4"
        )
        XCTAssertEqual(
            KeystrokeFormatter.format(keyCode: 49, charactersIgnoringModifiers: " ", modifiers: []),
            "Space"
        )
        XCTAssertEqual(
            KeystrokeFormatter.format(keyCode: 36, charactersIgnoringModifiers: "\r", modifiers: []),
            "↩"
        )
        XCTAssertEqual(
            KeystrokeFormatter.format(keyCode: 126, charactersIgnoringModifiers: nil, modifiers: [.option]),
            "⌥ ↑"
        )
    }

    func testSensitiveTextMatcherDetectsEmailsPhonesTokensAndSecrets() {
        let sample = """
        Contact: alice.dev@example.com or +86 138-1234-5678
        OpenAI: sk-proj-AbCdEfGhIjKlMnOpQrStUvWxYz123456
        GitHub: ghp_1234567890abcdefghijklmnopqrstuv
        Secret: api_key=mySuperSecretValue9988
        """
        let matches = SensitiveTextMatcher.findMatches(in: sample)
        let categories = Set(matches.map(\.category))
        XCTAssertTrue(categories.contains(.email))
        XCTAssertTrue(categories.contains(.phone))
        XCTAssertTrue(categories.contains(.token))
        XCTAssertTrue(categories.contains(.credential))
        XCTAssertTrue(matches.contains(where: { $0.matchedText == "alice.dev@example.com" }))
        XCTAssertTrue(matches.contains(where: { $0.matchedText.contains("138-1234-5678") }))
        XCTAssertTrue(matches.contains(where: { $0.matchedText.hasPrefix("sk-proj-") }))
        XCTAssertTrue(matches.contains(where: { $0.matchedText.hasPrefix("ghp_") }))
        XCTAssertTrue(matches.contains(where: { $0.matchedText == "mySuperSecretValue9988" }))
    }

    func testSensitiveTextMatcherKeepsWordsAndReadsPasswordsWithSymbols() {
        // "sk-" inside a word is not a key.
        XCTAssertTrue(SensitiveTextMatcher.findMatches(in: "risk-assessment-report-final").isEmpty)
        XCTAssertTrue(SensitiveTextMatcher.findMatches(in: "my-task-runner-config-file").isEmpty)
        XCTAssertEqual(
            SensitiveTextMatcher.findMatches(in: "key=sk-AbCdEfGhIjKlMnOpQrSt").map(\.matchedText),
            ["sk-AbCdEfGhIjKlMnOpQrSt"]
        )
        func secrets(_ text: String) -> [String] {
            SensitiveTextMatcher.findMatches(in: text).filter { $0.category == .credential }.map(\.matchedText)
        }
        XCTAssertEqual(secrets("password: P@ssw0rd!"), ["P@ssw0rd!"])
        XCTAssertEqual(secrets("密码：Abc123456"), ["Abc123456"])
        XCTAssertEqual(secrets("PASSWORD = \"hunter22\", next"), ["hunter22"])
        XCTAssertEqual(secrets("password: abc"), [])
    }

    func testSecretsAreFoundAsConfigFilesAndSettingsWriteThem() {
        func secrets(_ text: String) -> [String] {
            SensitiveTextMatcher.findMatches(in: text).filter { $0.category == .credential }.map(\.matchedText)
        }
        XCTAssertEqual(secrets(#""password": "hunter22","#), ["hunter22"])
        XCTAssertEqual(secrets(#"{\"client_secret\":\"q1w2e3r4\"}"#).count, 1)
        XCTAssertEqual(secrets("'api_key' => 'q1w2e3r4'"), ["q1w2e3r4"])
        XCTAssertEqual(secrets("API Key: q1w2e3r4t5"), ["q1w2e3r4t5"])
        XCTAssertEqual(secrets("Access Token: q1w2e3r4t5"), ["q1w2e3r4t5"])
        XCTAssertEqual(secrets("AWS_SECRET_ACCESS_KEY=wJalrXUtnFEMI/K7MDENG"), ["wJalrXUtnFEMI/K7MDENG"])
        XCTAssertEqual(secrets("資料庫密碼：Abc123456"), ["Abc123456"])
        XCTAssertEqual(secrets("DATABASE_URL=postgres://app:s3cr3t@db/main"), ["s3cr3t"])
        // Not secrets: an address with a port, and a sentence about passwords.
        XCTAssertEqual(secrets("http://localhost:8080/path"), [])
        XCTAssertEqual(secrets("Change your password in Settings"), [])
    }

    func testValueBesideItsLabelIsFoundInAnotherPiece() {
        func piece(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat = 0.2) -> (text: String, box: CGRect) {
            (text, CGRect(x: x, y: y, width: width, height: 0.03))
        }
        let form = [
            piece("User name", x: 0.1, y: 0.8), piece("alice2024", x: 0.5, y: 0.8),
            piece("API Key", x: 0.1, y: 0.7), piece("q1w2e3r4t5 Copy", x: 0.5, y: 0.701),
            piece("Password:", x: 0.1, y: 0.6), piece("correcthorse", x: 0.5, y: 0.6),
        ]
        let found = SensitiveTextMatcher.valuesBesideLabels(in: form)
        XCTAssertEqual(found.mapValues(\.matchedText), [3: "q1w2e3r4t5", 5: "correcthorse"])

        // Plain words beside a heading, a value on another row, and one to the left stay as they are.
        XCTAssertTrue(SensitiveTextMatcher.valuesBesideLabels(in: [
            piece("Password", x: 0.1, y: 0.8), piece("Required", x: 0.5, y: 0.8),
            piece("abc12345", x: 0.5, y: 0.7),
        ]).isEmpty)
        XCTAssertTrue(SensitiveTextMatcher.valuesBesideLabels(in: [
            piece("abc12345", x: 0.1, y: 0.8), piece("API Key", x: 0.5, y: 0.8),
        ]).isEmpty)
    }

    func testBarcodeServiceDetectsGeneratedQRCode() async throws {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else {
            return XCTFail("CIQRCodeGenerator unavailable")
        }
        let payload = "https://github.com/xmllein/myShot"
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else {
            return XCTFail("Failed to generate QR CIImage")
        }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let padded = scaled.composited(over: CIImage(color: .white).cropped(to: scaled.extent.insetBy(dx: -24, dy: -24)))
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(padded, from: padded.extent) else {
            return XCTFail("Failed to render QR CGImage")
        }

        let detected = await BarcodeService.detectBarcodes(in: cg)
        XCTAssertEqual(detected.count, 1)
        XCTAssertEqual(detected.first?.payload, payload)
        XCTAssertEqual(detected.first?.symbologyName, "QR Code")
        XCTAssertEqual(detected.first?.webURL?.absoluteString, payload)
    }

    func testScreenRecorderOffsetSampleBufferTimingShiftsPTSForPauseResume() throws {
        let samples = [Float](repeating: 0.25, count: 960 * 2)
        let originalPTS = CMTime(seconds: 12.5, preferredTimescale: 600)
        guard let original = DualAudioMixer.makeInterleavedStereoSampleBuffer(
            samples: samples,
            sampleRate: 48_000,
            pts: originalPTS
        ) else {
            return XCTFail("Failed to construct sample buffer")
        }

        // Zero offset returns original timing unchanged
        let unchanged = ScreenRecorderService.offsetSampleBufferTiming(original, by: .zero)
        XCTAssertNotNil(unchanged)
        XCTAssertEqual(
            CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(unchanged!)),
            12.5,
            accuracy: 1e-4
        )

        // 5-second pause offset shifts PTS backward by 5.0s so video stays aligned with paused audio
        let pauseOffset = CMTime(seconds: 5.0, preferredTimescale: 600)
        let shifted = ScreenRecorderService.offsetSampleBufferTiming(original, by: pauseOffset)
        XCTAssertNotNil(shifted)
        XCTAssertEqual(
            CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(shifted!)),
            7.5,
            accuracy: 1e-4
        )
    }

    func testSemanticVersionComparisonAndReleaseParsing() throws {
        let v031 = try XCTUnwrap(AppSemanticVersion(raw: "v0.3.1"))
        let v100Beta = try XCTUnwrap(AppSemanticVersion(raw: "1.0.0-beta.1"))
        let v100 = try XCTUnwrap(AppSemanticVersion(raw: "v1.0.0"))
        let v101 = try XCTUnwrap(AppSemanticVersion(raw: "1.0.1"))
        let v120 = try XCTUnwrap(AppSemanticVersion(raw: "1.2"))

        XCTAssertLessThan(v031, v100Beta)
        XCTAssertLessThan(v100Beta, v100)
        XCTAssertLessThan(v100, v101)
        XCTAssertLessThan(v101, v120)
        XCTAssertNil(AppSemanticVersion(raw: ""))
        XCTAssertNil(AppSemanticVersion(raw: "invalid"))

        let sampleJSON = """
        {
          "tag_name": "v1.1.0",
          "name": "myShot v1.1.0",
          "html_url": "https://github.com/xmllein/myShot/releases/tag/v1.1.0",
          "body": "Bug fixes and improvements",
          "published_at": "2026-12-20T00:00:00Z",
          "assets": [
            {
              "name": "myShot-v1.1.0-macos-arm64.dmg",
              "browser_download_url": "https://github.com/xmllein/myShot/releases/download/v1.1.0/myShot-v1.1.0-macos-arm64.dmg"
            },
            {
              "name": "myShot-v1.1.0-macos-universal.dmg",
              "browser_download_url": "https://github.com/xmllein/myShot/releases/download/v1.1.0/myShot-v1.1.0-macos-universal.dmg"
            }
          ]
        }
        """
        let armInfo = try UpdateCheckerService.parseReleaseResponse(data: Data(sampleJSON.utf8), preferredArch: "arm64")
        XCTAssertEqual(armInfo.tagName, "v1.1.0")
        XCTAssertEqual(armInfo.version, AppSemanticVersion(raw: "1.1.0"))
        XCTAssertEqual(armInfo.dmgDownloadURL?.lastPathComponent, "myShot-v1.1.0-macos-arm64.dmg")

        let intelInfo = try UpdateCheckerService.parseReleaseResponse(data: Data(sampleJSON.utf8), preferredArch: "x86_64")
        XCTAssertEqual(intelInfo.dmgDownloadURL?.lastPathComponent, "myShot-v1.1.0-macos-universal.dmg")

        // Verify opt-in default is strictly false (local-first)
        XCTAssertFalse(AppConfigModel.defaultConfig().check_updates_automatically)
    }

    func testUpdateCheckerFallsBackToWebRedirectOnRateLimit() async throws {
        let redirectURL = try XCTUnwrap(URL(string: "https://github.com/xmllein/myShot/releases/tag/v1.0.2"))
        let parsedArm = try UpdateCheckerService.parseLatestReleaseRedirectURL(redirectURL, preferredArch: "arm64")
        XCTAssertEqual(parsedArm.tagName, "v1.0.2")
        XCTAssertEqual(parsedArm.version, AppSemanticVersion(raw: "1.0.2"))
        XCTAssertEqual(
            parsedArm.dmgDownloadURL?.absoluteString,
            "https://github.com/xmllein/myShot/releases/download/v1.0.2/myShot-v1.0.2-macos-arm64.dmg"
        )

        let parsedIntel = try UpdateCheckerService.parseLatestReleaseRedirectURL(redirectURL, preferredArch: "x86_64")
        XCTAssertEqual(
            parsedIntel.dmgDownloadURL?.absoluteString,
            "https://github.com/xmllein/myShot/releases/download/v1.0.2/myShot-v1.0.2-macos-universal.dmg"
        )

        let invalidURL = try XCTUnwrap(URL(string: "https://github.com/xmllein/myShot/releases"))
        XCTAssertThrowsError(try UpdateCheckerService.parseLatestReleaseRedirectURL(invalidURL))

        var requestedURLs: [URL] = []
        let fallbackInfo = try await UpdateCheckerService.fetchLatestRelease(
            currentVersionString: "1.0.1",
            preferredArch: "arm64",
            dataLoader: { request in
                guard let url = request.url else { throw URLError(.badURL) }
                requestedURLs.append(url)
                if url == UpdateCheckerService.latestReleaseAPIURL {
                    let response = HTTPURLResponse(
                        url: url,
                        statusCode: 403,
                        httpVersion: "HTTP/1.1",
                        headerFields: ["X-RateLimit-Remaining": "0"]
                    )!
                    return (Data(), response)
                }
                XCTAssertEqual(request.httpMethod, "HEAD")
                let response = HTTPURLResponse(
                    url: redirectURL,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: nil
                )!
                return (Data(), response)
            }
        )
        XCTAssertEqual(requestedURLs, [UpdateCheckerService.latestReleaseAPIURL, UpdateCheckerService.latestReleasePageURL])
        XCTAssertEqual(fallbackInfo.tagName, "v1.0.2")
        XCTAssertEqual(fallbackInfo.htmlURL, redirectURL)
    }

    func testAutomationURLSchemeRouting() throws {
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://capture"))),
            .captureArea(delaySeconds: nil, beautify: false, ocr: false)
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://capture?delay=5&beautify=1"))),
            .captureArea(delaySeconds: 5, beautify: true, ocr: false)
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://capture-last"))),
            .captureLastArea
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://capture-window"))),
            .captureWindowUnderCursor
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://delayed?seconds=4"))),
            .delayedCapture(seconds: 4)
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://ocr"))),
            .captureOCR
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://record"))),
            .toggleRecording
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://pin"))),
            .pinFromClipboard
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://beautify"))),
            .beautifyClipboard
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://beautify?mode=capture"))),
            .captureArea(delaySeconds: nil, beautify: true, ocr: false)
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://history"))),
            .openHistory
        )
        XCTAssertEqual(
            AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot:///check-updates"))),
            AppDistribution.supportsInAppUpdateChecks ? .checkForUpdates : nil
        )
        XCTAssertNil(AutomationRouter.parse(url: try XCTUnwrap(URL(string: "https://example.com/capture"))))
        XCTAssertNil(AutomationRouter.parse(url: try XCTUnwrap(URL(string: "myshot://unknown-route"))))
    }

    func testGIFFrameSchedulerUsesRealDelaysAndMergesTooCloseFrames() {
        var scheduler = GIFFrameScheduler(frameBytes: 4, fps: 60, memoryBudgetBytes: 4 * 100)
        XCTAssertEqual(scheduler.maxFrames, 100)
        // 1/60 s is below the 0.02 s GIF minimum, so the nominal (last-frame) delay is clamped to it.
        XCTAssertEqual(scheduler.nominalDelay, GIFFrameScheduler.minFrameDelay, accuracy: 0.0001)
        XCTAssertEqual(GIFFrameScheduler(frameBytes: 4, fps: 15).nominalDelay, 1.0 / 15.0, accuracy: 0.0001)

        XCTAssertEqual(scheduler.offer(frameTime: 10.0), .hold)
        // 1/60 s later is under the 0.02 s GIF minimum: merged into the held frame.
        XCTAssertEqual(scheduler.offer(frameTime: 10.0 + 1.0 / 60.0), .skip)
        // The held frame's delay is measured from its own time, so merged frames are not lost time.
        guard case let .emitHeldAndHold(delay) = scheduler.offer(frameTime: 10.04) else {
            return XCTFail("Expected the held frame to be emitted")
        }
        XCTAssertEqual(delay, 0.04, accuracy: 0.0001)
        // A static stretch with no new frames keeps its real duration.
        guard case let .emitHeldAndHold(staticDelay) = scheduler.offer(frameTime: 13.04) else {
            return XCTFail("Expected the held frame to be emitted")
        }
        XCTAssertEqual(staticDelay, 3.0, accuracy: 0.0001)
        XCTAssertEqual(scheduler.acceptedFrames, 3)
        XCTAssertTrue(scheduler.hasHeldFrame)
        // Very long gaps are clamped to the largest delay a GIF frame can store.
        guard case let .emitHeldAndHold(longDelay) = scheduler.offer(frameTime: 2_000) else {
            return XCTFail("Expected the held frame to be emitted")
        }
        XCTAssertEqual(longDelay, GIFFrameScheduler.maxFrameDelay, accuracy: 0.0001)
        XCTAssertEqual(GIFFrameScheduler.Decision.skip, scheduler.offer(frameTime: 2_000.001))
    }

    func testGIFFrameDelaysAddUpToTheRecordedTime() {
        for fps in [15, 20, 24, 30] {
            var scheduler = GIFFrameScheduler(frameBytes: 4, fps: fps)
            XCTAssertNil(scheduler.earliestNextFrameTime)
            XCTAssertEqual(scheduler.offer(frameTime: 100), .hold)
            var total = 0.0
            // Ten seconds of a screen that changes with every frame.
            for frame in 1...(fps * 10) {
                let time = 100 + Double(frame) / Double(fps)
                guard case let .emitHeldAndHold(delay) = scheduler.offer(frameTime: time) else {
                    return XCTFail("\(fps) fps: frame \(frame) was not added")
                }
                // What a GIF can store: whole hundredths of a second, two at least.
                XCTAssertEqual(delay * 100, (delay * 100).rounded(), accuracy: 0.0001)
                XCTAssertGreaterThanOrEqual(delay, GIFFrameScheduler.minFrameDelay)
                total += delay
                XCTAssertEqual(total, time - 100, accuracy: 0.0051, "\(fps) fps, frame \(frame)")
            }
        }
    }

    func testGIFFrameAtTheEarliestTimeIsNotSkipped() throws {
        var scheduler = GIFFrameScheduler(frameBytes: 4, fps: 30)
        XCTAssertEqual(scheduler.offer(frameTime: 12_345.678), .hold)
        let next = try XCTUnwrap(scheduler.earliestNextFrameTime)
        let asTime = CMTime(seconds: next, preferredTimescale: 1_000_000)
        guard case .emitHeldAndHold = scheduler.offer(frameTime: CMTimeGetSeconds(asTime)) else {
            return XCTFail("Expected the frame to be added")
        }
    }

    func testGIFFileKeepsTheDelaysItIsGiven() throws {
        let delays = [0.02, 0.03, 0.04, 0.07, 0.29, 0.57, 0.58, 1.13]
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data as CFMutableData, UTType.gif.identifier as CFString, delays.count, nil))
        for index in delays.indices {
            let ctx = try XCTUnwrap(CGContext(
                data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            ctx.setFillColor(CGColor(red: CGFloat(index) / 8, green: 0.5, blue: 0.2, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            let image = try XCTUnwrap(ctx.makeImage())
            CGImageDestinationAddImage(destination, image, ScreenRecorderService.gifFrameProperties(delay: delays[index]) as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), delays.count)
        for (index, delay) in delays.enumerated() {
            let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])
            let gif = try XCTUnwrap(properties[kCGImagePropertyGIFDictionary] as? [CFString: Any])
            let stored = try XCTUnwrap(gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            XCTAssertEqual(stored, delay, accuracy: 0.0001)
        }
    }

    func testFrameSentDuringAPauseIsRecordedWhenResuming() {
        func time(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 600) }
        // Paused at 105 s, the screen changed at 110 s, resumed at 125 s: 20 s are left out.
        let resumed = ScreenRecorderService.recordedTime(
            ofFrameAt: time(110), heldFor: 15, pausedOffset: time(20), earliest: time(104)
        )
        XCTAssertEqual(CMTimeGetSeconds(resumed), 105, accuracy: 0.002)
        // Never at or before the frame already written.
        let tooEarly = ScreenRecorderService.recordedTime(
            ofFrameAt: time(110), heldFor: 15, pausedOffset: time(20), earliest: time(105.01)
        )
        XCTAssertEqual(CMTimeGetSeconds(tooEarly), 105.01, accuracy: 0.002)
        // Nothing written yet: at the moment of resuming.
        let first = ScreenRecorderService.recordedTime(
            ofFrameAt: time(110), heldFor: 15, pausedOffset: .zero, earliest: .invalid
        )
        XCTAssertEqual(CMTimeGetSeconds(first), 125, accuracy: 0.002)
    }

    func testMicrophoneChangeNamesTheMicrophoneInUse() {
        XCTAssertTrue(MicrophoneChange.switched(to: "USB Mic").localizedMessage.contains("USB Mic"))
        XCTAssertFalse(MicrophoneChange.lost.localizedMessage.isEmpty)
        XCTAssertTrue(MicrophoneChange.restored(to: "USB Mic").localizedMessage.contains("USB Mic"))
        XCTAssertTrue(MicrophoneChange.chosenMissing(using: "Built-in").localizedMessage.contains("Built-in"))
        XCTAssertTrue(MicrophoneChange.chosenUnusable(using: "Built-in").localizedMessage.contains("Built-in"))
    }

    func testFrameWaitsForABusyEncoder() {
        var waiting = WaitingFrame<Int>()
        var written: [Int] = []
        func offer(_ frame: Int?, isReady: Bool, succeeds: Bool = true) -> Int? {
            waiting.offer(frame, isReady: isReady) { next in
                if succeeds { written.append(next) }
                return succeeds
            }
        }
        XCTAssertEqual(offer(1, isReady: true), 1)
        XCTAssertNil(waiting.frame)
        // Busy: the newest frame is kept, and written once the encoder is ready, with no new one.
        XCTAssertNil(offer(2, isReady: false))
        XCTAssertNil(offer(3, isReady: false))
        XCTAssertEqual(waiting.frame, 3)
        XCTAssertEqual(offer(nil, isReady: true), 3)
        XCTAssertNil(offer(nil, isReady: true), "written once")
        // One that could not be written is not lost either.
        XCTAssertNil(offer(4, isReady: true, succeeds: false))
        XCTAssertEqual(offer(nil, isReady: true), 4)
        XCTAssertEqual(written, [1, 3, 4])
    }

    func testMicrophoneOnOneSideIsPutOnBoth() {
        let input = OneSidedInput()
        // Before anything is loud enough to be a voice, nothing is changed.
        var noise: [Float] = [0.001, 0, -0.001, 0]
        input.fillSilentSide(of: &noise)
        XCTAssertEqual(noise, [0.001, 0, -0.001, 0])
        var voice: [Float] = [0.5, 0.0001, -0.4, 0]
        input.fillSilentSide(of: &voice)
        XCTAssertEqual(voice, [0.5, 0.5, -0.4, -0.4])
        // A second microphone is used on the other side: both are kept as they are.
        var both: [Float] = [0.5, 0.3, -0.4, 0.2]
        input.fillSilentSide(of: &both)
        XCTAssertEqual(both, [0.5, 0.3, -0.4, 0.2])

        var second: [Float] = [0, 0.5, 0, -0.5]
        OneSidedInput().fillSilentSide(of: &second)
        XCTAssertEqual(second, [0.5, 0.5, -0.5, -0.5])
        // One side of a stereo microphone is quieter, not silent.
        var stereo: [Float] = [0.5, 0.05]
        OneSidedInput().fillSilentSide(of: &stereo)
        XCTAssertEqual(stereo, [0.5, 0.05])
    }

    func testMicrophoneLevelCountsEveryChannel() throws {
        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2, interleaved: false))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 128))
        buffer.frameLength = 128
        let channels = try XCTUnwrap(buffer.floatChannelData)
        for i in 0..<128 {
            channels[0][i] = 0
            channels[1][i] = 0.5
        }
        XCTAssertEqual(MicrophoneAudioCapturer.computePeakLevel(buffer: buffer), 0.5, accuracy: 0.001)
    }

    func testGIFFinalFrameLastsUntilStop() {
        var scheduler = GIFFrameScheduler(frameBytes: 4, fps: 15)
        // Nothing held yet, or the time unknown: one nominal frame.
        XCTAssertEqual(scheduler.finalDelay(heldFor: 5), scheduler.nominalDelay, accuracy: 0.0001)
        XCTAssertEqual(scheduler.offer(frameTime: 2.0), .hold)
        XCTAssertEqual(scheduler.finalDelay(heldFor: .nan), scheduler.nominalDelay, accuracy: 0.0001)
        // The screen stayed still for 5 s before Stop.
        XCTAssertEqual(scheduler.finalDelay(heldFor: 5.0), 5.0, accuracy: 0.0001)
        // Stop right after the last frame still shows it for one frame.
        XCTAssertEqual(scheduler.finalDelay(heldFor: 0.01), scheduler.nominalDelay, accuracy: 0.0001)
        XCTAssertEqual(scheduler.finalDelay(heldFor: 5_000), GIFFrameScheduler.maxFrameDelay, accuracy: 0.0001)
    }

    func testGIFFrameSchedulerStopsAtMemoryBudgetAndWarnsOnce() {
        // 960×540 BGRA frames in a 1 GiB budget.
        let realistic = GIFFrameScheduler(frameBytes: 960 * 540 * 4, fps: 30)
        XCTAssertEqual(realistic.maxFrames, (1 << 30) / (960 * 540 * 4))

        var scheduler = GIFFrameScheduler(frameBytes: 10, fps: 15, memoryBudgetBytes: 100)
        XCTAssertEqual(scheduler.maxFrames, 10)
        var warnings = 0
        var time = 0.0
        for _ in 0..<10 {
            XCTAssertNotEqual(scheduler.offer(frameTime: time), .limitReached)
            if scheduler.consumeWarning() { warnings += 1 }
            time += 0.1
        }
        XCTAssertEqual(scheduler.acceptedFrames, 10)
        XCTAssertEqual(warnings, 1)
        XCTAssertEqual(scheduler.offer(frameTime: time), .limitReached)
        XCTAssertEqual(scheduler.acceptedFrames, 10)

        // A frame larger than the whole budget still allows a single-frame GIF.
        var tiny = GIFFrameScheduler(frameBytes: 1_000, fps: 15, memoryBudgetBytes: 10)
        XCTAssertEqual(tiny.maxFrames, 1)
        XCTAssertEqual(tiny.offer(frameTime: 0), .hold)
        XCTAssertEqual(tiny.offer(frameTime: 1), .limitReached)
    }

    func testJPEGExportFlattensTransparencyOntoWhite() throws {
        // Fully transparent RGBA image, as produced by rounded corners / shadows / transparent beautify.
        let width = 8, height = 8
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        let transparent = try XCTUnwrap(ctx.makeImage())

        let flattened = try XCTUnwrap(ClipboardService.flattenedOntoWhite(transparent))
        XCTAssertEqual(flattened.alphaInfo, .noneSkipLast)

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("myshot-jpeg-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let done = expectation(description: "background save completes")
        var savedURL: URL?
        ClipboardService.saveImageInBackground(transparent, directory: tempDir.path, format: .Jpeg) { url in
            XCTAssertTrue(Thread.isMainThread)
            savedURL = url
            done.fulfill()
        }
        wait(for: [done], timeout: 10)

        let url = try XCTUnwrap(savedURL)
        XCTAssertEqual(url.pathExtension, "jpg")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let decoded = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let rep = NSBitmapImageRep(cgImage: decoded)
        let color = try XCTUnwrap(rep.colorAt(x: width / 2, y: height / 2)?.usingColorSpace(.sRGB))
        // White, not black (JPEG compression may shift a value by a few levels).
        XCTAssertGreaterThan(color.redComponent, 0.95)
        XCTAssertGreaterThan(color.greenComponent, 0.95)
        XCTAssertGreaterThan(color.blueComponent, 0.95)
    }

    func testBankCardDetectionCoversGroupedAndLuhnValidContiguousNumbers() {
        XCTAssertTrue(SensitiveTextMatcher.isLuhnValid("4111 1111 1111 1111"))
        XCTAssertTrue(SensitiveTextMatcher.isLuhnValid("378282246310005"))
        XCTAssertFalse(SensitiveTextMatcher.isLuhnValid("4111111111111112"))

        func cards(_ text: String) -> [String] {
            SensitiveTextMatcher.findMatches(in: text).filter { $0.category == .bankCard }.map(\.matchedText)
        }
        XCTAssertEqual(cards("Card: 6222 0212 3456 7890"), ["6222 0212 3456 7890"])
        XCTAssertEqual(cards("Card: 6222-0212-3456-7890-123"), ["6222-0212-3456-7890-123"])
        XCTAssertEqual(cards("Amex 3782 822463 10005"), ["3782 822463 10005"])
        XCTAssertEqual(cards("Visa 4111111111111111 exp 12/29"), ["4111111111111111"])
        XCTAssertEqual(cards("UnionPay 6212345678901234569"), ["6212345678901234569"])
        // Long digit runs that fail the checksum (order numbers, timestamps) are left alone.
        XCTAssertEqual(cards("Order 2026121512345678"), [])
        XCTAssertEqual(cards("Order 4111111111111112"), [])
    }

    func testHotkeyDisplayFormatsConfiguredHotkeys() {
        XCTAssertEqual(HotkeyDisplay.symbols("Opt + A"), "⌥A")
        XCTAssertEqual(HotkeyDisplay.symbols("cmd+shift+4"), "⇧⌘4")
        XCTAssertEqual(HotkeyDisplay.symbols("Ctrl + Opt + z"), "⌃⌥Z")
        XCTAssertEqual(HotkeyDisplay.symbols("Opt + F12"), "⌥F12")
        XCTAssertEqual(HotkeyDisplay.symbols("F5"), "F5")
        XCTAssertEqual(HotkeyDisplay.symbols("Opt + Space"), "Opt + Space")

        let menu = HotkeyDisplay.menuKeyEquivalent("Opt + L")
        XCTAssertEqual(menu?.key, "l")
        XCTAssertEqual(menu?.modifiers, NSEvent.ModifierFlags.option)
        XCTAssertEqual(HotkeyDisplay.menuKeyEquivalent("cmd + shift + s")?.modifiers, NSEvent.ModifierFlags([.command, .shift]))
        XCTAssertNil(HotkeyDisplay.menuKeyEquivalent("Opt + "))
    }

    func testHotkeySpecFromKeyPressRoundTripsThroughParser() {
        // kVK_ANSI_A = 0x00, kVK_ANSI_4 = 0x15, kVK_LeftArrow = 0x7B.
        let spec = HotkeyManager.spec(keyCode: 0x00, control: false, option: true, shift: false, command: false)
        XCTAssertEqual(spec, "Opt + A")
        XCTAssertEqual(HotkeyDisplay.symbols(spec ?? ""), "⌥A")
        XCTAssertEqual(
            HotkeyManager.spec(keyCode: 0x15, control: true, option: false, shift: true, command: true),
            "Ctrl + Shift + Cmd + 4"
        )
        let reparsed = HotkeyManager.parse("Ctrl + Shift + Cmd + 4")
        XCTAssertEqual(reparsed?.0, 0x15)

        // ⇧ alone would steal typing; non-letter/digit keys are not supported.
        XCTAssertNil(HotkeyManager.spec(keyCode: 0x00, control: false, option: false, shift: true, command: false))
        XCTAssertNil(HotkeyManager.spec(keyCode: 0x7B, control: false, option: true, shift: false, command: false))
    }

    func testFunctionKeyHotkeysWorkWithoutModifiers() {
        // kVK_F5 = 0x60, kVK_F12 = 0x6F.
        XCTAssertEqual(HotkeyManager.spec(keyCode: 0x60, control: false, option: false, shift: false, command: false), "F5")
        XCTAssertEqual(HotkeyManager.spec(keyCode: 0x6F, control: false, option: false, shift: true, command: false), "Shift + F12")
        XCTAssertEqual(HotkeyManager.parse("F5")?.0, 0x60)
        XCTAssertEqual(HotkeyManager.parse("F5")?.1, 0)
        XCTAssertEqual(HotkeyDisplay.symbols("F5"), "F5")
        XCTAssertEqual(HotkeyDisplay.symbols("Shift + F12"), "⇧F12")
        XCTAssertEqual(HotkeyDisplay.menuKeyEquivalent("F5")?.key, String(Character(UnicodeScalar(UInt32(NSF5FunctionKey))!)))
        XCTAssertFalse(HotkeyManager.isFunctionKeyToken("F13"))
        XCTAssertFalse(HotkeyManager.isFunctionKeyToken("f"))
    }

    func testOptionLetterHotkeysAreFlaggedForTakingATypedCharacter() {
        // ⌥ (or ⌥⇧) with a letter or digit types å, ß, ¡… in every app.
        XCTAssertTrue(HotkeyManager.takesTypedCharacter("Opt + A"))
        XCTAssertTrue(HotkeyManager.takesTypedCharacter("Opt + Shift + 4"))
        // ⌘ or ⌃ with it types nothing; neither do F-keys, empty, or unreadable specs.
        XCTAssertFalse(HotkeyManager.takesTypedCharacter("Ctrl + Opt + A"))
        XCTAssertFalse(HotkeyManager.takesTypedCharacter("Opt + Cmd + A"))
        XCTAssertFalse(HotkeyManager.takesTypedCharacter("Opt + F5"))
        XCTAssertFalse(HotkeyManager.takesTypedCharacter(""))
        XCTAssertFalse(HotkeyManager.takesTypedCharacter("Opt + "))
        // Of the defaults only Capture's ⌥A costs one (å), for being quick to press.
        let defaults = HotkeyConfigModel()
        XCTAssertTrue(HotkeyManager.takesTypedCharacter(defaults[.captureArea]))
        for action in HotkeyAction.allCases where action != .captureArea {
            XCTAssertFalse(HotkeyManager.takesTypedCharacter(defaults[action]), "\(action)")
        }
    }

    func testSettingsImportRefusesFilesThatAreNotMyShotSettings() throws {
        XCTAssertThrowsError(try AppConfigStore.settingsForImport(from: Data("not json".utf8))) { error in
            XCTAssertEqual(error as? AppConfigStore.ImportError, .notSettingsFile)
        }
        XCTAssertThrowsError(try AppConfigStore.settingsForImport(from: Data(#"{"name": "something else"}"#.utf8))) { error in
            XCTAssertEqual(error as? AppConfigStore.ImportError, .notSettingsFile)
        }

        var exported = AppConfigModel.defaultConfig()
        exported.filename_template = "shot_{date}"
        let encoder = JSONEncoder()
        let imported = try AppConfigStore.settingsForImport(from: encoder.encode(exported))
        XCTAssertEqual(imported.filename_template, "shot_{date}")
    }

    func testBackupOfReplacedSettingsSitsNextToTheSettingsFile() {
        XCTAssertEqual(AppConfigStore.backupFileURL.lastPathComponent, "config.backup.json")
        XCTAssertEqual(
            AppConfigStore.backupFileURL.deletingLastPathComponent(),
            AppConfigStore.settingsFileURL.deletingLastPathComponent()
        )
    }

    func testHotkeyConfigSubscriptAndDuplicates() {
        var hotkeys = HotkeyConfigModel()
        XCTAssertTrue(HotkeyManager.duplicateActions(in: hotkeys).isEmpty)
        XCTAssertEqual(hotkeys[.captureOCR], "Ctrl + Shift + O")

        hotkeys[.captureOCR] = "opt+a"
        XCTAssertEqual(hotkeys.capture_ocr, "opt+a")
        XCTAssertEqual(HotkeyManager.duplicateActions(in: hotkeys), [.captureArea, .captureOCR])

        for action in HotkeyAction.allCases {
            XCTAssertFalse(action.displayName(isEnglish: true).isEmpty)
        }
    }

    func testPinGeometryKeepsAspectAndOpensOverCapturedArea() {
        // A thin 400×10 px image at 2× is 200×5 pt: no per-side minimum stretches it.
        let thin = PinGeometry.size(imageWidth: 400, imageHeight: 10, scale: 0.5)
        XCTAssertEqual(thin, NSSize(width: 200, height: 5))
        // Already under the 24 pt floor: it cannot be zoomed out at all.
        XCTAssertEqual(PinGeometry.minimumScale(imageWidth: 400, imageHeight: 10, baseScale: 0.5), 0.5)
        // Large image: a quarter of the base scale.
        XCTAssertEqual(PinGeometry.minimumScale(imageWidth: 2000, imageHeight: 1000, baseScale: 0.5), 0.125)

        let visible = NSRect(x: 0, y: 0, width: 1440, height: 875)
        let anchored = PinGeometry.initialFrame(
            size: NSSize(width: 100, height: 50),
            anchor: NSRect(x: 300, y: 400, width: 100, height: 50),
            visibleFrame: visible
        )
        XCTAssertEqual(anchored, NSRect(x: 300, y: 400, width: 100, height: 50))

        let centered = PinGeometry.initialFrame(size: NSSize(width: 100, height: 50), anchor: nil, visibleFrame: visible)
        XCTAssertEqual(centered.midX, visible.midX)

        // Near the edge: pulled back inside the visible frame.
        let clamped = PinGeometry.initialFrame(
            size: NSSize(width: 200, height: 100),
            anchor: NSRect(x: 1400, y: 0, width: 40, height: 20),
            visibleFrame: visible
        )
        XCTAssertEqual(clamped.maxX, visible.maxX)
        XCTAssertEqual(clamped.minY, visible.minY)
    }

    func testCaptureToolbarGoesBelowAboveOrInsideTheSelection() {
        let screenHeight: CGFloat = 900
        let toolbar: CGFloat = 44
        func y(_ sel: CGRect) -> CGFloat {
            CaptureCanvasView.toolbarOriginY(selection: sel, toolbarHeight: toolbar, boundsHeight: screenHeight)
        }
        // Room below: just under the selection.
        XCTAssertEqual(y(CGRect(x: 100, y: 100, width: 300, height: 200)), 308)
        // No room below, room above: just over it.
        XCTAssertEqual(y(CGRect(x: 100, y: 500, width: 300, height: 380)), 500 - 8 - toolbar)
        // Full screen: inside the selection's bottom edge, not at the top of the screen.
        XCTAssertEqual(y(CGRect(x: 0, y: 0, width: 1440, height: screenHeight)), screenHeight - 8 - toolbar)
        // A thin strip at the top of the screen: below it, as before.
        XCTAssertEqual(y(CGRect(x: 0, y: 0, width: 1440, height: 20)), 28)
        // A short screen where the toolbar fits nowhere: kept on screen.
        XCTAssertEqual(
            CaptureCanvasView.toolbarOriginY(selection: CGRect(x: 0, y: 0, width: 400, height: 30), toolbarHeight: toolbar, boundsHeight: 50),
            8
        )
    }

    func testCaptureToolbarPanelsOpenAwayFromTheSelection() {
        let screenHeight: CGFloat = 900
        let bar = OverlayToolbarMetrics.primaryBarHeight
        func above(_ sel: CGRect, total: CGFloat) -> Bool {
            let y = CaptureCanvasView.toolbarOriginY(selection: sel, toolbarHeight: bar, boundsHeight: screenHeight)
            return CaptureCanvasView.toolbarPanelsAbove(
                primaryY: y, primaryHeight: bar, totalHeight: total, selection: sel, boundsHeight: screenHeight
            )
        }
        // The bar alone: nothing to stack.
        XCTAssertFalse(above(CGRect(x: 100, y: 100, width: 300, height: 200), total: bar))
        // Bar below the selection: panels go further down.
        XCTAssertFalse(above(CGRect(x: 100, y: 100, width: 300, height: 200), total: 200))
        // Bar below, but the panels only fit going up (over the selection): up.
        XCTAssertTrue(above(CGRect(x: 100, y: 500, width: 300, height: 300), total: 200))
        // Bar above the selection: panels go further up, not between the bar and the selection.
        XCTAssertTrue(above(CGRect(x: 100, y: 500, width: 300, height: 380), total: 200))
        // Full screen, bar inside the bottom edge: panels go up, onto the screen.
        XCTAssertTrue(above(CGRect(x: 0, y: 0, width: 1440, height: screenHeight), total: 200))
        // Bar above the selection with no room above for the panels: down.
        XCTAssertFalse(above(CGRect(x: 100, y: 60, width: 300, height: 820), total: 200))
    }

    func testWelcomeWindowShowsOnlyOnFreshInstalls() throws {
        // Fresh install: no config file, so defaults, and the welcome window is due.
        XCTAssertFalse(AppConfigModel.defaultConfig().onboarding_completed)
        // A config saved by an earlier version has no such key: that user is not new.
        let legacy = try JSONDecoder().decode(AppConfigModel.self, from: Data(#"{"save_dir": "/tmp"}"#.utf8))
        XCTAssertTrue(legacy.onboarding_completed)
        // Once saved, the value round-trips either way.
        var fresh = AppConfigModel.defaultConfig()
        fresh.onboarding_completed = false
        let decoded = try JSONDecoder().decode(AppConfigModel.self, from: JSONEncoder().encode(fresh))
        XCTAssertFalse(decoded.onboarding_completed)
    }

    func testSelectionHintShowsForFirstCapturesOnly() throws {
        let suite = "myshot.tests.overlayHint.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        // Far from any real time, so an earlier call elsewhere cannot fall within the debounce.
        let start = Date().addingTimeInterval(10_000_000)
        for session in 0..<OverlayHint.maxSessions {
            let now = start.addingTimeInterval(Double(session) * 60)
            XCTAssertTrue(OverlayHint.shouldShow(defaults: defaults, now: now))
            // Another display's overlay in the same capture does not count again.
            XCTAssertTrue(OverlayHint.shouldShow(defaults: defaults, now: now.addingTimeInterval(0.5)))
        }
        XCTAssertFalse(OverlayHint.shouldShow(defaults: defaults, now: start.addingTimeInterval(100_000)))
    }

    func testHistoryIsGroupedByDateAndArrowKeysCrossHeadings() throws {
        let calendar = Calendar(identifier: .gregorian)
        func date(_ y: Int, _ m: Int, _ d: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 10)))
        }
        struct Entry: Identifiable { let id = UUID(); let date: Date }
        let now = try date(2026, 6, 15)
        let entries = [
            Entry(date: try date(2026, 6, 15)), Entry(date: try date(2026, 6, 15)),
            Entry(date: try date(2026, 6, 14)),
            Entry(date: try date(2026, 6, 11)),
            Entry(date: try date(2026, 5, 25)),
            Entry(date: try date(2026, 2, 3)),
            Entry(date: try date(2025, 2, 3)),
        ]
        let sections = HistoryDateSection.group(entries, date: \.date, isEnglish: true, now: now, calendar: calendar)
        XCTAssertEqual(sections.map(\.title).prefix(4), ["Today", "Yesterday", "Previous 7 Days", "Previous 30 Days"])
        XCTAssertEqual(sections.map(\.items.count), [2, 1, 1, 1, 1, 1])
        XCTAssertEqual(sections[4].title, "February")
        XCTAssertTrue(sections[5].title.contains("2025"))
        XCTAssertEqual(HistoryExportName.timestamp(for: try date(2026, 6, 15)), "2026-06-15 at 10.00.00")

        // Sections of 5 and 2 entries, 3 columns: rows [0 1 2] [3 4] | [5 6].
        let sizes = [5, 2]
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 1, down: true, sectionSizes: sizes, columns: 3), 4)
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 2, down: true, sectionSizes: sizes, columns: 3), 4)
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 4, down: true, sectionSizes: sizes, columns: 3), 6)
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 3, down: true, sectionSizes: sizes, columns: 3), 5)
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 6, down: true, sectionSizes: sizes, columns: 3), 6)
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 6, down: false, sectionSizes: sizes, columns: 3), 4)
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 5, down: false, sectionSizes: sizes, columns: 3), 3)
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 4, down: false, sectionSizes: sizes, columns: 3), 1)
        XCTAssertEqual(HistoryGridNavigation.verticalTarget(from: 0, down: false, sectionSizes: sizes, columns: 3), 0)
    }

    func testHistoryDatesAreRelativeAndShowTheYearOnlyWhenNeeded() throws {
        let calendar = Calendar(identifier: .gregorian)
        func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 10) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: 5)))
        }
        let now = try date(2026, 6, 15, 18)
        XCTAssertTrue(HistoryDateText.string(for: try date(2026, 6, 15), isEnglish: true, now: now, calendar: calendar).hasPrefix("Today "))
        XCTAssertTrue(HistoryDateText.string(for: try date(2026, 6, 14), isEnglish: true, now: now, calendar: calendar).hasPrefix("Yesterday "))
        XCTAssertTrue(HistoryDateText.string(for: try date(2026, 6, 15), isEnglish: false, now: now, calendar: calendar).hasPrefix("今天 "))
        let thisYear = HistoryDateText.string(for: try date(2026, 3, 2), isEnglish: true, now: now, calendar: calendar)
        XCTAssertTrue(thisYear.contains("Mar"))
        XCTAssertFalse(thisYear.contains("2026"))
        XCTAssertTrue(HistoryDateText.string(for: try date(2024, 3, 2), isEnglish: true, now: now, calendar: calendar).contains("2024"))
    }

    func testHistoryShowsPlaceholderSourcesAsWords() {
        func item(_ source: String) -> ScreenshotHistoryItem {
            ScreenshotHistoryItem(
                id: UUID(), createdAt: Date(), width: 10, height: 10, scaleFactor: 2,
                sourceAppName: source, actionKind: .scroll, savedFilePath: nil,
                imageFileName: "x.png", rawImageFileName: nil, annotations: [], note: ""
            )
        }
        XCTAssertEqual(item("ScrollCapture").displaySourceName(isEnglish: true), "Scrolling")
        XCTAssertEqual(item("Desktop").displaySourceName(isEnglish: true), "Desktop")
        XCTAssertEqual(item("Safari").displaySourceName(isEnglish: true), "Safari")
        // Searching for the word shown finds the entry.
        XCTAssertTrue(item("ScrollCapture").matches(query: "scrolling", filter: .all))
    }

    func testOCREntriesAreFoundByTheirText() {
        let entry = ScreenshotHistoryItem(
            id: UUID(), createdAt: Date(), width: 10, height: 10, scaleFactor: 2,
            sourceAppName: "Preview", actionKind: .ocr, savedFilePath: nil,
            imageFileName: "x.png", rawImageFileName: nil, annotations: [], note: "Invoice 2026-0042 total"
        )
        XCTAssertTrue(entry.matches(query: "0042", filter: .all))
        XCTAssertFalse(entry.matches(query: "0042", filter: .saved))
    }

    func testNewHotkeysStartUnsetAndCanBeCleared() throws {
        let defaults = HotkeyConfigModel()
        XCTAssertEqual(defaults[.scrollCapture], "")
        XCTAssertEqual(defaults[.frameClipboard], "")
        // Unset hotkeys are not duplicates of each other.
        XCTAssertTrue(HotkeyManager.duplicateActions(in: defaults).isEmpty)
        // A config from before these actions existed leaves them unset.
        let legacy = try JSONDecoder().decode(HotkeyConfigModel.self, from: Data(#"{"capture_area": "Opt + Q"}"#.utf8))
        XCTAssertEqual(legacy.scroll_capture, "")
        XCTAssertEqual(legacy.capture_area, "Opt + Q")

        var hotkeys = defaults
        hotkeys[.scrollCapture] = "Ctrl + Opt + S"
        hotkeys[.captureArea] = ""
        let decoded = try JSONDecoder().decode(HotkeyConfigModel.self, from: JSONEncoder().encode(hotkeys))
        XCTAssertEqual(decoded.scroll_capture, "Ctrl + Opt + S")
        XCTAssertEqual(decoded.capture_area, "")
        XCTAssertNotNil(HotkeyDisplay.menuKeyEquivalent(decoded.scroll_capture))
        XCTAssertNil(HotkeyDisplay.menuKeyEquivalent(decoded.capture_area))
    }

    func testDefaultHotkeys() throws {
        let defaults = HotkeyConfigModel()
        // ⌥ and a letter types a character (å, ß, ø…); no default but Capture's may take one.
        for action in HotkeyAction.allCases where action != .captureArea && !defaults[action].isEmpty {
            let parsed = try XCTUnwrap(HotkeyManager.parse(defaults[action]), "\(action)")
            XCTAssertEqual(parsed.1 & UInt32(optionKey), 0, "\(action) uses ⌥")
            XCTAssertNotEqual(parsed.1 & UInt32(controlKey), 0, "\(action) has no ⌃")
        }
        XCTAssertEqual(HotkeyDisplay.symbols(defaults.capture_area), "⌥A")
        XCTAssertEqual(defaults.capture_last_area, "")
        XCTAssertEqual(defaults.open_history, "")
        XCTAssertTrue(HotkeyManager.duplicateActions(in: defaults).isEmpty)

        // Settings from an earlier myShot keep the ⌥ hotkeys it was using, also for missing keys.
        let earlier = try JSONDecoder().decode(HotkeyConfigModel.self, from: Data(#"{"capture_area": "Opt + Q"}"#.utf8))
        XCTAssertEqual(earlier.capture_area, "Opt + Q")
        XCTAssertEqual(earlier.capture_ocr, "Opt + O")
        XCTAssertEqual(earlier.open_history, "Opt + H")
        let noHotkeys = try JSONDecoder().decode(AppConfigModel.self, from: Data(#"{"save_dir": "/tmp"}"#.utf8))
        XCTAssertEqual(noHotkeys.hotkeys, HotkeyConfigModel.earlierDefaults)
        // So does the ⌃⇧A of 1.0.7 to 1.1.2.
        let saved = try JSONDecoder().decode(HotkeyConfigModel.self, from: Data(#"{"capture_area": "Ctrl + Shift + A"}"#.utf8))
        XCTAssertEqual(HotkeyDisplay.symbols(saved.capture_area), "⌃⇧A")
    }

    func testPreferencesReopenOnTheLastPage() {
        let saved = UserDefaults.standard.string(forKey: "preferencesLastCategory")
        defer { UserDefaults.standard.set(saved, forKey: "preferencesLastCategory") }
        UserDefaults.standard.removeObject(forKey: "preferencesLastCategory")
        XCTAssertEqual(PrefCategory.lastViewed, .general)
        PrefCategory.lastViewed = .pin
        XCTAssertEqual(PrefCategory.lastViewed, .pin)
        UserDefaults.standard.set("gone", forKey: "preferencesLastCategory")
        XCTAssertEqual(PrefCategory.lastViewed, .general)
    }

    func testOCRLanguagesTellVisionWhatToExpect() {
        for language in OCRLanguage.allCases {
            XCTAssertFalse(language.displayName.isEmpty)
            XCTAssertEqual(language.visionLanguages.isEmpty, language == .automatic)
        }
        XCTAssertEqual(OCRLanguage.chineseEnglish.visionLanguages, ["zh-Hans", "zh-Hant", "en-US"])
    }

    func testCaptureThumbnailKeepsShapeWithinItsBox() {
        // Wide capture: limited by width.
        XCTAssertEqual(CaptureThumbnailGeometry.size(imageWidth: 2880, imageHeight: 1800), CGSize(width: 200, height: 125))
        // Tall capture (scrolling): limited by height.
        XCTAssertEqual(CaptureThumbnailGeometry.size(imageWidth: 1000, imageHeight: 10000), CGSize(width: 28, height: 130))
        // A thin strip keeps a clickable height.
        XCTAssertEqual(CaptureThumbnailGeometry.size(imageWidth: 2000, imageHeight: 10).height, CaptureThumbnailGeometry.minSide)
    }

    func testAnnotationPaletteHasBlackAndNamesEveryColor() {
        XCTAssertEqual(FfiRgbaColor.annotationPalette.count, 10)
        XCTAssertTrue(FfiRgbaColor.annotationPalette.contains(.black))
        for color in FfiRgbaColor.annotationPalette {
            XCTAssertNotNil(color.paletteName)
        }
    }

    func testDisplayLayoutFindsRemovedResizedAndMovedDisplays() {
        let main = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let external = CGRect(x: 1512, y: -200, width: 2560, height: 1440)
        let expected: [CGDirectDisplayID: CGRect] = [1: main, 2: external]

        XCTAssertTrue(DisplayLayout.changedDisplays(expected: expected, current: expected).isEmpty)
        // A display added later does not affect what was captured.
        XCTAssertTrue(DisplayLayout.changedDisplays(
            expected: expected,
            current: [1: main, 2: external, 3: CGRect(x: -1920, y: 0, width: 1920, height: 1080)]
        ).isEmpty)
        // Unplugged.
        XCTAssertEqual(DisplayLayout.changedDisplays(expected: expected, current: [1: main]), [2])
        // Resolution changed.
        XCTAssertEqual(DisplayLayout.changedDisplays(
            expected: expected,
            current: [1: CGRect(x: 0, y: 0, width: 1800, height: 1169), 2: external]
        ), [1])
        // Rearranged in System Settings.
        XCTAssertEqual(DisplayLayout.changedDisplays(
            expected: expected,
            current: [1: main, 2: CGRect(x: -2560, y: 0, width: 2560, height: 1440)]
        ), [2])
    }

    func testLastAreaNeedsItsDisplay() {
        let displays: [CGDirectDisplayID: CGRect] = [
            1: CGRect(x: 0, y: 0, width: 1440, height: 900),
            2: CGRect(x: 1440, y: 0, width: 800, height: 600),
        ]
        let area = CGRect(x: 700, y: 500, width: 300, height: 200)
        XCTAssertTrue(DisplayLayout.shows(area, onDisplay: 1, current: displays))
        // Partly past the edge of a smaller display, but enough of it is left.
        XCTAssertTrue(DisplayLayout.shows(area, onDisplay: 2, current: displays))
        XCTAssertFalse(DisplayLayout.shows(CGRect(x: 900, y: 0, width: 100, height: 100), onDisplay: 2, current: displays))
        // Unplugged.
        XCTAssertFalse(DisplayLayout.shows(area, onDisplay: 3, current: displays))
    }

    func testOneCapturedDisplayAlwaysGetsTheKeys() {
        XCTAssertEqual(DisplayLayout.keyDisplay(selected: 2, pointer: 1, captured: [1, 2]), 2)
        XCTAssertEqual(DisplayLayout.keyDisplay(selected: nil, pointer: 1, captured: [1, 2]), 1)
        // The selection's display is gone, and then the pointer's too.
        XCTAssertEqual(DisplayLayout.keyDisplay(selected: 3, pointer: 1, captured: [1, 2]), 1)
        XCTAssertEqual(DisplayLayout.keyDisplay(selected: 3, pointer: 4, captured: [1, 2]), 1)
        XCTAssertNil(DisplayLayout.keyDisplay(selected: nil, pointer: 1, captured: []))
    }

    func testCaptureGeometryRetinaScalingAndClamping() {
        // 1440×900 pt display captured at 2× (2880×1800 px).
        let retina = CaptureGeometry(imageWidth: 2880, imageHeight: 1800, logicalSize: CGSize(width: 1440, height: 900))
        XCTAssertEqual(retina.scaleX, 2)
        XCTAssertEqual(retina.scaleY, 2)
        XCTAssertEqual(retina.averageScale, 2)
        XCTAssertEqual(retina.pixelRect(for: CGRect(x: 10.25, y: 20, width: 100, height: 50)),
                       CGRect(x: 20.5, y: 40, width: 200, height: 100))
        XCTAssertEqual(retina.clampedPixelRect(for: CGRect(x: 10.25, y: 20, width: 100, height: 50)),
                       CGRect(x: 21, y: 40, width: 200, height: 100))

        // Selection running past the right/bottom edge is cut at the image boundary.
        XCTAssertEqual(retina.clampedPixelRect(for: CGRect(x: 1400, y: 880, width: 100, height: 100)),
                       CGRect(x: 2800, y: 1760, width: 80, height: 40))
        // Origin outside the image is pulled inside, size never below one pixel.
        XCTAssertEqual(retina.clampedPixelRect(for: CGRect(x: 2000, y: -5, width: 0.1, height: 10)),
                       CGRect(x: 2879, y: 0, width: 1, height: 20))

        XCTAssertEqual(retina.clampedPixel(for: CGPoint(x: 720, y: 450)).x, 1440)
        XCTAssertEqual(retina.clampedPixel(for: CGPoint(x: 720, y: 450)).y, 900)
        XCTAssertEqual(retina.clampedPixel(for: CGPoint(x: 5000, y: -3)).x, 2879)
        XCTAssertEqual(retina.clampedPixel(for: CGPoint(x: 5000, y: -3)).y, 0)

        // Non-uniform scale (capture size differs from backing scale) and a zero-size guard.
        let odd = CaptureGeometry(imageWidth: 3000, imageHeight: 1600, logicalSize: CGSize(width: 1500, height: 1000))
        XCTAssertEqual(odd.scaleX, 2)
        XCTAssertEqual(odd.scaleY, 1.6, accuracy: 0.0001)
        XCTAssertEqual(odd.averageScale, 1.8, accuracy: 0.0001)
        let degenerate = CaptureGeometry(imageWidth: 100, imageHeight: 100, logicalSize: .zero)
        XCTAssertEqual(degenerate.scaleX, 100)
    }

    // MARK: - Helpers

    /// `ScreenshotHistoryStore.record` writes on a background queue; wait for its main-queue completion.
    private func recordAndWait(
        _ store: ScreenshotHistoryStore,
        image: CGImage,
        rawImage: CGImage? = nil,
        annotations: [AnnotationItem] = [],
        actionKind: HistoryActionKind,
        sourceAppName: String? = nil,
        savedFilePath: String? = nil
    ) -> ScreenshotHistoryItem? {
        let done = expectation(description: "history record completes")
        var result: ScreenshotHistoryItem?
        store.record(
            image: image,
            rawImage: rawImage,
            annotations: annotations,
            scaleFactor: 2.0,
            actionKind: actionKind,
            sourceAppName: sourceAppName,
            savedFilePath: savedFilePath
        ) { item in
            result = item
            done.fulfill()
        }
        wait(for: [done], timeout: 10)
        return result
    }

    /// Generates a deterministic, non-repeating horizontal stripe texture shifted vertically by `scrollOffset`.
    /// A blue rounded rectangle filling the image, at `alpha`, on a transparent background.
    private func makeWindowImage(width: Int, height: Int, radius: CGFloat, alpha: CGFloat) throws -> CGImage {
        let ctx = try XCTUnwrap(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        ctx.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: alpha))
        ctx.addPath(clampedRoundedPath(CGRect(x: 0, y: 0, width: width, height: height), radius: radius))
        ctx.fillPath()
        return try XCTUnwrap(ctx.makeImage())
    }

    /// The alpha of the pixel at (`x`, `y`), counted from the top-left.
    private func alphaAt(_ image: CGImage, x: Int, y: Int) throws -> UInt8 {
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { buffer in
            let ctx = try XCTUnwrap(CGContext(
                data: buffer.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ))
            ctx.setBlendMode(.copy)
            ctx.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        }
        return pixel[3]
    }

    /// A 240×300 view of a text-like page whose row `top` is at the top. Every row writes its id in
    /// 13 black or white 8 px cells on the left: page rows use their page row, header rows 7000+,
    /// footer rows 7500+. `highlight` lightens the background of those view rows, like a hover.
    private func makeDocumentFrame(
        top: Int,
        header: Int = 0,
        footer: Int = 0,
        highlight: Range<Int>? = nil
    ) -> CGImage? {
        let width = 240
        let height = 300
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let id: Int
            if y < header {
                id = 7000 + y
            } else if y >= height - footer {
                id = 7500 + y - (height - footer)
            } else {
                id = top + y
            }
            // Lines of "text" 16 px tall with 8 px of blank space between them.
            let blankLine = id < 7000 && id % 24 >= 16
            for x in 0..<width {
                var value: UInt8
                if x < 13 * 8 {
                    value = (id >> (x / 8)) & 1 == 1 ? 0 : 250
                } else if blankLine {
                    value = 250
                } else {
                    var h = UInt32(truncatingIfNeeded: id &* 2_654_435_761) ^ UInt32(truncatingIfNeeded: x &* 40_503)
                    h ^= h >> 13
                    h = h &* 0x5bd1_e995
                    h ^= h >> 15
                    value = h % 5 == 0 ? UInt8(truncatingIfNeeded: h >> 8) % 120 : 250
                }
                if let highlight, highlight.contains(y), value > 200 {
                    value -= 14
                }
                let i = (y * width + x) * 4
                bytes[i] = value
                bytes[i + 1] = value
                bytes[i + 2] = value
                bytes[i + 3] = 255
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    /// The row ids `makeDocumentFrame` wrote, read back from top to bottom.
    private func documentRowIDs(of image: CGImage) -> [Int] {
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let ctx = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            )
            ctx?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return (0..<height).map { y in
            (0..<13).reduce(0) { id, bit in
                bytes[(y * width + bit * 8 + 4) * 4] < 128 ? id | (1 << bit) : id
            }
        }
    }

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

    func testRecordStreamInterruptionClassifiesScreenCaptureKitErrors() {
        func interruption(code: Int, domain: String = SCStreamErrorDomain) -> RecordStreamInterruption {
            RecordStreamInterruption(error: NSError(domain: domain, code: code, userInfo: [
                NSLocalizedDescriptionKey: "stream failed (\(code))"
            ]))
        }

        XCTAssertEqual(interruption(code: RecordStreamInterruption.userStoppedCode), .stoppedByUser)
        XCTAssertEqual(interruption(code: RecordStreamInterruption.noCaptureSourceCode), .displayUnavailable)
        XCTAssertEqual(interruption(code: RecordStreamInterruption.systemStoppedStreamCode), .stoppedBySystem)
        // Unknown ScreenCaptureKit codes and other domains keep the system's own description.
        XCTAssertEqual(interruption(code: -3811), .other("stream failed (-3811)"))
        XCTAssertEqual(interruption(code: -3817, domain: NSCocoaErrorDomain), .other("stream failed (-3817)"))

        for reason in [RecordStreamInterruption.stoppedByUser, .displayUnavailable, .stoppedBySystem] {
            XCTAssertFalse(reason.localizedReason.isEmpty)
        }
        XCTAssertEqual(RecordStreamInterruption.other("boom").localizedReason, "boom")
    }

    func testMenuBarIconIsMonochromeTemplate() throws {
        let icon = AppBrandIcon.menuBarIcon()
        XCTAssertTrue(icon.isTemplate)
        XCTAssertEqual(icon.size, NSSize(width: 18, height: 18))
        XCTAssertEqual(icon.accessibilityDescription, "myShot")

        // Render at 2x Retina into an RGBA bitmap and verify it has visible strokes with no color.
        let width = 36
        let height = 36
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        rep.size = icon.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        icon.draw(in: NSRect(origin: .zero, size: icon.size))
        NSGraphicsContext.restoreGraphicsState()

        var opaqueCount = 0
        for y in 0..<height {
            for x in 0..<width {
                let color = try XCTUnwrap(rep.colorAt(x: x, y: y))
                if color.alphaComponent > 0.05 {
                    opaqueCount += 1
                    // Template images must be strictly monochrome (neutral grayscale / black).
                    XCTAssertEqual(color.redComponent, color.greenComponent, accuracy: 0.01)
                    XCTAssertEqual(color.greenComponent, color.blueComponent, accuracy: 0.01)
                }
            }
        }
        XCTAssertGreaterThan(opaqueCount, 300)
        // Solid squircle rim, clear lens ring gap (r ~2.4pt -> ~5px at 2x), and solid lens core.
        let centerColor = try XCTUnwrap(rep.colorAt(x: width / 2, y: height / 2))
        XCTAssertGreaterThan(centerColor.alphaComponent, 0.8)
        let lensRingColor = try XCTUnwrap(rep.colorAt(x: width / 2 + 5, y: height / 2))
        XCTAssertLessThan(lensRingColor.alphaComponent, 0.05)
        let squircleRimColor = try XCTUnwrap(rep.colorAt(x: width / 2, y: 5))
        XCTAssertGreaterThan(squircleRimColor.alphaComponent, 0.8)
    }

    func testSizeEntryFieldKeepsDigitsOnly() {
        XCTAssertEqual(SizeEntryField.digits(in: "1920"), "1920")
        XCTAssertEqual(SizeEntryField.digits(in: " 1,280 px"), "1280")
        // Full-width digits from a Chinese input method count as digits.
        XCTAssertEqual(SizeEntryField.digits(in: "１０８０"), "1080")
        // Other number characters do not.
        XCTAssertEqual(SizeEntryField.digits(in: "五百"), "")
        XCTAssertEqual(SizeEntryField.digits(in: "-12.5"), "125")
        XCTAssertEqual(SizeEntryField.digits(in: "1234567"), "12345")
    }

    func testClosingSizeBarLeavesSizeEntry() {
        let state = OverlayToolbarState()
        state.showsSizeBar = true
        state.isEnteringSize = true
        state.sizeEntryFocus = .width
        state.showsSizeBar = false
        XCTAssertFalse(state.isEnteringSize)
        XCTAssertNil(state.sizeEntryFocus)
        XCTAssertEqual(SizeEntryFieldKind.width.other, .height)
        XCTAssertEqual(SizeEntryFieldKind.height.other, .width)
    }

    func testReleaseNotesShowAsPlainText() {
        let markdown = """
        ## What's Fixed in v1.0.6\r
        \r
        - **Enter Size…** no longer freezes. `Return` applies.
        * See [the docs](https://example.com/docs) ![shot](a.png)
        \r
        ---
        <!-- Release notes generated using configuration -->


        **Full Changelog**: https://github.com/o/r/compare/v1.0.5...v1.0.6
        """
        XCTAssertEqual(ReleaseNotesText.plain(markdown), """
        What's Fixed in v1.0.6

        • Enter Size… no longer freezes. Return applies.
        • See the docs

        Full Changelog: https://github.com/o/r/compare/v1.0.5...v1.0.6
        """)
        XCTAssertEqual(ReleaseNotesText.plain("  \n\n"), "")
    }

    func testGIFOffersOnlyFrameRatesItCanPlay() {
        XCTAssertEqual(RecordFormat.mp4.frameRates, [15, 30, 60])
        XCTAssertEqual(RecordFormat.gif.frameRates, [15, 30])
        XCTAssertEqual(RecordFormat.gif.supportedFrameRate(60), 30)
        XCTAssertEqual(RecordFormat.gif.supportedFrameRate(15), 15)
        XCTAssertEqual(RecordFormat.mov.supportedFrameRate(60), 60)
        XCTAssertEqual(RecordFormat.mp4.supportedFrameRate(5), 15)
    }

    func testRecordingBarKeepsTheFrameRateAcrossFormats() {
        var config = AppConfigModel.defaultConfig()
        config.record_format = .mp4
        config.record_fps = 15
        let state = RecordSessionState(config: config)
        state.format = .mov
        XCTAssertEqual(state.fps, 15, "MOV offers 15 fps too")

        state.fps = 60
        state.format = .gif
        XCTAssertEqual(state.fps, 15)
        state.format = .mp4
        XCTAssertEqual(state.fps, 60, "back from GIF, the video rate returns")

        // Starting out as a GIF there is no video rate to return to.
        config.record_format = .gif
        let gif = RecordSessionState(config: config)
        gif.format = .mp4
        XCTAssertEqual(gif.fps, 30)

        // Settings switched from MP4 at 60 fps to GIF keep the 60 for a video.
        config.record_fps = 60
        let gifWithVideoRate = RecordSessionState(config: config)
        XCTAssertEqual(gifWithVideoRate.fps, 30, "the highest a GIF offers")
        gifWithVideoRate.format = .mp4
        XCTAssertEqual(gifWithVideoRate.fps, 60)
    }

    func testRecordingBarSaysWhenKeystrokesCannotBeSeen() {
        var config = AppConfigModel.defaultConfig()
        config.record_input_highlights = true
        var allowed = false
        let state = RecordSessionState(config: config, canMonitorKeystrokes: { allowed })
        XCTAssertTrue(state.keystrokesBlocked, "left on from last time")
        state.showInputHighlights = false
        XCTAssertFalse(state.keystrokesBlocked)
        state.showInputHighlights = true
        XCTAssertTrue(state.keystrokesBlocked)
        allowed = true
        state.refreshKeystrokePermission()
        XCTAssertFalse(state.keystrokesBlocked)
    }

    func testUnpluggedMicrophoneIsRememberedAndNotUsed() {
        var config = AppConfigModel.defaultConfig()
        config.record_mic_device_uid = "headset"
        let state = RecordSessionState(config: config)
        state.defaultMicName = "Built-in"
        XCTAssertNil(state.activeMicDeviceUID)
        XCTAssertEqual(state.activeMicDisplayName, "Built-in")
        XCTAssertEqual(state.selectedMicDeviceUID, "headset", "saved again when recording starts")

        state.availableMicDevices = [AudioInputDevice(deviceID: 1, uid: "headset", name: "Headset")]
        XCTAssertEqual(state.activeMicDeviceUID, "headset")
        XCTAssertEqual(state.activeMicDisplayName, "Headset")
    }

    func testRecordingLeavesKeysOfOtherWindowsAlone() {
        func takes(_ key: UInt16, recording: Bool, other: Bool = false, typing: Bool = false) -> Bool {
            RecordSessionController.takesKey(key, isRecording: recording, isInOtherWindow: other, isTyping: typing)
        }
        // Recording: Esc in a screenshot or another window is that window's.
        XCTAssertTrue(takes(53, recording: true))
        XCTAssertFalse(takes(53, recording: true, other: true))
        XCTAssertFalse(takes(36, recording: true))
        // Setting up: Esc cancels and Return starts, unless text is being typed.
        XCTAssertTrue(takes(53, recording: false, other: true))
        XCTAssertTrue(takes(36, recording: false))
        XCTAssertTrue(takes(76, recording: false))
        XCTAssertFalse(takes(36, recording: false, other: true, typing: true))
        XCTAssertFalse(takes(53, recording: false, other: true, typing: true))
        XCTAssertFalse(takes(0, recording: false))
    }

    func testQuittingWaitsLongerForAGIF() {
        XCTAssertGreaterThan(
            RecordSessionController.savingAllowance(for: .gif),
            RecordSessionController.savingAllowance(for: .mp4)
        )
    }

    func testRecordingTimeShowsHoursOnlyFromAnHourOn() {
        XCTAssertEqual(RecordElapsedTime.string(seconds: 65, padsMinutes: true), "01:05")
        XCTAssertEqual(RecordElapsedTime.string(seconds: 65, padsMinutes: false), "1:05")
        XCTAssertEqual(RecordElapsedTime.string(seconds: 3599, padsMinutes: true), "59:59")
        XCTAssertEqual(RecordElapsedTime.string(seconds: 3600, padsMinutes: true), "1:00:00")
        XCTAssertEqual(RecordElapsedTime.string(seconds: 4025, padsMinutes: false), "1:07:05")
    }

    func testBarcodeDetectionIsOnUnlessTurnedOff() throws {
        XCTAssertTrue(AppConfigModel.defaultConfig().detect_barcodes)
        let old = try JSONDecoder().decode(AppConfigModel.self, from: Data(#"{"save_dir":"/tmp"}"#.utf8))
        XCTAssertTrue(old.detect_barcodes)
        let off = try JSONDecoder().decode(AppConfigModel.self, from: Data(#"{"detect_barcodes":false}"#.utf8))
        XCTAssertFalse(off.detect_barcodes)
        XCTAssertEqual(SettingAnchor.firstMatch("二维码", in: .capture), .barcodes)
        XCTAssertEqual(SettingAnchor.barcodes.category, .capture)
    }

    func testAppDistributionCapabilitiesMatchBuildFlag() {
        #if APP_STORE
        XCTAssertTrue(AppDistribution.isAppStore)
        XCTAssertFalse(AppDistribution.supportsInAppUpdateChecks)
        XCTAssertFalse(AppDistribution.supportsAutoScrollCapture)
        XCTAssertFalse(AppDistribution.supportsGlobalKeystrokeMonitoring)
        XCTAssertNil(SettingAnchor.firstMatch("updates", in: .general))
        XCTAssertNil(SettingAnchor.firstMatch("检查更新", in: .general))
        XCTAssertTrue(RecordInputHighlightController.hasInputMonitoringPermission())
        #else
        XCTAssertFalse(AppDistribution.isAppStore)
        XCTAssertTrue(AppDistribution.supportsInAppUpdateChecks)
        XCTAssertTrue(AppDistribution.supportsAutoScrollCapture)
        XCTAssertTrue(AppDistribution.supportsGlobalKeystrokeMonitoring)
        XCTAssertEqual(SettingAnchor.firstMatch("updates", in: .general), .updates)
        #endif
    }

    func testDefaultSaveDirectoryDiffersBetweenDirectAndSandbox() {
        let sandboxPath = AppDistribution.defaultSaveDirectoryPath(isSandboxed: true)
        let directPath = AppDistribution.defaultSaveDirectoryPath(isSandboxed: false)
        XCTAssertTrue(sandboxPath.hasSuffix("/myShot"))
        XCTAssertNotEqual(sandboxPath, directPath)
    }

    func testSecurityScopedFolderAccessPathMatchingAndAuthorizationCheck() {
        XCTAssertTrue(SecurityScopedFolderAccess.isPath("/Users/alice/Desktop", equalToOrInside: "/Users/alice/Desktop"))
        XCTAssertTrue(SecurityScopedFolderAccess.isPath("/Users/alice/Desktop/sub/dir", equalToOrInside: "/Users/alice/Desktop"))
        XCTAssertFalse(SecurityScopedFolderAccess.isPath("/Users/alice/Desktop2", equalToOrInside: "/Users/alice/Desktop"))

        let suiteName = "io.myshot.tests.bookmarks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let access = SecurityScopedFolderAccess(defaults: defaults)
        // Non-sandboxed process never needs bookmark re-authorization.
        XCTAssertFalse(access.needsUserAuthorization(forDirectory: "/tmp/external", isSandboxed: false))
        // Inside container home is always writable without a bookmark.
        XCTAssertFalse(access.needsUserAuthorization(forDirectory: NSHomeDirectory() + "/Documents/myShot", isSandboxed: true))
        // Outside container home without a stored bookmark requires user authorization in sandbox.
        XCTAssertTrue(access.needsUserAuthorization(forDirectory: "/tmp/external-unbookmarked", isSandboxed: true))
    }

    // MARK: - Annotation options shared by the capture toolbar and pins

    func testAnnotationOptionsShowOnlyControlsThatChangeSomething() {
        let counter = AnnotationOptionsLayout(tool: .counter)
        XCTAssertFalse(counter.showsStrokeWidth, "A step number is a fixed-size disc")
        XCTAssertTrue(counter.showsOpacity)
        XCTAssertTrue(counter.showsPalette)

        let highlight = AnnotationOptionsLayout(tool: .highlight)
        XCTAssertFalse(highlight.showsSliders, "A highlight is a fixed see-through fill")
        XCTAssertTrue(highlight.showsPalette)

        let mosaic = AnnotationOptionsLayout(tool: .mosaic)
        XCTAssertTrue(mosaic.showsMosaicSliders)
        XCTAssertTrue(mosaic.showsMosaicMode)
        XCTAssertFalse(mosaic.showsPalette)
        XCTAssertFalse(mosaic.showsStrokeWidth)

        let text = AnnotationOptionsLayout(tool: .text)
        XCTAssertTrue(text.showsFontSize)
        XCTAssertTrue(text.showsOpacity, "Text is drawn with the shared opacity, so it must be shown")
        XCTAssertTrue(text.showsTextStyle)
        XCTAssertFalse(text.showsStrokeWidth)
        XCTAssertEqual(AnnotationOptionsLayout.textSizePresets, [14, 20, 28, 40])

        XCTAssertTrue(AnnotationOptionsLayout(tool: .arrow).showsCurvedArrow)
        XCTAssertTrue(AnnotationOptionsLayout(tool: .rect).showsRoundedRect)
        for tool in [AnnotationToolKind.rect, .ellipse, .arrow, .freehand] {
            let layout = AnnotationOptionsLayout(tool: tool)
            XCTAssertTrue(layout.showsStrokeWidth && layout.showsOpacity && layout.showsPalette, "\(tool)")
        }
        // Each option belongs to one tool only.
        for tool in AnnotationToolKind.allCases {
            let layout = AnnotationOptionsLayout(tool: tool)
            XCTAssertEqual(layout.showsCurvedArrow, tool == .arrow, "\(tool)")
            XCTAssertEqual(layout.showsRoundedRect, tool == .rect, "\(tool)")
            XCTAssertEqual(layout.showsTextStyle, tool == .text, "\(tool)")
            XCTAssertEqual(layout.showsMosaicMode, tool == .mosaic, "\(tool)")
            XCTAssertEqual(layout.showsFill, tool == .rect || tool == .ellipse, "\(tool)")
            XCTAssertEqual(layout.showsSpotlightDim, tool == .spotlight, "\(tool)")
            XCTAssertEqual(layout.showsMagnifierZoom, tool == .magnifier, "\(tool)")
            XCTAssertEqual(layout.showsStampPicker, tool == .stamp, "\(tool)")
            XCTAssertEqual(layout.isEmpty, tool == .select, "\(tool)")
        }
        for tool in [AnnotationToolKind.line, .ruler] {
            let layout = AnnotationOptionsLayout(tool: tool)
            XCTAssertTrue(layout.showsStrokeWidth && layout.showsOpacity && layout.showsPalette, "\(tool)")
        }
        XCTAssertFalse(AnnotationOptionsLayout(tool: .spotlight).showsPalette, "A spotlight only dims")
        XCTAssertFalse(AnnotationOptionsLayout(tool: .stamp).showsPalette, "An emoji has its own colors")
    }

    // MARK: - Line, ruler, spotlight, magnifier, stamp; per-tool styles; toolbar settings

    func testHistoryWrittenBeforeNewStyleOptionsStillReads() throws {
        // A style as an earlier version saved it: no fill, font, or outline.
        let old = Data(#"{"color":{"r":1,"g":2,"b":3,"a":255},"stroke_width":5,"font_size":18,"opacity":0.5,"curved_arrow":true,"text_bold":true,"text_background":false}"#.utf8)
        let style = try JSONDecoder().decode(FfiAnnotationStyle.self, from: old)
        XCTAssertEqual(style.stroke_width, 5)
        XCTAssertEqual(style.opacity, 0.5)
        XCTAssertTrue(style.curved_arrow)
        XCTAssertFalse(style.filled)
        XCTAssertEqual(style.text_font, .system)
        XCTAssertFalse(style.text_outline)

        // A font this version does not know falls back to the system font, not a failed read.
        let unknownFont = Data(#"{"color":{"r":1,"g":2,"b":3,"a":255},"stroke_width":5,"font_size":18,"text_font":"gothic"}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(FfiAnnotationStyle.self, from: unknownFont).text_font, .system)
    }

    func testNewAnnotationKindsRoundTripAndMove() throws {
        var style = FfiAnnotationStyle(color: .blue, stroke_width: 3, font_size: 18)
        style.filled = true
        style.text_font = .serif
        style.text_outline = true
        let rect = FfiRect(min: FfiPoint(x: 10, y: 10), max: FfiPoint(x: 60, y: 40))
        let items: [AnnotationItem] = [
            .line(start: FfiPoint(x: 0, y: 0), end: FfiPoint(x: 30, y: 40), style: style),
            .ruler(start: FfiPoint(x: 0, y: 0), end: FfiPoint(x: 30, y: 40), style: style, px_per_pt: 2),
            .spotlight(rect: rect, dim: 0.5),
            .magnifier(rect: rect, zoom: 2, style: style),
            .stamp(position: FfiPoint(x: 20, y: 20), symbol: "⭐️", size: 40),
            .rect(rect: rect, style: style, corner_radius: 0)
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(items)
        let decoded = try JSONDecoder().decode([AnnotationItem].self, from: data)
        XCTAssertEqual(try encoder.encode(decoded), data)
        XCTAssertEqual(decoded.map(\.toolKind), [.line, .ruler, .spotlight, .magnifier, .stamp, .rect])

        for item in items {
            let moved = item.translated(dx: 5, dy: -3)
            let before = item.boundingBox
            let after = moved.boundingBox
            XCTAssertEqual(after.minX - before.minX, 5, accuracy: 0.01, "\(item.toolKind)")
            XCTAssertEqual(after.minY - before.minY, -3, accuracy: 0.01, "\(item.toolKind)")
        }

        // A line and a ruler are dragged by their ends.
        let line = items[0]
        XCTAssertNotNil(line.endpoints)
        XCTAssertFalse(line.hasResizeHandles)
        let stretched = line.withEndpoints(start: CGPoint(x: 1, y: 2), end: CGPoint(x: 50, y: 60))
        XCTAssertEqual(stretched.endpoints?.end, CGPoint(x: 50, y: 60))
        XCTAssertNil(items[2].endpoints)
        XCTAssertTrue(items[2].hasResizeHandles)

        // A line is hit near the line, not across the box it spans.
        XCTAssertTrue(line.hitTest(at: CGPoint(x: 15, y: 20), preferInterior: true))
        XCTAssertFalse(line.hitTest(at: CGPoint(x: 28, y: 2), preferInterior: true))
        // A spotlight is picked by its edge, so what it shows can still be clicked through.
        XCTAssertTrue(items[2].hitTest(at: CGPoint(x: 10, y: 25), preferInterior: true))
        XCTAssertFalse(items[2].hitTest(at: CGPoint(x: 35, y: 25), preferInterior: true))
    }

    func testRulerMeasuresInImagePixels() {
        let start = FfiPoint(x: 0, y: 0)
        XCTAssertEqual(ImageExportEngine.rulerLabel(start: start, end: FfiPoint(x: 100, y: 0), pxPerPt: 2), "200 px")
        XCTAssertEqual(ImageExportEngine.rulerLabel(start: start, end: FfiPoint(x: 30, y: 40), pxPerPt: 1), "50 px  30×40")
        // Almost straight: no width × height, which would only repeat the length.
        XCTAssertEqual(ImageExportEngine.rulerLabel(start: start, end: FfiPoint(x: 100, y: 1), pxPerPt: 1), "100 px")

        // Re-editing at another size keeps the label: points shrink, pixels per point grow.
        let ruler = AnnotationItem.ruler(start: start, end: FfiPoint(x: 100, y: 0), style: FfiAnnotationStyle(color: .red, stroke_width: 2, font_size: 12), px_per_pt: 2)
        guard case let .ruler(s, e, _, pxPerPt) = HistoryReEditWindowController.scaledAnnotation(ruler, by: 0.5) else {
            return XCTFail("still a ruler")
        }
        XCTAssertEqual(ImageExportEngine.rulerLabel(start: s, end: e, pxPerPt: pxPerPt), "200 px")
    }

    func testSpotlightsShareOneDimLayer() {
        let a = FfiRect(min: FfiPoint(x: 0, y: 0), max: FfiPoint(x: 10, y: 10))
        let b = FfiRect(min: FfiPoint(x: 20, y: 20), max: FfiPoint(x: 30, y: 30))
        XCTAssertNil(AnnotationItem.spotlightLayer(in: [.highlight(rect: a, color: .yellow)]))
        let layer = AnnotationItem.spotlightLayer(in: [.spotlight(rect: a, dim: 0.3), .spotlight(rect: b, dim: 0.6)])
        XCTAssertEqual(layer?.rects.count, 2)
        XCTAssertEqual(layer?.dim, 0.6)
    }

    /// Red, green, blue, and alpha of the pixel at (`x`, `y`), counted from the top-left.
    private func rgbaAt(_ image: CGImage, x: Int, y: Int) throws -> [UInt8] {
        let bytes = try rgbaBytes(of: image)
        let start = (y * image.width + x) * 4
        return Array(bytes[start..<(start + 4)])
    }

    private func makeSolidImage(width: Int, height: Int, red: UInt8, green: UInt8, blue: UInt8) throws -> CGImage {
        let ctx = try XCTUnwrap(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        ctx.setFillColor(CGColor(
            red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1
        ))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(ctx.makeImage())
    }

    /// `image` as RGBA bytes, top row first.
    private func rgbaBytes(of image: CGImage) throws -> [UInt8] {
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try XCTUnwrap(ctx.data)
        return Array(UnsafeRawBufferPointer(start: data, count: image.width * image.height * 4))
    }

    /// Black and white vertical stripes, two pixels each.
    private func makeStripes(width: Int, height: Int) throws -> CGImage {
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        for x in stride(from: 0, to: width, by: 4) {
            ctx.fill(CGRect(x: x, y: 0, width: 2, height: height))
        }
        return try XCTUnwrap(ctx.makeImage())
    }

    func testMagnifierShowsMosaicInsteadOfWhatItHides() throws {
        let source = try makeStripes(width: 120, height: 120)
        func rect(_ from: Float, _ to: Float) -> FfiRect {
            FfiRect(min: FfiPoint(x: from, y: from), max: FfiPoint(x: to, y: to))
        }
        // The lens enlarges pixels 50–70, all of them under the mosaic.
        let lens = AnnotationItem.magnifier(
            rect: rect(20, 100), zoom: 4, style: FfiAnnotationStyle(color: .red, stroke_width: 2, font_size: 12)
        )
        let mosaic = AnnotationItem.mosaic(rect: rect(45, 75), block_size: 20, mode: .frostedGlass, opacity: 1)
        /// The range of brightness in the lens, left of the mosaic itself.
        func contrast(_ annotations: [AnnotationItem]) throws -> Int {
            let image = try XCTUnwrap(ImageExportEngine.renderExport(
                source: source, cropPx: CGRect(x: 0, y: 0, width: 120, height: 120), annotations: annotations,
                scale: 1, config: AppConfigModel.defaultConfig(), beautifyOverride: false, watermarkOverride: false
            ))
            XCTAssertEqual(image.width, 120)
            let bytes = try rgbaBytes(of: image)
            let row = (28..<42).map { x in Int(bytes[(60 * 120 + x) * 4]) }
            return (row.max() ?? 0) - (row.min() ?? 0)
        }
        XCTAssertGreaterThan(try contrast([lens]), 150, "the stripes show without a mosaic")
        XCTAssertLessThan(try contrast([mosaic, lens]), 40)
        XCTAssertLessThan(try contrast([lens, mosaic]), 40, "whichever was drawn first")
    }

    func testMosaicHidesWhatIsOnATransparentBackground() throws {
        // Black strokes with nothing behind them, as text in a transparent PNG.
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: 120, height: 120, bitsPerComponent: 8, bytesPerRow: 0,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        for x in stride(from: 0, to: 120, by: 4) {
            ctx.fill(CGRect(x: x, y: 0, width: 2, height: 120))
        }
        let strokes = try XCTUnwrap(ctx.makeImage())
        func alphas(_ source: CGImage, mode: MosaicMode, opacity: Float) throws -> [Int] {
            let mosaic = AnnotationItem.mosaic(
                rect: FfiRect(min: FfiPoint(x: 20, y: 20), max: FfiPoint(x: 100, y: 100)),
                block_size: 20, mode: mode, opacity: opacity
            )
            let image = try XCTUnwrap(ImageExportEngine.renderExport(
                source: source, cropPx: CGRect(x: 0, y: 0, width: 120, height: 120), annotations: [mosaic],
                scale: 1, config: AppConfigModel.defaultConfig(), beautifyOverride: false, watermarkOverride: false
            ))
            let bytes = try rgbaBytes(of: image)
            return (50..<70).map { x in Int(bytes[(60 * 120 + x) * 4 + 3]) }
        }
        let opaque = try makeStripes(width: 120, height: 120)
        for mode in [MosaicMode.pixelate, .frostedGlass] {
            let covered = try alphas(strokes, mode: mode, opacity: 1)
            XCTAssertLessThan((covered.max() ?? 255) - (covered.min() ?? 0), 40, "\(mode): the strokes show through")
            // An opaque image stays opaque, under a see-through mosaic too.
            for opacity: Float in [1, 0.5] {
                XCTAssertGreaterThanOrEqual(try alphas(opaque, mode: mode, opacity: opacity).min() ?? 0, 253, "\(mode) \(opacity)")
            }
        }
    }

    func testMosaicHasNoTransparentEdges() throws {
        let source = try makeStripes(width: 90, height: 70)
        for mode in [MosaicMode.pixelate, .frostedGlass] {
            let patch = try XCTUnwrap(ImageExportEngine.renderMosaicPatch(
                source: source, cropRectPx: CGRect(x: 7, y: 5, width: 61, height: 43), blockSize: 16, mode: mode, scale: 1
            ))
            let bytes = try rgbaBytes(of: patch)
            let alphas = stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] }
            XCTAssertGreaterThanOrEqual(alphas.min() ?? 0, 254, "\(mode)")
        }
    }

    func testArrowKeepsItsShapeAtEveryScale() throws {
        func inkedHeight(scale: CGFloat, length: CGFloat, curved: Bool) throws -> CGFloat {
            let width = Int((length + 40) * scale), height = Int(240 * scale)
            let ctx = try XCTUnwrap(CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ))
            ImageExportEngine.drawTaperedArrow(
                ctx: ctx, start: CGPoint(x: 20 * scale, y: 120 * scale), end: CGPoint(x: (20 + length) * scale, y: 120 * scale),
                strokeWidth: 1 * scale, color: .black, curved: curved, scale: scale
            )
            let bytes = try rgbaBytes(of: try XCTUnwrap(ctx.makeImage()))
            let rows = (0..<height).filter { y in (0..<width).contains { x in bytes[(y * width + x) * 4 + 3] > 127 } }
            let top = try XCTUnwrap(rows.first), bottom = try XCTUnwrap(rows.last)
            return CGFloat(bottom - top + 1) / scale
        }
        // A thin arrow has the smallest head; a long curved one the widest curve.
        for (length, curved) in [(CGFloat(100), false), (CGFloat(600), true)] {
            let onScreen = try inkedHeight(scale: 1, length: length, curved: curved)
            let exported = try inkedHeight(scale: 3, length: length, curved: curved)
            XCTAssertEqual(exported, onScreen, accuracy: 2.5, "curved: \(curved)")
        }
    }

    @MainActor
    func testAutoRedactCountsOnlyMosaicsThatHideTheText() {
        let region = CGRect(x: 100, y: 100, width: 200, height: 24)
        let same: (rect: CGRect, opacity: Float) = (region, 1)
        XCTAssertTrue(SmartRedactService.isHidden(region, by: [same]))
        XCTAssertFalse(SmartRedactService.isHidden(region, by: []))
        XCTAssertFalse(SmartRedactService.isHidden(region, by: [(region, 0.5)]), "the text shows through")
        // Most of a phone number covered still leaves digits to read.
        let most = CGRect(x: 100, y: 100, width: 160, height: 24)
        XCTAssertFalse(SmartRedactService.isHidden(region, by: [(most, 1)]))
        // One drawn by hand around the text itself, without the padding, is enough.
        XCTAssertTrue(SmartRedactService.isHidden(region, by: [(region.insetBy(dx: 4, dy: 2), 1)]))
        // Shown at a quarter of its size, so is the padding: what is left out here is text.
        XCTAssertFalse(SmartRedactService.isHidden(region, by: [(region.insetBy(dx: 4, dy: 2), 1)], scale: 0.25))
        XCTAssertTrue(SmartRedactService.isHidden(region, by: [(region.insetBy(dx: 1, dy: 0.5), 1)], scale: 0.25))
    }

    func testAutoRedactFailureIsNotReportedAsNothingFound() {
        let failed = SmartRedactService.nothingRedactedNote(found: nil)
        let none = SmartRedactService.nothingRedactedNote(found: 0)
        let covered = SmartRedactService.nothingRedactedNote(found: 2)
        XCTAssertEqual(failed.kind, .warning)
        XCTAssertEqual(none.kind, .info)
        XCTAssertEqual(Set([failed.message, none.message, covered.message]).count, 3)
    }

    @MainActor
    func testClosingWhileTypingAsksBeforeLosingTheText() throws {
        let canvas = try makeTestCanvas(selection: CGRect(x: 50, y: 50, width: 300, height: 200)) { _ in }
        XCTAssertTrue(canvas.confirmsDiscard(viaButton: true), "nothing to lose yet")
        canvas.toolbarState.activeTool = .text
        canvas.mouseDown(with: try mouseEvent(.leftMouseDown))
        canvas.mouseUp(with: try mouseEvent(.leftMouseUp))
        let field = try XCTUnwrap(canvas.subviews.compactMap { $0 as? NSTextField }.first)
        XCTAssertFalse(canvas.hasAnnotations)
        field.stringValue = "note"
        XCTAssertTrue(canvas.hasAnnotations)
        XCTAssertFalse(canvas.confirmsDiscard(viaButton: true), "the first click says what would be lost")
        XCTAssertTrue(canvas.confirmsDiscard(viaButton: true))
    }

    @MainActor
    func testKeysThatCloseTheCaptureAskBeforeLosingAnnotations() throws {
        let selection = CGRect(x: 50, y: 50, width: 300, height: 200)
        let stamp = AnnotationItem.stamp(position: FfiPoint(x: 200, y: 150), symbol: StampSymbols.all[0], size: 40)
        for (key, code) in [("s", UInt16(1)), ("w", 13), ("o", 31)] {
            var results = 0
            let plain = try makeTestCanvas(selection: selection) { _ in results += 1 }
            plain.keyDown(with: try keyEvent(key, code))
            XCTAssertEqual(results, 1, "\(key): nothing to lose")

            results = 0
            let annotated = try makeTestCanvas(selection: selection, annotations: [stamp]) { _ in results += 1 }
            annotated.keyDown(with: try keyEvent(key, code))
            XCTAssertEqual(results, 0, "\(key): the first press only asks")
            XCTAssertNotNil(annotated.toolbarState.statusToast)
            annotated.keyDown(with: try keyEvent(key, code))
            XCTAssertEqual(results, 1, "\(key): the second goes ahead")
        }

        // Asked about one thing, another does not go ahead at once.
        var results = 0
        let canvas = try makeTestCanvas(selection: selection, annotations: [stamp]) { _ in results += 1 }
        canvas.keyDown(with: try keyEvent("s", 1))
        canvas.keyDown(with: try keyEvent("w", 13))
        XCTAssertEqual(results, 0)
        XCTAssertFalse(canvas.confirmsDiscard(.newCapture))
        XCTAssertTrue(canvas.confirmsDiscard(.newCapture))
    }

    @MainActor
    func testUndoWhileTypingTakesOnlyTheTypedText() throws {
        let stamp = AnnotationItem.stamp(position: FfiPoint(x: 80, y: 80), symbol: StampSymbols.all[0], size: 40)
        var copied: [AnnotationItem]?
        let canvas = try makeTestCanvas(
            selection: CGRect(x: 50, y: 50, width: 300, height: 200), annotations: [stamp]
        ) { result in
            if case let .copy(payload) = result { copied = payload.annotationsLocal }
        }
        // One step before the text, which undo must leave alone.
        canvas.toolbarState.activeTool = .stamp
        canvas.mouseDown(with: try mouseEvent(.leftMouseDown))
        canvas.mouseUp(with: try mouseEvent(.leftMouseUp))
        canvas.toolbarState.activeTool = .text
        canvas.mouseDown(with: try mouseEvent(.leftMouseDown))
        canvas.mouseUp(with: try mouseEvent(.leftMouseUp))
        let field = try XCTUnwrap(canvas.subviews.compactMap { $0 as? NSTextField }.first)
        field.stringValue = "note"

        canvas.performUndo()
        XCTAssertTrue(canvas.toolbarState.canUndo, "the stamp's step is still there")
        XCTAssertTrue(canvas.toolbarState.canRedo, "the text can be brought back")
        canvas.keyDown(with: try keyEvent("\r", 36))
        XCTAssertEqual(copied?.count, 2)
    }

    @MainActor
    func testUndoingADragKeepsARedactionThatArrivedDuringIt() throws {
        let stamp = AnnotationItem.stamp(position: FfiPoint(x: 200, y: 150), symbol: StampSymbols.all[0], size: 60)
        var copied: [AnnotationItem]?
        let canvas = try makeTestCanvas(
            selection: CGRect(x: 50, y: 50, width: 300, height: 200), annotations: [stamp]
        ) { result in
            if case let .copy(payload) = result { copied = payload.annotationsLocal }
        }
        func dragEvent(_ type: NSEvent.EventType, x: CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: x, y: 150), modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        canvas.mouseDown(with: try mouseEvent(.leftMouseDown))
        canvas.mouseDragged(with: try dragEvent(.leftMouseDragged, x: 220))
        // The reading that began before the drag is done.
        canvas.addRedaction([.mosaic(
            rect: FfiRect(min: FfiPoint(x: 60, y: 60), max: FfiPoint(x: 100, y: 80)), block_size: 12
        )])
        canvas.mouseDragged(with: try dragEvent(.leftMouseDragged, x: 240))
        canvas.mouseUp(with: try dragEvent(.leftMouseUp, x: 240))

        canvas.performUndo()
        XCTAssertTrue(canvas.toolbarState.canUndo, "the redaction is a step of its own")
        canvas.keyDown(with: try keyEvent("\r", 36))
        let left = try XCTUnwrap(copied)
        XCTAssertEqual(left.count, 2, "the redaction stays")
        XCTAssertTrue(ScreenshotHistoryStore.containsRedaction(left))
        let undone = try XCTUnwrap(left.first).boundingBox
        let original = stamp.translated(dx: -50, dy: -50).boundingBox
        XCTAssertEqual(undone.midX, original.midX, accuracy: 0.5, "the stamp is back where it was")

        canvas.performUndo()
        XCTAssertFalse(canvas.toolbarState.canUndo)
    }

    @MainActor
    func testShiftDragOnAWindowDrawsASquare() throws {
        let window = DetectedWindow(id: 7, appName: "App", title: "Window", rectTopLeft: CGRect(x: 100, y: 50, width: 200, height: 200))
        var recorded: CGRect?
        let canvas = try makeTestCanvas(windows: [window], selection: nil, recordMode: true) { result in
            if case let .startRecord(area, _, _) = result { recorded = area }
        }
        canvas.mouseMoved(with: try mouseEvent(.mouseMoved))
        canvas.mouseDown(with: try mouseEvent(.leftMouseDown, modifiers: .shift))
        XCTAssertTrue(canvas.toolbarState.hasSeveralWindows)
        for type in [NSEvent.EventType.leftMouseDragged, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: 280, y: 170), modifierFlags: .shift, timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            if type == .leftMouseUp { canvas.mouseUp(with: event) } else { canvas.mouseDragged(with: event) }
        }
        XCTAssertFalse(canvas.toolbarState.hasSeveralWindows)
        let area = try XCTUnwrap(recorded)
        XCTAssertEqual(area.width, 80, accuracy: 0.5)
        XCTAssertEqual(area.height, 80, accuracy: 0.5)
    }

    func testSelectingSmallTextDoesNotChangeTheRememberedSize() {
        let saved = AnnotationStyleMemory.lastUsed
        defer { AnnotationStyleMemory.lastUsed = saved }
        var config = AppConfigModel.defaultConfig()
        config.remember_annotation_style = true
        AnnotationStyleMemory.lastUsed = nil
        let editing = OverlayToolbarState()
        editing.restoreRemembered(config: config)
        editing.fontSize = 28
        // What selecting a text on an image shown at a fifth of its size does.
        editing.isSyncingSelection = true
        editing.fontSize = 4
        editing.isSyncingSelection = false
        editing.remember(config: config)

        let next = OverlayToolbarState()
        next.restoreRemembered(config: config)
        XCTAssertEqual(next.fontSize, 28)

        // A tiny size remembered by an earlier version comes back as the smallest one offered.
        AnnotationStyleMemory.lastUsed?.fontSize = 4
        next.restoreRemembered(config: config)
        XCTAssertEqual(next.fontSize, AnnotationStyleMemory.fontSizeRange.lowerBound)
    }

    @MainActor
    func testCopyWaitsForAutoRedact() throws {
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
        let capture = DisplayCaptureResult(
            displayID: 1, screenFrame: bounds, cgBounds: bounds, logicalWidth: 400, logicalHeight: 300,
            scaleFactor: 1, image: try XCTUnwrap(ctx.makeImage())
        )
        func press(_ characters: String, _ keyCode: UInt16, in canvas: CaptureCanvasView) throws {
            canvas.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: keyCode
            )))
        }
        var config = AppConfigModel.defaultConfig()
        config.remember_annotation_style = false
        var copies = 0
        var cancels = 0
        func makeCanvas() -> CaptureCanvasView {
            CaptureCanvasView(
                frame: bounds, capture: capture, windows: [], config: config,
                initialSelection: CGRect(x: 50, y: 50, width: 200, height: 100),
                ocrMode: false, recordMode: false, onSelectionStarted: { _ in }
            ) { result in
                switch result {
                case .copy: copies += 1
                case .cancel: cancels += 1
                default: XCTFail("unexpected result")
                }
            }
        }

        // Return copies at once when nothing is being redacted.
        try press("\r", 36, in: makeCanvas())
        XCTAssertEqual(copies, 1)

        // Right after I, the areas to cover are not known yet: copying must wait.
        let canvas = makeCanvas()
        try press("i", 34, in: canvas)
        try press("\r", 36, in: canvas)
        XCTAssertEqual(copies, 1, "the image would be copied without its redaction")
        // Esc drops the waiting copy first, and only then the capture.
        try press("\u{1b}", 53, in: canvas)
        XCTAssertEqual(cancels, 0)
        try press("\u{1b}", 53, in: canvas)
        XCTAssertEqual(cancels, 1)
    }

    @MainActor
    private func makeTestCanvas(
        windows: [DetectedWindow] = [],
        selection: CGRect?,
        annotations: [AnnotationItem] = [],
        recordMode: Bool = false,
        onFinish: @escaping (CaptureOverlayResult) -> Void
    ) throws -> CaptureCanvasView {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let capture = DisplayCaptureResult(
            displayID: 1, screenFrame: bounds, cgBounds: bounds, logicalWidth: 400, logicalHeight: 300,
            scaleFactor: 1, image: try XCTUnwrap(ctx.makeImage())
        )
        var config = AppConfigModel.defaultConfig()
        config.remember_annotation_style = false
        return CaptureCanvasView(
            frame: bounds, capture: capture, windows: windows, config: config,
            initialSelection: selection, initialAnnotations: annotations,
            ocrMode: false, recordMode: recordMode, onSelectionStarted: { _ in }, onFinish: onFinish
        )
    }

    /// The middle of the test canvas, the same point whichever way up the view is.
    @MainActor
    private func mouseEvent(_ type: NSEvent.EventType, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: 200, y: 150), modifierFlags: modifiers, timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    @MainActor
    private func keyEvent(_ characters: String, _ keyCode: UInt16, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
            context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: keyCode
        ))
    }

    @MainActor
    func testUndoneStyleDoesNotComeBackWithTheNextChange() throws {
        let symbols = StampSymbols.all
        var copied: [AnnotationItem]?
        let canvas = try makeTestCanvas(
            selection: CGRect(x: 50, y: 50, width: 300, height: 200),
            annotations: [.stamp(position: FfiPoint(x: 200, y: 150), symbol: symbols[0], size: 40)]
        ) { result in
            if case let .copy(payload) = result { copied = payload.annotationsLocal }
        }
        canvas.mouseDown(with: try mouseEvent(.leftMouseDown))
        canvas.mouseUp(with: try mouseEvent(.leftMouseUp))
        XCTAssertEqual(canvas.toolbarState.selectedAnnotationTool, .stamp)

        canvas.toolbarState.stampSize = 80
        canvas.keyDown(with: try keyEvent("z", 6, modifiers: .command))
        XCTAssertEqual(canvas.toolbarState.stampSize, 40, "the toolbar shows the size after undo")
        canvas.toolbarState.stampSymbol = symbols[1]
        canvas.keyDown(with: try keyEvent("\r", 36))
        guard case let .stamp(_, symbol, size)? = copied?.first else {
            return XCTFail("Expected the stamp to be copied")
        }
        XCTAssertEqual(symbol, symbols[1])
        XCTAssertEqual(size, 40, "the undone size came back")
    }

    @MainActor
    func testSeveralWindowsSayWhyTheyCannotBeAnnotated() throws {
        let window = DetectedWindow(id: 7, appName: "App", title: "Window", rectTopLeft: CGRect(x: 100, y: 50, width: 200, height: 200))
        // Record mode reads no window outlines, which would need screen access.
        let canvas = try makeTestCanvas(windows: [window], selection: nil, recordMode: true) { _ in
            XCTFail("nothing should finish the capture")
        }
        canvas.mouseMoved(with: try mouseEvent(.mouseMoved))
        canvas.mouseDown(with: try mouseEvent(.leftMouseDown, modifiers: .shift))
        XCTAssertTrue(canvas.toolbarState.hasSeveralWindows)
        let keys: [(String, UInt16)] = [("r", 15), ("i", 34), ("s", 1), ("w", 13)]
        for (key, code) in keys {
            canvas.toolbarState.statusToast = nil
            canvas.keyDown(with: try keyEvent(key, code))
            XCTAssertNotNil(canvas.toolbarState.statusToast, key)
            XCTAssertEqual(canvas.toolbarState.activeTool, .select, key)
            XCTAssertFalse(canvas.toolbarState.isSmartRedacting, key)
        }
        // ⇧-clicking the window again takes it out.
        canvas.mouseDown(with: try mouseEvent(.leftMouseDown, modifiers: .shift))
        XCTAssertFalse(canvas.toolbarState.hasSeveralWindows)
    }

    func testEachToolKeepsItsOwnColorAndWidth() {
        var config = AppConfigModel.defaultConfig()
        config.remember_annotation_style = false
        let state = OverlayToolbarState()
        state.restoreRemembered(config: config)
        let base = state.selectedColor

        state.activeTool = .rect
        XCTAssertEqual(state.selectedColor, base, "A tool not used yet starts from the base color")
        state.selectedColor = .green
        state.strokeWidth = 9

        state.activeTool = .highlight
        XCTAssertEqual(state.selectedColor, .yellow, "Highlights start yellow")
        state.activeTool = .arrow
        XCTAssertEqual(state.selectedColor, base)
        XCTAssertNotEqual(state.strokeWidth, 9)

        state.activeTool = .rect
        XCTAssertEqual(state.selectedColor, .green)
        XCTAssertEqual(state.strokeWidth, 9)

        // A mosaic has no color, so picking one with it does not change the base.
        var memory = ToolStyleMemory()
        memory.record(color: .purple, for: .mosaic)
        XCTAssertNil(memory.color(for: .mosaic))
        memory.record(strokeWidth: 6, for: .counter)
        XCTAssertNil(memory.strokeWidth(for: .counter))

        // Pins remember per tool the same way.
        let pin = PinControlState(windowOpacity: 1, annotationDefaults: AnnotationDefaults(config: AppConfigModel.defaultConfig()))
        pin.activeTool = .rect
        pin.selectedColor = .blue
        pin.activeTool = .highlight
        XCTAssertEqual(pin.selectedColor, .yellow)
        pin.activeTool = .rect
        XCTAssertEqual(pin.selectedColor, .blue)
    }

    func testRememberedStyleFromAnEarlierVersionStillRestores() throws {
        let saved = UserDefaults.standard.data(forKey: AnnotationStyleMemory.storageKey)
        defer {
            // Through `lastUsed`, so its cached copy is put back too.
            AnnotationStyleMemory.lastUsed = saved.flatMap { try? JSONDecoder().decode(AnnotationStyleMemory.self, from: $0) }
            if let saved {
                UserDefaults.standard.set(saved, forKey: AnnotationStyleMemory.storageKey)
            }
        }
        var config = AppConfigModel.defaultConfig()
        config.remember_annotation_style = true
        let first = OverlayToolbarState()
        first.restoreRemembered(config: config)
        first.stampSymbol = "🔥"
        first.filled = true
        first.activeTool = .arrow
        first.selectedColor = .purple
        first.remember(config: config)

        let second = OverlayToolbarState()
        second.restoreRemembered(config: config)
        XCTAssertEqual(second.stampSymbol, "🔥")
        XCTAssertTrue(second.filled)
        second.activeTool = .arrow
        XCTAssertEqual(second.selectedColor, .purple)

        // Stored by an earlier version: none of the new keys.
        var stored = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(UserDefaults.standard.data(forKey: AnnotationStyleMemory.storageKey))) as? [String: Any])
        for key in ["filled", "textFont", "textOutline", "spotlightDim", "magnifierZoom", "stampSymbol", "stampSize", "toolStyles"] {
            stored.removeValue(forKey: key)
        }
        // `lastUsed` caches what it read, so the older style is decoded here and handed to it.
        let older = try JSONDecoder().decode(AnnotationStyleMemory.self, from: JSONSerialization.data(withJSONObject: stored))
        XCTAssertNil(older.toolStyles)
        AnnotationStyleMemory.lastUsed = older
        let third = OverlayToolbarState()
        third.restoreRemembered(config: config)
        XCTAssertEqual(third.stampSymbol, StampSymbols.defaultSymbol)
        XCTAssertFalse(third.filled)
    }

    func testToolbarToolsAndAppearanceSettings() throws {
        var config = AppConfigModel.defaultConfig()
        XCTAssertEqual(config.hiddenAnnotationTools, Set(AnnotationToolKind.hiddenByDefault))
        XCTAssertEqual(config.floating_bar_appearance, .dark)

        config.hiddenAnnotationTools = [.mosaic, .select]
        XCTAssertEqual(config.hiddenAnnotationTools, [.mosaic], "Select is always on the toolbar")
        XCTAssertEqual(config.annotation_toolbar_hidden, ["mosaic"])

        // A tool from a later version is kept, not dropped, when the list is changed here.
        config.annotation_toolbar_hidden = ["blur", "ruler"]
        XCTAssertEqual(config.hiddenAnnotationTools, [.ruler])
        config.hiddenAnnotationTools = [.ruler, .stamp]
        XCTAssertEqual(config.annotation_toolbar_hidden, ["ruler", "stamp", "blur"])

        // Settings written before these existed read with the defaults.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(AppConfigModel.defaultConfig())) as? [String: Any])
        json.removeValue(forKey: "annotation_toolbar_hidden")
        json["floating_bar_appearance"] = "sepia"
        let read = try JSONDecoder().decode(AppConfigModel.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read.hiddenAnnotationTools, Set(AnnotationToolKind.hiddenByDefault))
        XCTAssertEqual(read.floating_bar_appearance, .dark)
        XCTAssertNil(FloatingBarAppearance.system.nsAppearance)

        XCTAssertEqual(SettingAnchor.firstMatch("ruler", in: .annotation), .annotationTools)
        XCTAssertEqual(SettingAnchor.firstMatch("外观", in: .annotation), .barAppearance)
    }

    func testToolDefaultsFromSettings() throws {
        var config = AppConfigModel.defaultConfig()
        config.remember_annotation_style = false
        XCTAssertEqual(config.annotation_tool_defaults, .builtInDefaults)
        XCTAssertNil(AnnotationDefaults(config: config).tools, "Built-in tool defaults are not stored")

        config.annotation_tool_defaults.colors[AnnotationToolKind.arrow.rawValue] = .blue
        config.annotation_tool_defaults.strokeWidths[AnnotationToolKind.arrow.rawValue] = 7
        config.annotation_tool_defaults.colors[AnnotationToolKind.highlight.rawValue] = nil
        XCTAssertNotNil(AnnotationDefaults(config: config).tools)

        let state = OverlayToolbarState()
        state.restoreRemembered(config: config)
        let base = state.selectedColor
        state.activeTool = .arrow
        XCTAssertEqual(state.selectedColor, .blue)
        XCTAssertEqual(state.strokeWidth, 7)
        state.activeTool = .highlight
        XCTAssertEqual(state.selectedColor, base, "A tool taken back to the default uses the base color")
        state.activeTool = .rect
        XCTAssertEqual(state.selectedColor, base)
        // A color picked during the capture wins over the tool's default.
        state.activeTool = .arrow
        state.selectedColor = .green
        state.activeTool = .rect
        state.activeTool = .arrow
        XCTAssertEqual(state.selectedColor, .green)

        let pin = PinControlState(windowOpacity: 1, annotationDefaults: AnnotationDefaults(config: config))
        pin.activeTool = .rect
        pin.activeTool = .arrow
        XCTAssertEqual(pin.selectedColor, .blue)
        XCTAssertEqual(pin.strokeWidth, 7)

        // A settings file from before tool defaults gets the built-in ones.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(AppConfigModel.defaultConfig())) as? [String: Any])
        json.removeValue(forKey: "annotation_tool_defaults")
        let read = try JSONDecoder().decode(AppConfigModel.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read.annotation_tool_defaults, .builtInDefaults)

        var memory = ToolStyleMemory.builtInDefaults
        memory.clear(.highlight)
        XCTAssertNil(memory.color(for: .highlight, defaults: ToolStyleMemory()))
        XCTAssertFalse(ToolStyleMemory.styledTools.contains(.mosaic), "A mosaic has no color or width")
        XCTAssertTrue(ToolStyleMemory.styledTools.contains(.counter))
        XCTAssertEqual(SettingAnchor.firstMatch("per-tool", in: .annotation), .toolDefaults)
    }

    func testRememberedStyleSurvivesWhileToolDefaultsAreBuiltIn() {
        let saved = AnnotationStyleMemory.lastUsed
        defer { AnnotationStyleMemory.lastUsed = saved }
        var config = AppConfigModel.defaultConfig()
        config.remember_annotation_style = true
        let first = OverlayToolbarState()
        first.restoreRemembered(config: config)
        first.activeTool = .arrow
        first.selectedColor = .purple
        first.remember(config: config)

        let second = OverlayToolbarState()
        second.restoreRemembered(config: config)
        second.activeTool = .arrow
        XCTAssertEqual(second.selectedColor, .purple)

        // Changing a tool's default starts from the new defaults, like any other default.
        config.annotation_tool_defaults.colors[AnnotationToolKind.arrow.rawValue] = .blue
        let third = OverlayToolbarState()
        third.restoreRemembered(config: config)
        third.activeTool = .arrow
        XCTAssertEqual(third.selectedColor, .blue)
    }

    func testOpenedImageScaleComesFromItsResolution() {
        XCTAssertEqual(ImageFileLoader.pixelsPerPoint(pixelWidth: 2880, pointWidth: 1440), 2)
        XCTAssertEqual(ImageFileLoader.pixelsPerPoint(pixelWidth: 800, pointWidth: 800), 1)
        XCTAssertEqual(ImageFileLoader.pixelsPerPoint(pixelWidth: 300, pointWidth: 600), 1, "Never below one pixel per point")
        XCTAssertEqual(ImageFileLoader.pixelsPerPoint(pixelWidth: 9000, pointWidth: 1000), 3)
        XCTAssertEqual(ImageFileLoader.pixelsPerPoint(pixelWidth: 100, pointWidth: 0), 1)
        XCTAssertTrue(ImageFileLoader.isImageFile(URL(fileURLWithPath: "/tmp/nothing-here.png")))
        XCTAssertFalse(ImageFileLoader.isImageFile(URL(fileURLWithPath: "/tmp/nothing-here.txt")))
        XCTAssertFalse(ImageFileLoader.isImageFile(URL(string: "myshot://capture")!))
    }

    func testClipboardImageScaleIsTakenFromCapturesOnly() throws {
        XCTAssertEqual(ImageFileLoader.captureScale(pixelWidth: 2880, pointWidth: 1440), 2)
        XCTAssertEqual(ImageFileLoader.captureScale(pixelWidth: 1179, pointWidth: 393), 3)
        XCTAssertNil(ImageFileLoader.captureScale(pixelWidth: 800, pointWidth: 800), "it does not say")
        XCTAssertNil(ImageFileLoader.captureScale(pixelWidth: 3000, pointWidth: 720), "a 300 dpi scan")
        XCTAssertNil(ImageFileLoader.captureScale(pixelWidth: 3000, pointWidth: 900), "a 240 dpi photo")
        XCTAssertNil(ImageFileLoader.captureScale(pixelWidth: 100, pointWidth: 0))

        let pixels = try XCTUnwrap(makePatternImage(width: 200, height: 120, scrollOffset: 0))
        let rep = NSBitmapImageRep(cgImage: pixels)
        rep.size = NSSize(width: 100, height: 60)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let retina = try XCTUnwrap(ClipboardService.ClipboardImage(try XCTUnwrap(NSImage(data: png))))
        XCTAssertEqual(retina.captureScale, 2)
        XCTAssertEqual(retina.image.width, 200)
    }

    func testAnnotationToolKeysAreSharedAndDistinct() {
        XCTAssertEqual(AnnotationToolKind.allCases.map(\.shortcutKey).joined(), "VREALPMHXNUFZK")
        XCTAssertEqual(Set(AnnotationToolKind.allCases.map(\.shortcutKey)).count, AnnotationToolKind.allCases.count)
        for tool in AnnotationToolKind.allCases {
            XCTAssertEqual(AnnotationToolKind(shortcutKey: tool.shortcutKey), tool)
            XCTAssertEqual(AnnotationToolKind(shortcutKey: tool.shortcutKey.lowercased()), tool)
        }
        for other in ["c", "g", "t", "o", "i", "s", "w", "", "rr"] {
            XCTAssertNil(AnnotationToolKind(shortcutKey: other), other)
        }
    }

    func testPinKeysPickToolsOnlyWhileAnnotating() {
        // Not annotating: A starts annotating, C compares, G needs Compare, tool keys do nothing.
        XCTAssertEqual(PinKeyAction.forKey("a", isAnnotating: false, isCompareMode: false), .toggleAnnotate)
        XCTAssertEqual(PinKeyAction.forKey("c", isAnnotating: false, isCompareMode: false), .toggleCompare)
        XCTAssertNil(PinKeyAction.forKey("g", isAnnotating: false, isCompareMode: false))
        XCTAssertEqual(PinKeyAction.forKey("g", isAnnotating: false, isCompareMode: true), .togglePixelGrid)
        XCTAssertNil(PinKeyAction.forKey("r", isAnnotating: false, isCompareMode: false))

        // Annotating: every capture-toolbar tool key picks its tool, A included.
        for tool in AnnotationToolKind.allCases {
            XCTAssertEqual(
                PinKeyAction.forKey(tool.shortcutKey.lowercased(), isAnnotating: true, isCompareMode: false),
                .selectTool(tool)
            )
        }
        XCTAssertEqual(PinKeyAction.forKey("A", isAnnotating: true, isCompareMode: false), .selectTool(.arrow))
        // The pin's own keys still work while annotating.
        XCTAssertEqual(PinKeyAction.forKey("c", isAnnotating: true, isCompareMode: false), .toggleCompare)
        XCTAssertEqual(PinKeyAction.forKey("g", isAnnotating: true, isCompareMode: true), .togglePixelGrid)
        XCTAssertNil(PinKeyAction.forKey("j", isAnnotating: true, isCompareMode: false))
    }

    func testPinAnnotationStyleStartsFromSettingsAndCarriesEveryOption() {
        var config = AppConfigModel.defaultConfig()
        config.default_annotation_color = .blue
        config.default_stroke_width = 7
        config.default_font_size = 28
        config.default_mosaic_mode = .frostedGlass
        config.default_mosaic_block_size = 18
        let state = PinControlState(windowOpacity: 0.8, annotationDefaults: AnnotationDefaults(config: config))
        XCTAssertEqual(state.windowOpacity, 0.8)
        XCTAssertEqual(state.selectedColor, .blue)
        XCTAssertEqual(state.strokeWidth, 7)
        XCTAssertEqual(state.fontSize, 28)
        XCTAssertEqual(state.mosaicMode, .frostedGlass)
        XCTAssertEqual(state.mosaicBlockSize, 18)
        XCTAssertEqual(state.rectCornerRadius, 0)

        state.opacity = 0.5
        state.curvedArrow = true
        state.textBold = true
        state.textBackground = true
        state.roundedRect = true
        let style = state.annotationStyle
        XCTAssertEqual(style.color, .blue)
        XCTAssertEqual(style.stroke_width, 7)
        XCTAssertEqual(style.font_size, 28)
        XCTAssertEqual(style.opacity, 0.5)
        XCTAssertTrue(style.curved_arrow)
        XCTAssertTrue(style.text_bold)
        XCTAssertTrue(style.text_background)
        XCTAssertEqual(state.rectCornerRadius, AnnotationStyleMemory.roundedRectRadius)

        // A custom color is one outside the palette.
        XCTAssertFalse(state.isCustomColor)
        state.selectedColor = FfiRgbaColor(r: 12, g: 34, b: 56, a: 255)
        XCTAssertTrue(state.isCustomColor)
    }

    func testExportedStepNumberUsesItsOpacity() throws {
        let ctx = try XCTUnwrap(CGContext(
            data: nil,
            width: 60,
            height: 60,
            bitsPerComponent: 8,
            bytesPerRow: 60 * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
        let source = try XCTUnwrap(ctx.makeImage())

        var config = AppConfigModel.defaultConfig()
        config.watermark_enabled = false
        config.add_shadow = false
        config.auto_round_corners = false

        func discGreen(opacity: Float) throws -> UInt8 {
            let style = FfiAnnotationStyle(color: .red, stroke_width: 4, font_size: 20, opacity: opacity)
            let image = try XCTUnwrap(ImageExportEngine.renderExport(
                source: source,
                cropPx: CGRect(x: 0, y: 0, width: 60, height: 60),
                annotations: [.counter(position: FfiPoint(x: 30, y: 30), number: 1, style: style)],
                scale: 1,
                config: config,
                beautifyOverride: false,
                watermarkOverride: false
            ))
            // Read a point inside the 12 px disc, left of the digit.
            let out = try XCTUnwrap(CGContext(
                data: nil,
                width: 60,
                height: 60,
                bitsPerComponent: 8,
                bytesPerRow: 60 * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ))
            out.draw(image, in: CGRect(x: 0, y: 0, width: 60, height: 60))
            let bytes = try XCTUnwrap(out.data).assumingMemoryBound(to: UInt8.self)
            let x = 21, y = 30
            return bytes[(y * 60 + x) * 4 + 1]
        }

        // Red over white: green drops to the red's 63 when opaque, and stays near halfway at 50%.
        XCTAssertLessThan(try discGreen(opacity: 1), 100)
        XCTAssertGreaterThan(try discGreen(opacity: 0.5), 120)
    }
}
