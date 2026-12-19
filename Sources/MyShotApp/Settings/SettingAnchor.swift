import SwiftUI

/// One setting (a row or a small group of rows) on a Settings page, so a search or a link from
/// another page can scroll to it and mark it, instead of only opening the page.
enum SettingAnchor: String, CaseIterable, Hashable {
    // Hotkeys
    case globalHotkeys, fixedKeys
    // Capture
    case crosshair, magnifier, doubleClick, delay, barcodes, dim, captureCursor, desktopIcons, captureSound
    // Annotate
    case annotationColor, strokeWidth, textSize, redaction, toolDefaults, rememberStyle, annotationTools, barAppearance
    // Output
    case saveLocation, recordSaveLocation, imageFormat, quality, fileName, afterSaving, whenDone, history
    // Beautify
    case corners, shadow, deviceFrame, backdrop, watermark
    // Pin
    case pinOpacity, pinDoubleClick
    // Recording
    case recordFormat, frameRate, recordAudio, camera, inputHighlights, recordCursor
    case videoQuality, resolution, gifWidth, countdown
    // General
    case login, menuBarIcon, welcome, language, permissions, updates, privacy
    // Advanced
    case automation, settingsFile, restoreDefaults

    var category: PrefCategory {
        switch self {
        case .globalHotkeys, .fixedKeys:
            return .hotkeys
        case .crosshair, .magnifier, .doubleClick, .delay, .barcodes, .dim, .captureCursor, .desktopIcons, .captureSound:
            return .capture
        case .annotationColor, .strokeWidth, .textSize, .redaction, .toolDefaults, .rememberStyle, .annotationTools, .barAppearance:
            return .annotation
        case .saveLocation, .recordSaveLocation, .imageFormat, .quality, .fileName, .afterSaving, .whenDone, .history:
            return .output
        case .corners, .shadow, .deviceFrame, .backdrop, .watermark:
            return .beautify
        case .pinOpacity, .pinDoubleClick:
            return .pin
        case .recordFormat, .frameRate, .recordAudio, .camera, .inputHighlights, .recordCursor,
             .videoQuality, .resolution, .gifWidth, .countdown:
            return .record
        case .login, .menuBarIcon, .welcome, .language, .permissions, .updates, .privacy:
            return .general
        case .automation, .settingsFile, .restoreDefaults:
            return .advanced
        }
    }

    /// Words a person might type for this setting, in Chinese and English, matched whatever the
    /// interface language.
    private var keywords: (zh: String, en: String) {
        switch self {
        case .globalHotkeys:
            return ("全局快捷键 快捷键 热键 全屏 延时 识别文字 录屏 长截图 加壳 历史",
                    "global hotkeys hotkey shortcut full screen delayed ocr text record scrolling frame history")
        case .fixedKeys:
            return ("截图时的按键 贴图 取色 颜色 多窗口 缩放 对比 网格",
                    "keys while capturing pins color picker hex rgb multi-window zoom compare grid")
        case .crosshair: return ("十字线", "crosshair")
        case .magnifier: return ("放大镜", "magnifier loupe")
        case .doubleClick: return ("选区内双击 双击", "double-click selection")
        case .delay: return ("延时截图 延时 等待 计时", "delayed capture delay wait timer")
        case .barcodes: return ("二维码 条形码 扫码 识别", "qr code barcode scan detect")
        case .dim: return ("选区外变暗 变暗 遮罩 暗度", "dim outside selection overlay darken")
        case .captureCursor: return ("截取鼠标光标 光标 鼠标", "capture mouse cursor pointer")
        case .desktopIcons: return ("隐藏桌面图标 桌面图标 壁纸", "hide desktop icons wallpaper")
        case .captureSound: return ("播放截图声音 声音 快门", "play capture sound shutter")
        case .annotationColor: return ("标注颜色 颜色", "annotation color colour")
        case .strokeWidth: return ("线宽 粗细", "stroke width thickness")
        case .textSize: return ("文字字号 字号 文字", "text size font")
        case .redaction: return ("打码方式 打码强度 打码 马赛克 毛玻璃", "redaction style strength mosaic pixelate frosted blur")
        case .toolDefaults: return ("各工具默认 每个工具 工具颜色 高亮颜色 箭头颜色", "per-tool defaults each tool color highlight arrow")
        case .rememberStyle: return ("记住上次使用的样式 记住 样式", "remember the last style")
        case .annotationTools:
            return ("工具栏上的工具 工具栏 工具 隐藏 直线 标尺 测距 聚光灯 表情 贴纸",
                    "toolbar tools hide line ruler measure spotlight stamp emoji sticker")
        case .barAppearance:
            return ("工具栏外观 外观 深色 浅色 跟随系统", "toolbar appearance dark light match system")
        case .saveLocation: return ("保存位置 文件夹 目录", "save location folder")
        case .recordSaveLocation: return ("录屏保存位置 录屏 文件夹", "save recordings to folder recording")
        case .imageFormat: return ("图片格式 格式", "image format png jpeg jpg webp")
        case .quality: return ("图片质量 质量 压缩", "quality compression jpeg webp")
        case .fileName: return ("文件名 模板 命名", "file name template naming")
        case .afterSaving: return ("保存后 同时复制 访达", "after saving copy show in finder")
        case .whenDone: return ("完成后显示 缩略图 提示 位置 停留", "when done thumbnail confirmation position corner")
        case .history: return ("截图历史 历史 保留 空间", "history keep space")
        case .corners: return ("圆角 半径", "rounded corners radius")
        case .shadow: return ("阴影", "shadow")
        case .deviceFrame: return ("外壳 设备 边框 剪贴板", "frame device mockup bezel macbook imac iphone ipad clipboard")
        case .backdrop: return ("背景 渐变 透明 边距", "backdrop background gradient transparent padding")
        case .watermark: return ("水印 预设", "watermark preset")
        case .pinOpacity: return ("贴图不透明度 不透明度 透明度", "pin opacity transparency")
        case .pinDoubleClick: return ("双击关闭贴图 双击 关闭", "double-click closes a pin close")
        case .recordFormat: return ("录屏格式 格式", "recording format gif mp4 mov")
        case .frameRate: return ("帧率", "frame rate fps")
        case .recordAudio: return ("录制系统声音 录制麦克风 声音 音频 麦克风", "record system audio microphone sound")
        case .camera: return ("摄像头画中画 摄像头 画中画", "camera picture-in-picture pip")
        case .inputHighlights:
            if AppDistribution.supportsGlobalKeystrokeMonitoring {
                return ("显示按键与点击 按键 点击", "show keystrokes and clicks")
            }
            return ("显示点击波纹 点击", "show click highlights clicks")
        case .recordCursor: return ("录制鼠标光标 光标 鼠标", "record mouse cursor pointer")
        case .videoQuality: return ("视频画质 画质", "video quality")
        case .resolution: return ("分辨率", "resolution retina")
        case .gifWidth: return ("gif 最大宽度 宽度", "gif maximum width")
        case .countdown: return ("开始前倒计时 倒计时", "countdown")
        case .login: return ("登录时启动 登录 启动 开机", "open at login startup")
        case .menuBarIcon: return ("隐藏菜单栏图标 菜单栏 图标", "hide menu bar icon")
        case .welcome: return ("欢迎窗口 欢迎 入门", "welcome window")
        case .language: return ("语言 中文 英文 繁体", "language english chinese")
        case .permissions:
            if AppDistribution.supportsAutoScrollCapture && AppDistribution.supportsGlobalKeystrokeMonitoring {
                return ("权限 屏幕录制 辅助功能 输入监控 麦克风 摄像头",
                        "permissions screen recording accessibility input monitoring microphone camera")
            }
            return ("权限 屏幕录制 麦克风 摄像头",
                    "permissions screen recording microphone camera")
        case .updates:
            return AppDistribution.supportsInAppUpdateChecks
                ? ("检查更新 更新 版本", "check for updates version")
                : ("", "")
        case .privacy: return ("隐私 数据 遥测", "privacy data telemetry")
        case .automation: return ("自动化 快捷指令", "automation url scheme shortcuts raycast")
        case .settingsFile: return ("设置文件 配置 导入 导出", "settings file configuration config import export")
        case .restoreDefaults: return ("恢复默认设置 恢复默认 重置", "restore defaults reset")
        }
    }

    /// Whether every word of the query is found in this setting's words.
    func matches(search query: String) -> Bool {
        if self == .updates && !AppDistribution.supportsInAppUpdateChecks {
            return false
        }
        let words = Self.searchWords(query)
        guard !words.isEmpty else { return false }
        let names = self.keywords
        let haystack = [names.en, names.zh, L10n.t(names.zh, names.en, isEnglish: false)]
            .joined(separator: " ").lowercased()
        return words.allSatisfy { haystack.contains($0) }
    }

    /// The settings a search points at. A single Latin letter is too vague to mark anything.
    static func matching(_ query: String) -> Set<SettingAnchor> {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 || trimmed.unicodeScalars.contains(where: { !$0.isASCII }) else { return [] }
        return Set(allCases.filter { $0.matches(search: trimmed) })
    }

    /// The first setting on `category`, in page order, that the search points at.
    static func firstMatch(_ query: String, in category: PrefCategory) -> SettingAnchor? {
        let found = matching(query)
        return allCases.first { $0.category == category && found.contains($0) }
    }

    private static func searchWords(_ query: String) -> [String] {
        query.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }
}

/// Asks the Settings page to scroll to a setting. The token makes asking twice for the same
/// setting scroll again.
struct SettingScrollRequest: Equatable {
    let anchor: SettingAnchor
    let token = UUID()
}

extension View {
    /// Marks this row as `anchor`: a scroll target, tinted while it is in `highlighted`.
    func settingAnchor(_ anchor: SettingAnchor, highlighted: Set<SettingAnchor>) -> some View {
        modifier(SettingAnchorHighlight(anchor: anchor, isHighlighted: highlighted.contains(anchor)))
    }
}

private struct SettingAnchorHighlight: ViewModifier {
    let anchor: SettingAnchor
    let isHighlighted: Bool

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(isHighlighted ? 0.16 : 0))
                    .padding(.horizontal, -6)
                    .padding(.vertical, -3)
                    .animation(.easeOut(duration: 0.2), value: isHighlighted)
            )
            .id(anchor)
    }
}
