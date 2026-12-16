import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en

    enum Resolved: Equatable {
        case simplifiedChinese
        case traditionalChinese
        case english
    }

    var id: String { rawValue }

    var resolved: Resolved {
        switch self {
        case .en: return .english
        case .zhHans: return .simplifiedChinese
        case .zhHant: return .traditionalChinese
        case .system: return Self.resolve(preferredLanguage: Locale.preferredLanguages.first ?? "en")
        }
    }

    var resolvedIsEnglish: Bool { resolved == .english }

    /// Maps a BCP-47 identifier such as "zh-Hant-TW", "zh-HK" or "zh-Hans-CN" to a UI language.
    static func resolve(preferredLanguage: String) -> Resolved {
        let parts = preferredLanguage.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).map(String.init)
        guard parts.first == "zh" else { return .english }
        if parts.contains("hant") { return .traditionalChinese }
        if parts.contains("hans") { return .simplifiedChinese }
        if parts.contains(where: { ["tw", "hk", "mo"].contains($0) }) { return .traditionalChinese }
        return .simplifiedChinese
    }

    /// Language names are shown in their own script, except "Follow System".
    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .system:
            return L10n.t("跟随系统", "Follow System", isEnglish: isEnglish)
        case .zhHans:
            return "简体中文"
        case .zhHant:
            return "繁體中文"
        case .en:
            return "English"
        }
    }
}

/// Lightweight, zero-dependency localization helper for myShot.
/// Strings are written in Simplified Chinese and English; Traditional Chinese is derived
/// from the Simplified text by `ChineseConverter`.
enum L10n {
    private(set) static var language: AppLanguage.Resolved = AppLanguage.system.resolved

    static var isEnglish: Bool { language == .english }
    static var isTraditionalChinese: Bool { language == .traditionalChinese }

    static func sync(language: AppLanguage) {
        self.language = language.resolved
    }

    static func t(_ zh: String, _ en: String) -> String {
        t(zh, en, isEnglish: isEnglish)
    }

    static func t(_ zh: String, _ en: String, isEnglish: Bool) -> String {
        if isEnglish { return en }
        return isTraditionalChinese ? ChineseConverter.toTraditional(zh) : zh
    }
}

/// Converts Simplified Chinese UI text to Traditional Chinese (Taiwan wording).
/// Common UI terms are replaced as whole phrases first; the remaining characters go through
/// the system's ICU "Hans-Hant" transform.
enum ChineseConverter {
    /// Simplified phrase → Taiwan Traditional phrase. Longer phrases are applied first.
    static let phrases: [(String, String)] = [
        ("给剪贴板图片加壳", "給剪貼簿圖片加外框"),
        ("数据文件夹", "資料所在的資料夾"),
        ("点击应用", "按一下套用"),
        ("应用预设", "套用預設"),
        ("已应用", "已套用"),
        ("剪贴板", "剪貼簿"),
        ("菜单栏", "選單列"),
        ("文件夹", "資料夾"),
        ("文件名", "檔名"),
        ("快捷键", "快速鍵"),
        ("摄像头", "攝影機"),
        ("画中画", "子母畫面"),
        ("二维码", "QR Code"),
        ("条形码", "條碼"),
        ("时间戳", "時間戳記"),
        ("条记录", "筆記錄"),
        ("带壳截图", "外框截圖"),
        ("带壳", "外框"),
        ("加壳", "加外框"),
        ("外壳", "外框"),
        ("全屏", "全螢幕"),
        ("屏幕", "螢幕"),
        ("录屏", "錄影"),
        ("录制", "錄製"),
        ("文件", "檔案"),
        ("保存", "儲存"),
        ("设置", "設定"),
        ("默认", "預設"),
        ("菜单", "選單"),
        ("鼠标", "滑鼠"),
        ("光标", "游標"),
        ("窗口", "視窗"),
        ("视频", "影片"),
        ("信息", "資訊"),
        ("网络", "網路"),
        ("程序", "程式"),
        ("软件", "軟體"),
        ("界面", "介面"),
        ("支持", "支援"),
        ("搜索", "搜尋"),
        ("识别", "辨識"),
        ("字符", "字元"),
        ("字号", "字體大小"),
        ("字体", "字型"),
        ("选区", "選取範圍"),
        ("标注", "標註"),
        ("渐变", "漸層"),
        ("模板", "範本"),
        ("色值", "色碼"),
        ("链接", "連結"),
        ("账号", "帳號"),
        ("访达", "Finder"),
        ("拖拽", "拖曳"),
        ("滚动", "捲動"),
        ("双击", "按兩下"),
        ("点击", "按一下"),
        ("撤销", "還原"),
        ("退出", "結束"),
        ("运行", "執行"),
        ("实时", "即時"),
        ("复制", "複製"),
        ("恢复", "恢復"),
        ("这里", "這裡"),
        ("数据", "資料"),
        ("回车确认", "按 Return 確認"),
        ("高亮提示", "醒目提示"),
        ("快捷指令", "捷徑"),
        ("辅助功能", "輔助使用"),
        ("登录项", "登入項目"),
        ("缩略图", "縮圖"),
        ("分辨率", "解析度"),
        ("源代码", "原始碼"),
        ("自定义", "自訂"),
        ("高亮", "螢光筆"),
        ("登录", "登入"),
        ("帧率", "影格速率"),
        ("质量", "品質"),
        ("水印", "浮水印"),
        ("壁纸", "桌布"),
        ("音频", "音訊"),
        ("反馈", "回報"),
        ("代码", "程式碼"),
        ("图标", "圖示"),
        ("导出", "匯出"),
        ("导入", "匯入"),
        ("粘贴", "貼上"),
        ("剪切", "剪下"),
        ("高级", "進階"),
        ("拖动", "拖曳"),
        ("配置", "設定"),
        ("仓库", "儲存庫"),
        ("通过", "透過"),
        ("访问", "取用"),
        ("当前", "目前"),
        ("设备", "裝置"),
        ("打码", "遮蔽"),
        ("查找", "尋找"),
        ("许可", "授權"),
        ("录屏与系统录音", "螢幕與系統錄音"),
        ("隐私与安全性", "隱私權與安全性"),
        ("身份证号", "身分證字號"),
        ("银行卡号", "卡號"),
        ("聚焦搜索", "Spotlight"),
        ("点击穿透", "點按穿透"),
        ("鼠标点击", "滑鼠點按"),
        ("程序坞", "Dock"),
        ("废纸篓", "垃圾桶"),
        ("手机号", "手機號碼"),
        ("关键词", "關鍵字"),
        ("最小化", "縮到最小"),
        ("磁盘", "磁碟"),
        ("单击", "按一下"),
        ("邮箱", "電子郵件"),
        ("密钥", "金鑰"),
        ("凭据", "憑證"),
        ("智能", "智慧"),
        ("联网", "連網"),
        ("剪辑", "修剪"),
        ("响应", "回應"),
    ].sorted { $0.0.count > $1.0.count }

    private static let lock = NSLock()
    private static var cache: [String: String] = [:]

    static func toTraditional(_ text: String) -> String {
        lock.lock()
        if let cached = cache[text] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        var result = text
        for (simplified, traditional) in phrases where result.contains(simplified) {
            result = result.replacingOccurrences(of: simplified, with: traditional)
        }
        result = result.applyingTransform(StringTransform(rawValue: "Hans-Hant"), reverse: false) ?? result

        lock.lock()
        if cache.count > 4000 { cache.removeAll(keepingCapacity: true) }
        cache[text] = result
        lock.unlock()
        return result
    }
}
