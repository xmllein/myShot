import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

enum ImageFormatModel: String, Codable, CaseIterable, Identifiable {
    case Png
    case Jpeg
    case Webp

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .Png: return "PNG"
        case .Jpeg: return "JPEG"
        case .Webp: return "WebP"
        }
    }
    var fileExtension: String {
        switch self {
        case .Png: return "png"
        case .Jpeg: return "jpg"
        case .Webp: return "webp"
        }
    }

    var utTypeIdentifier: String {
        switch self {
        case .Png: return "public.png"
        case .Jpeg: return "public.jpeg"
        case .Webp: return "org.webmproject.webp"
        }
    }

    /// Whether this Mac's ImageIO can encode the format (WebP encoding is not available on every macOS).
    var isEncodingSupported: Bool {
        ImageFormatModel.encodableTypeIdentifiers.contains(utTypeIdentifier)
    }

    /// The format files are actually written in: an unsupported format falls back to PNG,
    /// so the file extension always matches the encoded bytes.
    var effectiveFormat: ImageFormatModel {
        isEncodingSupported ? self : .Png
    }

    /// Formats offered in Preferences: only the ones this Mac can really encode.
    static var selectableCases: [ImageFormatModel] {
        allCases.filter(\.isEncodingSupported)
    }

    private static let encodableTypeIdentifiers: Set<String> = {
        let ids = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        return Set(ids)
    }()
}

struct HotkeyConfigModel: Codable, Equatable {
    // Defaults for a new install. ⌃⇧ and a letter types nothing, unlike ⌥ and a letter (å, ß, ø…),
    // so a global hotkey here takes no character from the user. Only the four main actions get
    // one; the rest are off (empty) until the user sets them.
    var capture_area: String = "Ctrl + Shift + A"
    var capture_last_area: String = ""
    var capture_window_under_cursor: String = ""
    var pin_from_clipboard: String = "Ctrl + Shift + S"
    var capture_delayed: String = ""
    var capture_ocr: String = "Ctrl + Shift + O"
    var capture_record: String = "Ctrl + Shift + W"
    var open_history: String = ""
    var scroll_capture: String = ""
    var frame_clipboard: String = ""
    var capture_full_screen: String = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // A settings file is written by an earlier myShot. A key missing from it keeps the hotkey
        // that myShot was using then, rather than the new default.
        let earlier = HotkeyConfigModel.earlierDefaults
        capture_area = (try? c.decode(String.self, forKey: .capture_area)) ?? earlier.capture_area
        capture_last_area = (try? c.decode(String.self, forKey: .capture_last_area)) ?? earlier.capture_last_area
        capture_window_under_cursor = (try? c.decode(String.self, forKey: .capture_window_under_cursor)) ?? earlier.capture_window_under_cursor
        pin_from_clipboard = (try? c.decode(String.self, forKey: .pin_from_clipboard)) ?? earlier.pin_from_clipboard
        capture_delayed = (try? c.decode(String.self, forKey: .capture_delayed)) ?? earlier.capture_delayed
        capture_ocr = (try? c.decode(String.self, forKey: .capture_ocr)) ?? earlier.capture_ocr
        capture_record = (try? c.decode(String.self, forKey: .capture_record)) ?? earlier.capture_record
        open_history = (try? c.decode(String.self, forKey: .open_history)) ?? earlier.open_history
        scroll_capture = (try? c.decode(String.self, forKey: .scroll_capture)) ?? ""
        frame_clipboard = (try? c.decode(String.self, forKey: .frame_clipboard)) ?? ""
        capture_full_screen = (try? c.decode(String.self, forKey: .capture_full_screen)) ?? ""
    }

    /// The defaults before 1.0.7, ⌥ and a letter. Settings written by those versions read with
    /// these, so updating myShot never changes a hotkey someone is used to.
    static let earlierDefaults: HotkeyConfigModel = {
        var hotkeys = HotkeyConfigModel()
        hotkeys.capture_area = "Opt + A"
        hotkeys.capture_last_area = "Opt + L"
        hotkeys.capture_window_under_cursor = "Opt + Z"
        hotkeys.pin_from_clipboard = "Opt + S"
        hotkeys.capture_delayed = "Opt + D"
        hotkeys.capture_ocr = "Opt + O"
        hotkeys.capture_record = "Opt + W"
        hotkeys.open_history = "Opt + H"
        return hotkeys
    }()

    /// The spec configured for `action`.
    subscript(action: HotkeyAction) -> String {
        get {
            switch action {
            case .captureArea: return capture_area
            case .captureLastArea: return capture_last_area
            case .captureWindowUnderCursor: return capture_window_under_cursor
            case .pinFromClipboard: return pin_from_clipboard
            case .captureDelayed: return capture_delayed
            case .captureOCR: return capture_ocr
            case .captureRecord: return capture_record
            case .openHistory: return open_history
            case .scrollCapture: return scroll_capture
            case .frameClipboard: return frame_clipboard
            case .captureFullScreen: return capture_full_screen
            }
        }
        set {
            switch action {
            case .captureArea: capture_area = newValue
            case .captureLastArea: capture_last_area = newValue
            case .captureWindowUnderCursor: capture_window_under_cursor = newValue
            case .pinFromClipboard: pin_from_clipboard = newValue
            case .captureDelayed: capture_delayed = newValue
            case .captureOCR: capture_ocr = newValue
            case .captureRecord: capture_record = newValue
            case .openHistory: open_history = newValue
            case .scrollCapture: scroll_capture = newValue
            case .frameClipboard: frame_clipboard = newValue
            case .captureFullScreen: capture_full_screen = newValue
            }
        }
    }
}

extension HotkeyAction {
    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .captureArea: return L10n.t("截图", "Capture", isEnglish: isEnglish)
        case .captureLastArea: return L10n.t("截取上次区域", "Capture Last Area", isEnglish: isEnglish)
        case .captureWindowUnderCursor: return L10n.t("截取光标下窗口", "Capture Window Under Cursor", isEnglish: isEnglish)
        case .pinFromClipboard: return L10n.t("从剪贴板贴图", "Pin from Clipboard", isEnglish: isEnglish)
        case .captureDelayed: return L10n.t("延时截图", "Delayed Capture", isEnglish: isEnglish)
        case .captureOCR: return L10n.t("识别文字", "Recognize Text", isEnglish: isEnglish)
        case .captureRecord: return L10n.t("开始 / 停止录屏", "Start / Stop Recording", isEnglish: isEnglish)
        case .openHistory: return L10n.t("截图历史", "History", isEnglish: isEnglish)
        case .scrollCapture: return L10n.t("长截图", "Scrolling Capture", isEnglish: isEnglish)
        case .frameClipboard: return L10n.t("给剪贴板图片加壳", "Frame Clipboard Image", isEnglish: isEnglish)
        case .captureFullScreen: return L10n.t("全屏截图", "Capture Full Screen", isEnglish: isEnglish)
        }
    }
}

enum RecordFormat: String, Codable, CaseIterable, Identifiable {
    case mp4
    case mov
    case gif

    var id: String { rawValue }
    var displayName: String { rawValue.uppercased() }
    var fileExtension: String { rawValue }

    /// Frame rates offered for this format. A GIF frame lasts at least 0.02 s, so 60 fps would
    /// play at 50; GIF offers 15 and 30 only.
    var frameRates: [Int] { self == .gif ? [15, 30] : [15, 30, 60] }

    /// `fps` if this format offers it, else the nearest lower rate it does offer.
    func supportedFrameRate(_ fps: Int) -> Int {
        frameRates.last(where: { $0 <= fps }) ?? frameRates[0]
    }
}

/// Video bitrate of MP4 and MOV recordings; GIF ignores it.
enum RecordQuality: String, Codable, CaseIterable, Identifiable {
    case high
    case standard
    case compact

    var id: String { rawValue }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .high: return L10n.t("高", "High", isEnglish: isEnglish)
        case .standard: return L10n.t("标准", "Standard", isEnglish: isEnglish)
        case .compact: return L10n.t("小文件", "Small File", isEnglish: isEnglish)
        }
    }

    /// Average bitrate in bits per second for a video of `width` × `height` pixels.
    func bitrate(width: Int, height: Int) -> Int {
        let pixels = max(1, width) * max(1, height)
        switch self {
        case .high: return max(4_000_000, pixels * 6)
        case .standard: return max(2_500_000, pixels * 3)
        case .compact: return max(1_200_000, pixels * 3 / 2)
        }
    }
}

/// Where the floating thumbnail after a capture or recording appears.
enum ThumbnailCorner: String, Codable, CaseIterable, Identifiable {
    case bottomRight
    case bottomLeft
    case topRight
    case topLeft

    var id: String { rawValue }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .bottomRight: return L10n.t("右下角", "Bottom Right", isEnglish: isEnglish)
        case .bottomLeft: return L10n.t("左下角", "Bottom Left", isEnglish: isEnglish)
        case .topRight: return L10n.t("右上角", "Top Right", isEnglish: isEnglish)
        case .topLeft: return L10n.t("左上角", "Top Left", isEnglish: isEnglish)
        }
    }
}

enum SelectionDoubleClickAction: String, Codable, CaseIterable, Identifiable {
    case copy
    case pin
    case save
    case none

    var id: String { rawValue }

    var displayName: String {
        displayName(isEnglish: L10n.isEnglish)
    }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .copy: return L10n.t("复制", "Copy", isEnglish: isEnglish)
        case .pin: return L10n.t("贴图", "Pin", isEnglish: isEnglish)
        case .save: return L10n.t("保存", "Save", isEnglish: isEnglish)
        case .none: return L10n.t("无", "None", isEnglish: isEnglish)
        }
    }
}

enum BeautifyPreset: String, Codable, CaseIterable, Identifiable {
    case transparent
    case cleanWhite
    case ocean
    case sunset
    case aurora
    case lavender
    case midnight
    case candy

    var id: String { rawValue }
    var displayName: String {
        displayName(isEnglish: L10n.isEnglish)
    }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .transparent: return L10n.t("透明背景", "Transparent", isEnglish: isEnglish)
        case .cleanWhite: return L10n.t("纯净白", "Clean White", isEnglish: isEnglish)
        case .ocean: return L10n.t("深海蓝", "Ocean", isEnglish: isEnglish)
        case .sunset: return L10n.t("落日橘", "Sunset", isEnglish: isEnglish)
        case .aurora: return L10n.t("极光青", "Aurora", isEnglish: isEnglish)
        case .lavender: return L10n.t("薰衣草", "Lavender", isEnglish: isEnglish)
        case .midnight: return L10n.t("午夜灰", "Midnight", isEnglish: isEnglish)
        case .candy: return L10n.t("樱花粉", "Candy", isEnglish: isEnglish)
        }
    }

    var isTransparent: Bool {
        self == .transparent
    }

    var cgColors: [CGColor] {
        switch self {
        case .transparent:
            return [NSColor.clear.cgColor, NSColor.clear.cgColor]
        case .cleanWhite:
            return [
                NSColor(srgbRed: 0.98, green: 0.985, blue: 0.995, alpha: 1).cgColor,
                NSColor(srgbRed: 0.93, green: 0.945, blue: 0.97, alpha: 1).cgColor
            ]
        case .ocean:
            return [
                NSColor(srgbRed: 0.08, green: 0.56, blue: 0.96, alpha: 1).cgColor,
                NSColor(srgbRed: 0.25, green: 0.22, blue: 0.85, alpha: 1).cgColor
            ]
        case .sunset:
            return [
                NSColor(srgbRed: 0.99, green: 0.45, blue: 0.32, alpha: 1).cgColor,
                NSColor(srgbRed: 0.65, green: 0.18, blue: 0.72, alpha: 1).cgColor
            ]
        case .aurora:
            return [
                NSColor(srgbRed: 0.06, green: 0.74, blue: 0.62, alpha: 1).cgColor,
                NSColor(srgbRed: 0.14, green: 0.34, blue: 0.78, alpha: 1).cgColor
            ]
        case .lavender:
            return [
                NSColor(srgbRed: 0.48, green: 0.42, blue: 0.96, alpha: 1).cgColor,
                NSColor(srgbRed: 0.88, green: 0.45, blue: 0.78, alpha: 1).cgColor
            ]
        case .midnight:
            return [
                NSColor(srgbRed: 0.16, green: 0.19, blue: 0.26, alpha: 1).cgColor,
                NSColor(srgbRed: 0.08, green: 0.09, blue: 0.13, alpha: 1).cgColor
            ]
        case .candy:
            return [
                NSColor(srgbRed: 0.98, green: 0.55, blue: 0.68, alpha: 1).cgColor,
                NSColor(srgbRed: 0.99, green: 0.78, blue: 0.52, alpha: 1).cgColor
            ]
        }
    }

    var swiftUIColors: [Color] {
        cgColors.map { Color(cgColor: $0) }
    }
}

enum BeautifyOutputMode: String, Codable, CaseIterable, Identifiable {
    case clipboard
    case localFile
    case both

    var id: String { rawValue }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .clipboard: return L10n.t("剪贴板", "Clipboard", isEnglish: isEnglish)
        case .localFile: return L10n.t("文件", "File", isEnglish: isEnglish)
        case .both: return L10n.t("文件 + 剪贴板", "File + Clipboard", isEnglish: isEnglish)
        }
    }
}

enum DeviceFrameStyle: String, Codable, CaseIterable, Identifiable {
    case macBookAir13
    case macBookAirM2
    case macBookPro14
    case macBookPro16
    case iMac24
    case studioDisplay
    case iPhonePro
    case iPadPro
    case macWindow
    case none

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "macBookPro14"
        if raw == "macBookBezel" {
            self = .macBookPro14
        } else {
            self = DeviceFrameStyle(rawValue: raw) ?? .macBookPro14
        }
    }

    var displayName: String {
        displayName(isEnglish: L10n.isEnglish)
    }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .macBookAir13: return "MacBook Air 13\""
        case .macBookAirM2: return "MacBook Air 13\" M2"
        case .macBookPro14: return "MacBook Pro 14\""
        case .macBookPro16: return "MacBook Pro 16\""
        case .iMac24: return "iMac 24\""
        case .studioDisplay: return "Studio Display"
        case .iPhonePro: return "iPhone 16 Pro"
        case .iPadPro: return "iPad Pro"
        case .macWindow: return L10n.t("macOS 窗口", "macOS Window", isEnglish: isEnglish)
        case .none: return L10n.t("纯渐变卡片", "Gradient Only", isEnglish: isEnglish)
        }
    }

    var wallpaperColors: [Color] {
        switch self {
        case .macBookAir13: return [Color(red: 0.44, green: 0.16, blue: 0.92), Color(red: 0.95, green: 0.25, blue: 0.62)]
        case .macBookAirM2: return [Color(red: 1.0, green: 0.78, blue: 0.20), Color(red: 0.98, green: 0.42, blue: 0.12)]
        case .macBookPro14: return [Color(red: 0.10, green: 0.56, blue: 0.98), Color(red: 0.98, green: 0.52, blue: 0.22)]
        case .macBookPro16: return [Color(red: 0.08, green: 0.50, blue: 0.94), Color(red: 0.36, green: 0.80, blue: 0.98)]
        case .iMac24: return [Color(red: 0.16, green: 0.54, blue: 0.96), Color(red: 0.96, green: 0.45, blue: 0.26)]
        case .studioDisplay: return [Color(red: 0.52, green: 0.18, blue: 0.88), Color(red: 0.96, green: 0.32, blue: 0.64)]
        case .iPhonePro: return [Color(red: 0.06, green: 0.42, blue: 0.84), Color(red: 0.48, green: 0.86, blue: 0.88)]
        case .iPadPro: return [Color(red: 0.18, green: 0.24, blue: 0.86), Color(red: 0.72, green: 0.32, blue: 0.94)]
        case .macWindow: return [Color(red: 0.14, green: 0.20, blue: 0.34), Color(red: 0.24, green: 0.34, blue: 0.54)]
        case .none: return [Color(red: 0.08, green: 0.56, blue: 0.96), Color(red: 0.25, green: 0.22, blue: 0.85)]
        }
    }
}

enum WatermarkPosition: String, Codable, CaseIterable, Identifiable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
    case center
    case tiled

    var id: String { rawValue }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .topLeft: return L10n.t("左上角", "Top Left", isEnglish: isEnglish)
        case .topRight: return L10n.t("右上角", "Top Right", isEnglish: isEnglish)
        case .bottomLeft: return L10n.t("左下角", "Bottom Left", isEnglish: isEnglish)
        case .bottomRight: return L10n.t("右下角", "Bottom Right", isEnglish: isEnglish)
        case .center: return L10n.t("居中", "Center", isEnglish: isEnglish)
        case .tiled: return L10n.t("全图斜铺", "Diagonal Tiled", isEnglish: isEnglish)
        }
    }
}

struct WatermarkPreset: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var text: String
    var position: WatermarkPosition
    var opacity: Float
    var font_size: Float
    var color: FfiRgbaColor
    var angle: Float = -24.0

    static func builtInPresets() -> [WatermarkPreset] {
        [
            WatermarkPreset(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111101")!,
                name: "myShot 版权角标",
                text: "© myShot • {date}",
                position: .bottomRight,
                opacity: 0.55,
                font_size: 15,
                color: .white,
                angle: 0
            ),
            WatermarkPreset(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111102")!,
                name: "内部资料斜铺",
                text: "INTERNAL USE ONLY • {date}",
                position: .tiled,
                opacity: 0.22,
                font_size: 18,
                color: .white,
                angle: -26
            ),
            WatermarkPreset(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111103")!,
                name: "审阅草稿水印",
                text: "DRAFT • {datetime}",
                position: .center,
                opacity: 0.30,
                font_size: 28,
                color: .red,
                angle: -18
            )
        ]
    }
}

extension WatermarkPreset {
    /// The name as shown: that of a built-in preset, stored in Chinese, follows the app's language
    /// until the user renames it.
    func displayName(isEnglish: Bool) -> String {
        guard let builtIn = Self.builtInPresets().first(where: { $0.id == id }), builtIn.name == name else { return name }
        switch name {
        case "myShot 版权角标": return L10n.t("myShot 版权角标", "myShot Copyright Corner", isEnglish: isEnglish)
        case "内部资料斜铺": return L10n.t("内部资料斜铺", "Internal Use, Tiled", isEnglish: isEnglish)
        case "审阅草稿水印": return L10n.t("审阅草稿水印", "Draft for Review", isEnglish: isEnglish)
        default: return name
        }
    }
}

// In an extension so the struct keeps its memberwise initializer. Only the text is required: a
// preset with another field missing or unknown reads with a usual value there.
extension WatermarkPreset {
    private enum CodingKeys: String, CodingKey {
        case id, name, text, position, opacity, font_size, color, angle
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? text
        position = (try? c.decode(WatermarkPosition.self, forKey: .position)) ?? .bottomRight
        opacity = (try? c.decode(Float.self, forKey: .opacity)) ?? 0.5
        font_size = (try? c.decode(Float.self, forKey: .font_size)) ?? 15
        color = (try? c.decode(FfiRgbaColor.self, forKey: .color)) ?? .white
        angle = (try? c.decode(Float.self, forKey: .angle)) ?? -24
    }
}

struct AppConfigModel: Codable, Equatable {
    var save_dir: String
    var default_format: ImageFormatModel = .Png
    /// JPEG and WebP quality, 0.1–1.
    var lossy_quality: Double = 0.9
    var filename_template: String = FilenameTemplateFormatter.defaultTemplate
    var copy_to_clipboard_after_save: Bool = true
    /// Show a short on-screen confirmation after copy, save, pin, color pick and similar actions.
    var show_action_feedback: Bool = true
    /// Select the file in Finder after any save (capture, scrolling capture, frame, recording, pin).
    var reveal_after_save: Bool = false
    var capture_cursor: Bool = false
    var show_crosshair: Bool = true
    var show_magnifier: Bool = true
    /// Look for QR codes and barcodes in the selection and offer their content above it.
    var detect_barcodes: Bool = true
    /// How dark the capture overlay makes everything outside the selection (0.1–0.8).
    var overlay_dim_opacity: Double = 0.45
    /// Play the system screenshot sound when a capture is copied, saved, or pinned.
    var play_capture_sound: Bool = false
    /// Leave desktop icons out of captures (the wallpaper shows instead).
    var hide_desktop_icons: Bool = false
    /// Hide the menu bar icon; opening myShot again (Finder, Spotlight) shows Settings.
    var hide_menu_bar_icon: Bool = false
    var double_click_action: SelectionDoubleClickAction = .copy
    var add_shadow: Bool = true
    var shadow_size_px: UInt32 = 18
    var auto_round_corners: Bool = false
    var corner_radius_px: UInt32 = 18
    var beautify_enabled: Bool = false
    var beautify_preset: BeautifyPreset = .ocean
    var beautify_padding_px: UInt32 = 48
    var beautify_frame_style: DeviceFrameStyle = .macBookPro14
    var beautify_output_mode: BeautifyOutputMode = .both
    var watermark_enabled: Bool = false
    var watermark_text: String = "© myShot • {date}"
    var watermark_position: WatermarkPosition = .bottomRight
    var watermark_opacity: Float = 0.50
    var watermark_font_size: Float = 16.0
    var watermark_color: FfiRgbaColor = .white
    var watermark_angle: Float = -24.0
    var watermark_presets: [WatermarkPreset] = WatermarkPreset.builtInPresets()
    var history_enabled: Bool = true
    var history_max_items: Int = 200
    var record_format: RecordFormat = .mp4
    var record_fps: Int = 30
    var record_system_audio: Bool = true
    var record_microphone: Bool = false
    var record_mic_device_uid: String? = nil
    var record_camera_pip: Bool = false
    var record_input_highlights: Bool = false
    /// Show the pointer in recordings (screenshots use `capture_cursor`).
    var record_show_cursor: Bool = true
    var record_quality: RecordQuality = .high
    /// Record at the display's full Retina resolution; off records at 1 pixel per point.
    var record_retina: Bool = true
    /// Countdown before a recording starts, in seconds; 0 starts at once.
    var record_countdown_seconds: Int = 3
    /// GIFs wider than this are scaled down to it.
    var record_gif_max_width: Int = 960
    /// Folder for recordings; empty saves them with the captures (`save_dir`).
    var record_save_dir: String = ""
    /// After copying or saving, show the floating thumbnail (else a plain confirmation).
    var show_capture_thumbnail: Bool = true
    var thumbnail_corner: ThumbnailCorner = .bottomRight
    /// Seconds the thumbnail stays when the pointer is not over it.
    var thumbnail_duration_seconds: Int = 6
    var delay_seconds: UInt32 = 3
    var default_stroke_width: Float = 3.0
    /// Annotation defaults a capture starts with (see `AnnotationDefaults`).
    var default_annotation_color: FfiRgbaColor = .red
    var default_font_size: Float = 20
    var default_mosaic_mode: MosaicMode = .pixelate
    var default_mosaic_block_size: UInt32 = 10
    /// Start each capture with the style last used, also after a relaunch, instead of the defaults.
    var remember_annotation_style: Bool = true
    /// Annotation tools taken off the capture toolbar and the pin's bar (raw values, so a tool
    /// from a later version does not make the list unreadable). Their keys still work.
    var annotation_toolbar_hidden: [String] = AnnotationToolKind.hiddenByDefault.map(\.rawValue)
    /// Each tool's own default color and width; a tool not listed starts from the default color
    /// and width above.
    var annotation_tool_defaults: ToolStyleMemory = .builtInDefaults
    var floating_bar_appearance: FloatingBarAppearance = .dark
    var pin_default_opacity: Float = 1.0
    /// Double-clicking a pin closes it; off, only Esc and the menus do.
    var pin_double_click_closes: Bool = true
    var check_updates_automatically: Bool = false
    var skipped_update_version: String? = nil
    var language: AppLanguage = .system
    var hotkeys: HotkeyConfigModel = HotkeyConfigModel()
    /// The welcome window was closed. False only on a fresh install (see the decoder).
    var onboarding_completed: Bool = false

    init(save_dir: String) {
        self.save_dir = save_dir
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let def = AppConfigModel.defaultConfig()
        save_dir = (try? c.decode(String.self, forKey: .save_dir)) ?? def.save_dir
        default_format = (try? c.decode(ImageFormatModel.self, forKey: .default_format)) ?? def.default_format
        lossy_quality = (try? c.decode(Double.self, forKey: .lossy_quality)) ?? def.lossy_quality
        filename_template = (try? c.decode(String.self, forKey: .filename_template)) ?? def.filename_template
        copy_to_clipboard_after_save = (try? c.decode(Bool.self, forKey: .copy_to_clipboard_after_save)) ?? def.copy_to_clipboard_after_save
        show_action_feedback = (try? c.decode(Bool.self, forKey: .show_action_feedback)) ?? def.show_action_feedback
        reveal_after_save = (try? c.decode(Bool.self, forKey: .reveal_after_save)) ?? def.reveal_after_save
        capture_cursor = (try? c.decode(Bool.self, forKey: .capture_cursor)) ?? def.capture_cursor
        show_crosshair = (try? c.decode(Bool.self, forKey: .show_crosshair)) ?? def.show_crosshair
        show_magnifier = (try? c.decode(Bool.self, forKey: .show_magnifier)) ?? def.show_magnifier
        detect_barcodes = (try? c.decode(Bool.self, forKey: .detect_barcodes)) ?? def.detect_barcodes
        overlay_dim_opacity = (try? c.decode(Double.self, forKey: .overlay_dim_opacity)) ?? def.overlay_dim_opacity
        play_capture_sound = (try? c.decode(Bool.self, forKey: .play_capture_sound)) ?? def.play_capture_sound
        hide_desktop_icons = (try? c.decode(Bool.self, forKey: .hide_desktop_icons)) ?? def.hide_desktop_icons
        hide_menu_bar_icon = (try? c.decode(Bool.self, forKey: .hide_menu_bar_icon)) ?? def.hide_menu_bar_icon
        double_click_action = (try? c.decode(SelectionDoubleClickAction.self, forKey: .double_click_action)) ?? def.double_click_action
        add_shadow = (try? c.decode(Bool.self, forKey: .add_shadow)) ?? def.add_shadow
        shadow_size_px = (try? c.decode(UInt32.self, forKey: .shadow_size_px)) ?? def.shadow_size_px
        auto_round_corners = (try? c.decode(Bool.self, forKey: .auto_round_corners)) ?? def.auto_round_corners
        corner_radius_px = (try? c.decode(UInt32.self, forKey: .corner_radius_px)) ?? def.corner_radius_px
        beautify_enabled = (try? c.decode(Bool.self, forKey: .beautify_enabled)) ?? def.beautify_enabled
        beautify_preset = (try? c.decode(BeautifyPreset.self, forKey: .beautify_preset)) ?? def.beautify_preset
        beautify_padding_px = (try? c.decode(UInt32.self, forKey: .beautify_padding_px)) ?? def.beautify_padding_px
        beautify_frame_style = (try? c.decode(DeviceFrameStyle.self, forKey: .beautify_frame_style)) ?? def.beautify_frame_style
        beautify_output_mode = (try? c.decode(BeautifyOutputMode.self, forKey: .beautify_output_mode)) ?? def.beautify_output_mode
        watermark_enabled = (try? c.decode(Bool.self, forKey: .watermark_enabled)) ?? def.watermark_enabled
        watermark_text = (try? c.decode(String.self, forKey: .watermark_text)) ?? def.watermark_text
        watermark_position = (try? c.decode(WatermarkPosition.self, forKey: .watermark_position)) ?? def.watermark_position
        watermark_opacity = (try? c.decode(Float.self, forKey: .watermark_opacity)) ?? def.watermark_opacity
        watermark_font_size = (try? c.decode(Float.self, forKey: .watermark_font_size)) ?? def.watermark_font_size
        watermark_color = (try? c.decode(FfiRgbaColor.self, forKey: .watermark_color)) ?? def.watermark_color
        watermark_angle = (try? c.decode(Float.self, forKey: .watermark_angle)) ?? def.watermark_angle
        // One unreadable preset is left out; it does not take the others with it.
        if let saved = try? c.decode([LossyElement<WatermarkPreset>].self, forKey: .watermark_presets) {
            let readable = saved.compactMap(\.value)
            watermark_presets = readable.isEmpty && !saved.isEmpty ? def.watermark_presets : readable
        } else {
            watermark_presets = def.watermark_presets
        }
        history_enabled = (try? c.decode(Bool.self, forKey: .history_enabled)) ?? def.history_enabled
        history_max_items = (try? c.decode(Int.self, forKey: .history_max_items)) ?? def.history_max_items
        record_format = (try? c.decode(RecordFormat.self, forKey: .record_format)) ?? def.record_format
        record_fps = (try? c.decode(Int.self, forKey: .record_fps)) ?? def.record_fps
        record_system_audio = (try? c.decode(Bool.self, forKey: .record_system_audio)) ?? def.record_system_audio
        record_microphone = (try? c.decode(Bool.self, forKey: .record_microphone)) ?? def.record_microphone
        record_mic_device_uid = (try? c.decodeIfPresent(String.self, forKey: .record_mic_device_uid)) ?? def.record_mic_device_uid
        record_camera_pip = (try? c.decode(Bool.self, forKey: .record_camera_pip)) ?? def.record_camera_pip
        record_input_highlights = (try? c.decode(Bool.self, forKey: .record_input_highlights)) ?? def.record_input_highlights
        record_show_cursor = (try? c.decode(Bool.self, forKey: .record_show_cursor)) ?? def.record_show_cursor
        record_quality = (try? c.decode(RecordQuality.self, forKey: .record_quality)) ?? def.record_quality
        record_retina = (try? c.decode(Bool.self, forKey: .record_retina)) ?? def.record_retina
        record_countdown_seconds = (try? c.decode(Int.self, forKey: .record_countdown_seconds)) ?? def.record_countdown_seconds
        record_gif_max_width = (try? c.decode(Int.self, forKey: .record_gif_max_width)) ?? def.record_gif_max_width
        record_save_dir = (try? c.decode(String.self, forKey: .record_save_dir)) ?? def.record_save_dir
        show_capture_thumbnail = (try? c.decode(Bool.self, forKey: .show_capture_thumbnail)) ?? def.show_capture_thumbnail
        thumbnail_corner = (try? c.decode(ThumbnailCorner.self, forKey: .thumbnail_corner)) ?? def.thumbnail_corner
        thumbnail_duration_seconds = (try? c.decode(Int.self, forKey: .thumbnail_duration_seconds)) ?? def.thumbnail_duration_seconds
        delay_seconds = (try? c.decode(UInt32.self, forKey: .delay_seconds)) ?? def.delay_seconds
        default_stroke_width = (try? c.decode(Float.self, forKey: .default_stroke_width)) ?? def.default_stroke_width
        default_annotation_color = (try? c.decode(FfiRgbaColor.self, forKey: .default_annotation_color)) ?? def.default_annotation_color
        default_font_size = (try? c.decode(Float.self, forKey: .default_font_size)) ?? def.default_font_size
        default_mosaic_mode = (try? c.decode(MosaicMode.self, forKey: .default_mosaic_mode)) ?? def.default_mosaic_mode
        default_mosaic_block_size = (try? c.decode(UInt32.self, forKey: .default_mosaic_block_size)) ?? def.default_mosaic_block_size
        remember_annotation_style = (try? c.decode(Bool.self, forKey: .remember_annotation_style)) ?? def.remember_annotation_style
        annotation_toolbar_hidden = (try? c.decode([String].self, forKey: .annotation_toolbar_hidden)) ?? def.annotation_toolbar_hidden
        annotation_tool_defaults = (try? c.decode(ToolStyleMemory.self, forKey: .annotation_tool_defaults)) ?? def.annotation_tool_defaults
        floating_bar_appearance = (try? c.decode(FloatingBarAppearance.self, forKey: .floating_bar_appearance)) ?? def.floating_bar_appearance
        pin_default_opacity = (try? c.decode(Float.self, forKey: .pin_default_opacity)) ?? def.pin_default_opacity
        pin_double_click_closes = (try? c.decode(Bool.self, forKey: .pin_double_click_closes)) ?? def.pin_double_click_closes
        check_updates_automatically = (try? c.decode(Bool.self, forKey: .check_updates_automatically)) ?? def.check_updates_automatically
        skipped_update_version = (try? c.decodeIfPresent(String.self, forKey: .skipped_update_version)) ?? def.skipped_update_version
        language = (try? c.decode(AppLanguage.self, forKey: .language)) ?? def.language
        // A settings file without hotkeys comes from an earlier myShot too (see `earlierDefaults`).
        hotkeys = (try? c.decode(HotkeyConfigModel.self, forKey: .hotkeys)) ?? HotkeyConfigModel.earlierDefaults
        // A saved config without this key comes from a version before the welcome window: that
        // user already knows myShot, so it is not shown to them. A fresh install has no file at all.
        onboarding_completed = (try? c.decode(Bool.self, forKey: .onboarding_completed)) ?? true
    }

    /// The annotation tools off the toolbars. Select is always on them.
    var hiddenAnnotationTools: Set<AnnotationToolKind> {
        get { Set(annotation_toolbar_hidden.compactMap(AnnotationToolKind.init(rawValue:))).subtracting([.select]) }
        set {
            // Kept in toolbar order, so the settings file reads the same however it was changed.
            let known = AnnotationToolKind.customizable.filter { newValue.contains($0) }.map(\.rawValue)
            let unknown = annotation_toolbar_hidden.filter { AnnotationToolKind(rawValue: $0) == nil }
            annotation_toolbar_hidden = known + unknown
        }
    }

    /// The folder recordings are saved to.
    var effectiveRecordSaveDir: String {
        let custom = record_save_dir.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? save_dir : custom
    }

    static func defaultConfig() -> AppConfigModel {
        AppConfigModel(save_dir: AppDistribution.defaultSaveDirectoryPath())
    }
}

final class AppConfigStore: ObservableObject {
    @Published var config: AppConfigModel {
        didSet {
            L10n.sync(language: config.language)
            if oldValue.hide_menu_bar_icon != config.hide_menu_bar_icon {
                onMenuBarIconVisibilityChanged?()
            }
            guard !isLoading else { return }
            scheduleSave()
            if oldValue.language != config.language {
                onLanguageChanged?()
            }
            if oldValue.hotkeys != config.hotkeys {
                onHotkeysChanged?()
            }
        }
    }
    /// A Preferences page to show, set by `myshot://preferences?tab=…`; Preferences clears it.
    @Published var requestedPreferencesCategory: PrefCategory?
    @Published var hasScreenPermission: Bool = false
    /// Hotkeys the system refused to register (taken by another app, or shared by two actions).
    @Published var failedHotkeys: Set<HotkeyAction> = []

    var onLanguageChanged: (() -> Void)?
    /// The menu bar icon was hidden or shown (in Settings, by an import, or by restoring defaults).
    var onMenuBarIconVisibilityChanged: (() -> Void)?
    /// Hotkeys were edited; they take effect at once, without relaunching.
    var onHotkeysChanged: (() -> Void)?
    /// Preferences started (true) or finished (false) recording a hotkey; global hotkeys are
    /// released meanwhile so the combination being recorded does not trigger its action.
    var onHotkeyRecordingChanged: ((Bool) -> Void)?
    /// Called on the main queue when the config file cannot be read or written, with a message for the user.
    var onProblem: ((String) -> Void)? {
        didSet {
            if let problem = unreportedProblem, let onProblem {
                unreportedProblem = nil
                onProblem(problem)
            }
        }
    }
    /// A problem found before `onProblem` was set (for example a damaged config at launch).
    private var unreportedProblem: String?
    /// Save queue only: whether the last write failed, so a failing disk is reported once, not on every change.
    private var writeFailing = false
    /// Save queue only (after `init`): the settings file could be neither read nor moved aside, so
    /// it still holds the user's settings and must not be overwritten.
    private var hasUnkeptFile = false

    var isEnglish: Bool {
        config.language.resolvedIsEnglish
    }

    private var isLoading = false

    /// Config writes are encoded and written off the main thread, coalesced so that dragging a slider
    /// (which mutates `config` on every tick) results in one write after the changes settle.
    private let saveQueue = DispatchQueue(label: "io.myshot.config.save", qos: .utility)
    private var pendingSave: DispatchWorkItem?
    private static let saveDebounce: DispatchTimeInterval = .milliseconds(400)

    init() {
        let (loaded, problem, isKept) = AppConfigStore.load(from: AppConfigStore.configURL)
        L10n.sync(language: loaded.language)
        self.config = loaded
        self.unreportedProblem = problem
        self.hasUnkeptFile = !isKept
        self.hasScreenPermission = CGPreflightScreenCaptureAccess()
    }

    private static var configURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base
            .appendingPathComponent("io.myshot.myShot", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    /// Reads the config at `url`. A missing file means defaults and no problem. A file that cannot
    /// be read or is not valid JSON is moved aside (so the next save does not overwrite the user's settings) and the
    /// returned problem says where it went; `isKept` is false when it could not be moved and is
    /// still in its place. Unknown or invalid single fields fall back to their
    /// defaults inside the decoder and are not a problem.
    static func load(from url: URL) -> (config: AppConfigModel, problem: String?, isKept: Bool) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return (AppConfigModel.defaultConfig(), nil, true)
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            NSLog("[myShot] Config could not be read: \(error)")
            if let backupURL = DamagedFile.moveAside(url) {
                return (AppConfigModel.defaultConfig(), L10n.t(
                    "无法读取设置文件，已保留为 \(backupURL.lastPathComponent)，现在使用默认设置",
                    "Could not read the settings file. It was kept as \(backupURL.lastPathComponent) and defaults are in use"
                ), true)
            }
            return (AppConfigModel.defaultConfig(), L10n.t(
                "无法读取设置文件，本次使用默认设置",
                "Could not read the settings file — using default settings for now"
            ), false)
        }
        do {
            return (try JSONDecoder().decode(AppConfigModel.self, from: data), nil, true)
        } catch {
            NSLog("[myShot] Config could not be decoded: \(error)")
            if let backupURL = DamagedFile.moveAside(url) {
                return (AppConfigModel.defaultConfig(), L10n.t(
                    "设置文件已损坏，已备份为 \(backupURL.lastPathComponent) 并恢复默认设置",
                    "The settings file was damaged. It was kept as \(backupURL.lastPathComponent) and defaults are in use"
                ), true)
            }
            return (AppConfigModel.defaultConfig(), L10n.t(
                "设置文件已损坏，本次使用默认设置",
                "The settings file is damaged — using default settings for now"
            ), false)
        }
    }

    /// Schedules a debounced background write of the current config.
    func scheduleSave() {
        pendingSave?.cancel()
        let snapshot = config
        let work = DispatchWorkItem { [weak self] in
            self?.write(snapshot)
        }
        pendingSave = work
        saveQueue.asyncAfter(deadline: .now() + Self.saveDebounce, execute: work)
    }

    /// Writes the current config now and waits for it, e.g. before the app quits.
    /// The save queue is serial, so this write always lands after any in-flight debounced one.
    func saveToDisk() {
        pendingSave?.cancel()
        pendingSave = nil
        let snapshot = config
        saveQueue.sync {
            write(snapshot)
        }
    }

    /// Writes only if a debounced save is still waiting; used on quit so an instance with no
    /// unsaved changes never overwrites the file with the copy it loaded at launch.
    func flushPendingSave() {
        guard pendingSave != nil else { return }
        saveToDisk()
    }

    /// Replaces the in-memory config with what is on disk, without writing it back.
    func reloadFromDisk() {
        pendingSave?.cancel()
        pendingSave = nil
        isLoading = true
        let (loaded, problem, isKept) = AppConfigStore.load(from: AppConfigStore.configURL)
        saveQueue.async { [weak self] in self?.hasUnkeptFile = !isKept }
        config = loaded
        isLoading = false
        if let problem {
            reportProblem(problem)
        }
    }

    /// Save queue only.
    private func write(_ config: AppConfigModel) {
        do {
            if hasUnkeptFile {
                try DamagedFile.keepBeforeSaving(AppConfigStore.configURL)
                hasUnkeptFile = false
            }
            try AppConfigStore.write(config, to: AppConfigStore.configURL)
            writeFailing = false
        } catch {
            NSLog("[myShot] Failed to save the config: \(error)")
            guard !writeFailing else { return }
            writeFailing = true
            DispatchQueue.main.async { [weak self] in
                self?.reportProblem(L10n.t(
                    "无法保存设置，请检查磁盘空间和文件夹权限",
                    "Could not save settings — check free disk space and folder permissions"
                ))
            }
        }
    }

    static func write(_ config: AppConfigModel, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: url, options: .atomic)
    }

    /// Main queue only.
    private func reportProblem(_ message: String) {
        if let onProblem {
            onProblem(message)
        } else {
            unreportedProblem = message
        }
    }

    /// Puts every setting back to its default. Returns the settings it replaced, so the change can
    /// be undone with `restoreSettings(_:)`; they are also kept in `backupFileURL`.
    @discardableResult
    func resetDefaults() -> AppConfigModel {
        var defaults = AppConfigModel.defaultConfig()
        // Restoring settings is not a reason to show the welcome window again.
        defaults.onboarding_completed = config.onboarding_completed
        return replaceConfig(with: defaults)
    }

    /// Writes the current settings to `url`, for moving them to another Mac.
    func exportSettings(to url: URL) throws {
        try AppConfigStore.write(config, to: url)
    }

    /// Replaces the settings with those in the file at `url`. Fields the file lacks keep their
    /// defaults; a save folder that does not exist on this Mac keeps the current one. Returns the
    /// settings it replaced, so the import can be undone with `restoreSettings(_:)`; they are also
    /// kept in `backupFileURL`.
    @discardableResult
    func importSettings(from url: URL) throws -> AppConfigModel {
        let data = try Data(contentsOf: url)
        var imported = try AppConfigStore.settingsForImport(from: data)
        imported.onboarding_completed = config.onboarding_completed
        var isDirectory: ObjCBool = false
        if !FileManager.default.fileExists(atPath: imported.save_dir, isDirectory: &isDirectory) || !isDirectory.boolValue {
            imported.save_dir = config.save_dir
        }
        if !imported.record_save_dir.isEmpty,
           !FileManager.default.fileExists(atPath: imported.record_save_dir) {
            imported.record_save_dir = ""
        }
        return replaceConfig(with: imported)
    }

    /// Puts back settings that an import or a reset replaced.
    func restoreSettings(_ previous: AppConfigModel) {
        var restored = previous
        // Undoing is not a reason to show the welcome window again either.
        restored.onboarding_completed = config.onboarding_completed
        // The backup still holds `previous`; keep it rather than overwrite it with what is undone.
        replaceConfig(with: restored, backingUp: false)
    }

    /// Why a file can't be imported as settings.
    enum ImportError: Error, Equatable {
        /// Not JSON, or JSON without the fields every myShot settings file has.
        case notSettingsFile
    }

    /// The settings in an exported file, or `ImportError.notSettingsFile`.
    static func settingsForImport(from data: Data) throws -> AppConfigModel {
        // Any JSON object decodes (missing fields take defaults), so a file that is not a
        // myShot settings file would silently reset everything; it is refused instead.
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["hotkeys"] != nil || object["save_dir"] != nil,
              let settings = try? JSONDecoder().decode(AppConfigModel.self, from: data) else {
            throw ImportError.notSettingsFile
        }
        return settings
    }

    /// Where the settings an import or a reset replaced are kept, next to the settings file, in case
    /// the change is regretted after its Undo is gone. Each import or reset overwrites it.
    static var backupFileURL: URL {
        configURL.deletingLastPathComponent().appendingPathComponent("config.backup.json")
    }

    /// Swaps in `newConfig` all at once, saving the old one to `backupFileURL` first unless told
    /// not to, and returns the old one.
    @discardableResult
    private func replaceConfig(with newConfig: AppConfigModel, backingUp: Bool = true) -> AppConfigModel {
        let previous = config
        if backingUp {
            do {
                try AppConfigStore.write(previous, to: AppConfigStore.backupFileURL)
            } catch {
                // The in-app Undo still works; only the copy on disk is missing.
                NSLog("[myShot] Could not back up the settings: \(error)")
            }
        }
        let languageChanged = newConfig.language != previous.language
        isLoading = true
        config = newConfig
        L10n.sync(language: config.language)
        isLoading = false
        scheduleSave()
        if languageChanged {
            onLanguageChanged?()
        }
        onHotkeysChanged?()
        return previous
    }

    /// The file the settings live in, for showing it in Finder.
    static var settingsFileURL: URL { configURL }

    func refreshPermission() {
        hasScreenPermission = CGPreflightScreenCaptureAccess()
    }
}
