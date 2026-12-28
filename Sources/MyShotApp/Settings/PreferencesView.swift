import AppKit
import ApplicationServices
import AVFoundation
import Combine
import SwiftUI
import UniformTypeIdentifiers

/// Settings pages, in sidebar order: General first as in macOS, then the hotkeys and the pages
/// that follow a capture from start to finish, then recording, and the rarely needed pages last.
enum PrefCategory: String, CaseIterable, Identifiable {
    case general
    case hotkeys
    case capture
    case annotation
    case output
    case beautify
    case pin
    case record
    case advanced
    case about

    var id: String { rawValue }

    private static let lastViewedKey = "preferencesLastCategory"

    /// The Preferences page last looked at, so the window reopens where the user left it.
    static var lastViewed: PrefCategory {
        get { UserDefaults.standard.string(forKey: lastViewedKey).flatMap(PrefCategory.init(rawValue:)) ?? .general }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: lastViewedKey) }
    }

    /// The page named by `myshot://preferences?tab=…`: a case name or a common alias, any case.
    static func fromAutomationTab(_ raw: String) -> PrefCategory? {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
        if let match = allCases.first(where: { $0.rawValue.lowercased() == key }) {
            return match
        }
        switch key {
        // Quick Start became the welcome window, shown from General.
        case "start", "help", "quickstart", "welcome": return .general
        case "hotkey", "shortcuts", "keys": return .hotkeys
        case "selection", "cursor", "dim", "delay", "delayed", "timer": return .capture
        case "colorpicker", "color": return .hotkeys
        case "save", "saving", "export", "format", "filename", "thumbnail", "aftersaving", "history": return .output
        case "recording", "video": return .record
        case "frames", "frame", "mockup", "shadow", "corners", "watermark": return .beautify
        case "annotate", "annotations": return .annotation
        case "pins": return .pin
        case "privacy", "language", "permissions", "updates", "menubar", "startup", "login": return .general
        case "automation", "url", "urlscheme", "raycast", "configuration", "config", "settingsfile", "import", "reset":
            return .advanced
        default: return nil
        }
    }

    func title(isEnglish: Bool) -> String {
        switch self {
        case .hotkeys: return L10n.t("快捷键", "Hotkeys", isEnglish: isEnglish)
        case .capture: return L10n.t("截图", "Capture", isEnglish: isEnglish)
        case .output: return L10n.t("输出", "Output", isEnglish: isEnglish)
        case .record: return L10n.t("录屏", "Recording", isEnglish: isEnglish)
        case .beautify: return L10n.t("美化", "Beautify", isEnglish: isEnglish)
        case .annotation: return L10n.t("标注", "Annotate", isEnglish: isEnglish)
        case .pin: return L10n.t("贴图", "Pin", isEnglish: isEnglish)
        case .general: return L10n.t("通用", "General", isEnglish: isEnglish)
        case .advanced: return L10n.t("高级", "Advanced", isEnglish: isEnglish)
        case .about: return L10n.t("关于", "About", isEnglish: isEnglish)
        }
    }

    func subtitle(isEnglish: Bool) -> String {
        switch self {
        case .hotkeys:
            return L10n.t("全局快捷键，以及截图、标注和贴图时的按键", "Global hotkeys, and the keys for capturing, annotating, and pins", isEnglish: isEnglish)
        case .capture:
            return L10n.t("选区、遮罩、光标和截图声音", "Selection, dimming, cursor, and sound", isEnglish: isEnglish)
        case .output:
            return L10n.t("保存位置、格式、文件名、完成后做什么和截图历史", "Save location, format, file name, what happens when done, and history", isEnglish: isEnglish)
        case .record:
            return L10n.t("录屏的默认参数", "Default recording settings", isEnglish: isEnglish)
        case .beautify:
            return L10n.t("圆角、窗口阴影、设备外壳、背景和水印", "Rounded corners, window shadow, device frame, backdrop, and watermark", isEnglish: isEnglish)
        case .annotation:
            return L10n.t("默认样式、各工具的颜色和线宽，以及工具栏", "Default style, each tool’s color and width, and the toolbar", isEnglish: isEnglish)
        case .pin:
            return L10n.t("让图片置顶显示", "Keep images on top", isEnglish: isEnglish)
        case .general:
            return L10n.t("启动、语言、权限、更新和隐私", "Startup, language, permissions, updates, and privacy", isEnglish: isEnglish)
        case .advanced:
            return L10n.t("自动化和设置文件", "Automation and the settings file", isEnglish: isEnglish)
        case .about:
            return L10n.t("开源的 macOS 截图工具", "Open-source screenshot tool for macOS", isEnglish: isEnglish)
        }
    }

    var symbol: String {
        switch self {
        case .hotkeys: return "command"
        case .capture: return "viewfinder"
        case .output: return "square.and.arrow.down"
        case .record: return "record.circle"
        case .beautify: return "macwindow.on.rectangle"
        case .annotation: return "pencil.and.outline"
        case .pin: return "pin.fill"
        case .general: return "gearshape.fill"
        case .advanced: return "slider.horizontal.3"
        case .about: return "info.circle.fill"
        }
    }

    var badgeColor: Color {
        switch self {
        case .hotkeys: return .indigo
        case .capture: return .cyan
        case .output: return .green
        case .record: return .red
        case .beautify: return .purple
        case .annotation: return .orange
        case .pin: return .pink
        case .general: return .gray
        case .advanced: return .brown
        case .about: return .teal
        }
    }

    /// Words for what each page holds, in English and Chinese, so the sidebar search finds a
    /// setting by name whatever the interface language.
    private var searchKeywords: (zh: String, en: String) {
        switch self {
        case .hotkeys:
            return ("快捷键 热键 按键 键盘 全屏 长截图 延时 贴图 历史 取色 颜色 多窗口 标注 缩放 对比 网格",
                    "hotkey shortcut key keyboard full screen scrolling delayed pin history color picker hex rgb multi-window annotate zoom compare grid")
        case .capture:
            return ("选区 十字线 放大镜 光标 鼠标 双击 延时 二维码 条形码 遮罩 暗度 桌面图标 声音 快门",
                    "selection crosshair magnifier loupe cursor pointer double-click delay delayed timer qr barcode dim overlay desktop icons sound shutter")
        case .output:
            return ("保存 位置 文件夹 格式 质量 文件名 复制 缩略图 提示 访达 完成后 历史 空间",
                    "save location folder format png jpeg jpg webp quality file name copy thumbnail confirmation finder when done history space")
        case .record:
            return ("录屏 视频 帧率 麦克风 音频 系统声音 画质 分辨率 倒计时 光标",
                    "record recording video gif mp4 mov fps frame rate microphone audio quality resolution retina countdown cursor")
        case .beautify:
            return ("美化 外壳 设备 边框 背景 圆角 阴影 边距 水印", "beautify frame mockup device bezel background backdrop corners shadow padding watermark")
        case .annotation:
            return ("标注 颜色 线宽 粗细 字号 文字 马赛克 毛玻璃 打码 样式 记住", "annotate annotation color stroke width font text size mosaic blur pixelate frosted style remember")
        case .pin:
            return ("贴图 置顶 透明度 双击 关闭", "pin float on top opacity double-click close")
        case .general:
            return ("通用 隐私 启动 登录 语言 权限 更新 菜单栏 图标 欢迎 入门 数据",
                    "general privacy startup login language permission update menu bar icon welcome data folder")
        case .advanced:
            return ("高级 自动化 快捷指令 配置 设置文件 导入 导出 恢复默认 重置",
                    "advanced automation url scheme shortcuts raycast configuration settings file import export reset restore defaults")
        case .about:
            return ("关于 版本 许可 开源", "about version license open source")
        }
    }

    /// Whether the page matches the sidebar search; every word of the query has to match.
    func matches(search query: String) -> Bool {
        let words = query.lowercased().split(whereSeparator: { $0.isWhitespace })
        guard !words.isEmpty else { return true }
        let keywords = searchKeywords
        let haystack = [
            title(isEnglish: true), title(isEnglish: false),
            subtitle(isEnglish: true), subtitle(isEnglish: false),
            keywords.en, keywords.zh, L10n.t(keywords.zh, keywords.en, isEnglish: false),
            rawValue,
        ].joined(separator: " ").lowercased()
        if words.allSatisfy({ haystack.contains($0) }) { return true }
        // A setting on the page may be named by words the page's own list leaves out.
        return SettingAnchor.allCases.contains { $0.category == self && $0.matches(search: query) }
    }
}

struct PreferencesView: View {
    @ObservedObject var store: AppConfigStore
    @ObservedObject var updateChecker: UpdateCheckerService
    let onOpenScreenPermission: () -> Void
    let onCheckForUpdates: () -> Void
    let onTriggerCapture: () -> Void
    let onTriggerBeautifyCapture: () -> Void
    let onBeautifyClipboard: () -> Void
    let onTriggerOCR: () -> Void
    let onTriggerRecord: () -> Void
    let onTriggerPin: () -> Void
    let onTriggerDelayed: () -> Void
    let onOpenSaveDir: () -> Void
    /// History has one home, its own window; Preferences links to it instead of embedding a second copy.
    let onOpenHistory: () -> Void
    /// Shows the welcome window (permission, a first capture, the main hotkeys) again.
    let onShowWelcome: () -> Void
    /// Starts a new myShot and quits this one, so a Screen Recording permission just given applies.
    let onRelaunch: () -> Void

    /// Opens on the page last looked at; General the first time.
    @State private var selectedCategory: PrefCategory = PrefCategory.lastViewed
    /// Text typed in the sidebar search; only pages that mention it are listed.
    @State private var searchText = ""
    /// A short confirmation of something done on these pages ("Applied preset …"); clears itself.
    @State private var notice: String?
    /// Whether `notice` reports a failure (an export or import that did not work).
    @State private var noticeIsError = false
    /// Puts back what the notice reports was just changed (an import, a reset); nil when the
    /// change can't be undone. The notice then shows Undo and stays up longer.
    @State private var noticeUndo: (() -> Void)?
    @State private var noticeToken = UUID()
    @State private var showResetConfirm: Bool = false
    @State private var showRestoreHotkeysConfirm = false
    /// Whether the Hotkeys page lists the fixed keys for capturing and pins; remembered.
    @AppStorage("preferencesShowsFixedKeys") private var showsFixedKeys = false
    @State private var newWatermarkPresetName: String = ""
    /// The watermark preset whose deletion is being confirmed.
    @State private var presetPendingDeletion: WatermarkPreset?
    /// The watermark preset being renamed, and the name typed for it.
    @State private var presetBeingRenamed: WatermarkPreset?
    @State private var renamingPresetName = ""
    @State private var launchAtLogin: Bool = LaunchAtLoginService.isEnabled
    @State private var launchAtLoginNeedsApproval: Bool = LaunchAtLoginService.needsApproval
    @State private var launchAtLoginError: String?
    /// Accessibility, microphone, and camera, read again whenever myShot becomes active, since they
    /// are changed in System Settings.
    @State private var optionalPermissions = OptionalPermissions.current()
    @State private var showHideMenuBarIconConfirm = false
    /// How much the history folder takes on disk, measured when the Output page opens.
    @State private var historyDiskUsage: String?
    /// The setting a link from another page went to, tinted for a moment so the eye finds it.
    @State private var flashedAnchor: SettingAnchor?
    /// Set to scroll the page to a setting: the first one a search finds, or a link's target.
    @State private var scrollRequest: SettingScrollRequest?
    /// Whether the Beautify page shows its sample above the settings; remembered.
    @AppStorage("preferencesShowsBeautifyPreview") private var showsBeautifyPreview = true
    /// The tool whose own default color and width the Annotate page shows.
    @State private var styleDefaultsTool: AnnotationToolKind = .rect

    private var en: Bool { store.isEnglish }
    /// False outside an app bundle (for example `swift run`), where myShot cannot reopen itself.
    private static let canRelaunch = Bundle.main.bundleURL.pathExtension == "app"
    private var visibleCategories: [PrefCategory] {
        PrefCategory.allCases.filter { $0.matches(search: searchText) }
    }
    private var captureKey: String { HotkeyDisplay.symbols(store.config.hotkeys.capture_area) }

    /// The settings tinted on the page: what the search finds, and a link's target.
    private var highlightedAnchors: Set<SettingAnchor> {
        var anchors = SettingAnchor.matching(searchText)
        if let flashedAnchor { anchors.insert(flashedAnchor) }
        return anchors
    }

    /// Opens the page holding `anchor`, scrolls to it, and tints it for a moment.
    private func jump(to anchor: SettingAnchor) {
        if anchor == .fixedKeys { showsFixedKeys = true }
        selectedCategory = anchor.category
        flashedAnchor = anchor
        scrollRequest = SettingScrollRequest(anchor: anchor)
    }

    /// A link to a setting on another page, for the notes under a setting.
    private func settingLink(_ title: String, to anchor: SettingAnchor) -> some View {
        Button(title) { jump(to: anchor) }
            .buttonStyle(.link)
            .font(.caption)
            .help(L10n.t("前往“\(anchor.category.title(isEnglish: false))”页", "Go to the \(anchor.category.title(isEnglish: true)) page", isEnglish: en))
    }

    /// Scrolls to the first setting on this page that the search finds.
    private func scrollToFirstSearchMatch() {
        guard let anchor = SettingAnchor.firstMatch(searchText, in: selectedCategory) else { return }
        if anchor == .fixedKeys { showsFixedKeys = true }
        scrollRequest = SettingScrollRequest(anchor: anchor)
    }

    private func showNotice(_ text: String, isError: Bool = false, undo: (() -> Void)? = nil) {
        notice = text
        noticeIsError = isError
        noticeUndo = undo
        noticeToken = UUID()
    }

    /// Reports settings an import or a reset just replaced, with Undo to put them back.
    private func showReplacedSettingsNotice(_ text: String, previous: AppConfigModel) {
        showNotice(text, undo: { [store] in
            store.restoreSettings(previous)
        })
    }

    var body: some View {
        NavigationSplitView {
            List(visibleCategories, selection: $selectedCategory) { cat in
                Label {
                    Text(cat.title(isEnglish: en))
                        .font(.system(size: 13, weight: .medium))
                } icon: {
                    Image(systemName: cat.symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(cat.badgeColor.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .tag(cat)
                .padding(.vertical, 3)
            }
            .listStyle(.sidebar)
            .overlay {
                if visibleCategories.isEmpty {
                    Text(L10n.t("没有匹配的设置", "No matching settings", isEnglish: en))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .searchable(
                text: $searchText,
                placement: .sidebar,
                prompt: L10n.t("搜索设置", "Search Settings", isEnglish: en)
            )
            .onChange(of: searchText) { _ in
                // Show a page that matches, so the result is visible without another click, and
                // scroll to the first setting found there.
                if let first = visibleCategories.first, !visibleCategories.contains(selectedCategory) {
                    selectedCategory = first
                }
                scrollToFirstSearchMatch()
            }
            .navigationSplitViewColumnWidth(min: 185, ideal: 200, max: 225)
            // Settings always shows its pages: no button to fold the sidebar away.
            .modifier(HidesSidebarToggle())
        } detail: {
            VStack(spacing: 0) {
                // Consistent detail header bar
                pageHeader(for: selectedCategory)

                Divider()

                ScrollViewReader { proxy in
                    Group {
                        switch selectedCategory {
                        case .hotkeys: hotkeysPage
                        case .capture: capturePage
                        case .output: outputPage
                        case .record: recordPage
                        case .beautify: beautifyPage
                        case .annotation: annotationPage
                        case .pin: pinPage
                        case .general: generalPage
                        case .advanced: advancedPage
                        case .about: aboutPage
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: scrollRequest) { request in
                        guard let request else { return }
                        // A page just switched to is laid out on the next pass; scroll after it.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo(request.anchor, anchor: .center)
                            }
                        }
                    }
                }

                // A bottom bar only when there is something to say: a confirmation of what was just
                // done here, or that captures can't work yet. Every page has room otherwise.
                if notice != nil || !store.hasScreenPermission {
                    Divider()
                    statusBar
                }
            }
        }
        .frame(minWidth: 780, minHeight: 540)
        .onChange(of: selectedCategory) {
            PrefCategory.lastViewed = $0
            // While searching, a page picked in the sidebar opens on what was found there.
            // A link's own target wins over that.
            if !searchText.isEmpty, flashedAnchor?.category != $0 { scrollToFirstSearchMatch() }
        }
        // A link's target stays tinted long enough to be found, then fades.
        .task(id: flashedAnchor) {
            guard flashedAnchor != nil else { return }
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            flashedAnchor = nil
        }
        // Permissions and Login Items are changed in System Settings; coming back shows the change
        // without a Refresh button.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshSystemState()
        }
        .task(id: noticeToken) {
            guard notice != nil else { return }
            // A failure stays long enough to read the reason, and Undo long enough to reach.
            let seconds: UInt64 = noticeUndo != nil ? 10 : (noticeIsError ? 6 : 3)
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                notice = nil
                noticeUndo = nil
            }
        }
        // `myshot://preferences?tab=…` asks for a page; it is shown and the request cleared.
        .onReceive(store.$requestedPreferencesCategory) { requested in
            guard let requested else { return }
            selectedCategory = requested
            store.requestedPreferencesCategory = nil
        }
        .alert(
            L10n.t("恢复默认设置？", "Restore Default Settings?", isEnglish: en),
            isPresented: $showResetConfirm
        ) {
            Button(L10n.t("取消", "Cancel", isEnglish: en), role: .cancel) {}
            Button(L10n.t("恢复默认", "Restore Defaults", isEnglish: en), role: .destructive) {
                let previous = store.resetDefaults()
                showReplacedSettingsNotice(L10n.t("已恢复默认设置", "Defaults restored", isEnglish: en), previous: previous)
            }
        } message: {
            Text(L10n.t(
                "所有设置都会恢复为默认值。之后可以撤销。",
                "All settings will return to their defaults. You can undo this afterward.",
                isEnglish: en
            ))
        }
    }

    // MARK: - Status Bar

    private var statusBar: some View {
        HStack(spacing: 10) {
            if let notice {
                Label {
                    Text(notice)
                        .foregroundStyle(noticeIsError ? Color.primary : Color.secondary)
                } icon: {
                    Image(systemName: noticeIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(noticeIsError ? Color.orange : Color.green)
                }
                    .font(.system(size: 11.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .transition(.opacity)
                if let undo = noticeUndo {
                    Button(L10n.t("撤销", "Undo", isEnglish: en)) {
                        undo()
                        showNotice(L10n.t("已撤销", "Undone", isEnglish: en))
                    }
                    .controlSize(.small)
                }
            } else {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 7, height: 7)
                    Text(L10n.t("还没有屏幕录制权限，无法截图", "No Screen Recording permission — captures won’t work", isEnglish: en))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if !store.hasScreenPermission {
                Button(L10n.t("去允许", "Allow…", isEnglish: en)) { onOpenScreenPermission() }
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(.bar)
    }

    // MARK: - Shared Header

    private func pageHeader(for category: PrefCategory) -> some View {
        // One line: the sidebar already shows the page's icon, so the header only names the page
        // and what is on it, and leaves the height to the settings.
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(category.title(isEnglish: en))
                .font(.system(size: 15, weight: .semibold))
            Text(category.subtitle(isEnglish: en))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - 2. Hotkeys Page

    private var hotkeysPage: some View {
        Form {
            Section {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 9) {
                    GridRow {
                        Text(L10n.t("功能", "Action", isEnglish: en))
                        Text(L10n.t("快捷键", "Hotkey", isEnglish: en))
                        Text(L10n.t("选项", "Options", isEnglish: en))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Divider()
                        .gridCellUnsizedAxes(.horizontal)

                    hotkeyTableRow(.captureArea) {
                        tryButton(onTriggerCapture)
                    }
                    hotkeyTableRow(.captureLastArea) {
                        EmptyView()
                    }
                    hotkeyTableRow(.captureWindowUnderCursor) {
                        EmptyView()
                    }
                    hotkeyTableRow(.captureFullScreen) {
                        Text(L10n.t("选中整个屏幕，可继续标注", "Selects the whole screen, ready to annotate", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    hotkeyTableRow(.captureDelayed) {
                        // The wait itself is set on the Capture page, with the other capture options.
                        HStack(spacing: 8) {
                            tryButton(onTriggerDelayed)
                            Text(L10n.t("等 \(store.config.delay_seconds) 秒", "Waits \(store.config.delay_seconds) sec", isEnglish: en))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            settingLink(L10n.t("修改", "Change", isEnglish: en), to: .delay)
                        }
                    }
                    hotkeyTableRow(.captureOCR) {
                        tryButton(onTriggerOCR)
                    }
                    hotkeyTableRow(.captureRecord) {
                        tryButton(onTriggerRecord)
                    }
                    hotkeyTableRow(.pinFromClipboard) {
                        tryButton(onTriggerPin)
                    }
                    hotkeyTableRow(.openHistory) {
                        Button(L10n.t("打开", "Open", isEnglish: en)) { onOpenHistory() }
                            .controlSize(.small)
                    }
                    hotkeyTableRow(.scrollCapture) {
                        Text(L10n.t("或框选后按 S", "Or press S after selecting", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    hotkeyTableRow(.frameClipboard) {
                        Button(L10n.t("试一下", "Try", isEnglish: en), action: onBeautifyClipboard)
                            .controlSize(.small)
                    }
                }
                .settingAnchor(.globalHotkeys, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("全局快捷键", "Global Hotkeys", isEnglish: en))
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.t(
                        "快捷键在任何应用中都能用。点击快捷键后按下新的组合即可修改：字母和数字需配合 ⌘、⌥ 或 ⌃，F1–F12 可单独使用；按 ⌫ 清除，按 Esc 取消。建议用 ⌃ 或 ⌘：⌥ 加字母会让 å、ß 这类字符打不出来。",
                        "Hotkeys work in any app. Click one and press a new combination to change it: letters and digits need ⌘, ⌥, or ⌃, and F1–F12 work on their own. ⌫ clears it, Esc cancels. Prefer ⌃ or ⌘: ⌥ with a letter stops characters such as å and ß from being typed.",
                        isEnglish: en
                    ))
                    Spacer()
                    Button(L10n.t("恢复默认快捷键…", "Restore Default Hotkeys…", isEnglish: en)) {
                        showRestoreHotkeysConfirm = true
                    }
                    .controlSize(.small)
                    .disabled(store.config.hotkeys == HotkeyConfigModel())
                }
            }

            // The keys used inside a capture or a pin are fixed; they are listed once, here, rather
            // than on each page. They are a reference, not settings, so they stay folded until asked
            // for, and the page opens on what can be changed.
            Section {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("截图和贴图时的按键", "Keys while capturing and in pins", isEnglish: en))
                        Text(L10n.t("这些按键是固定的。截图时按 ? 也能查看。", "These keys are fixed. Press ? while capturing to see them too.", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(showsFixedKeys || !searchText.isEmpty ? L10n.t("隐藏", "Hide", isEnglish: en) : L10n.t("显示", "Show", isEnglish: en)) {
                        withAnimation(.easeOut(duration: 0.15)) { showsFixedKeys.toggle() }
                    }
                    .controlSize(.small)
                    .disabled(!searchText.isEmpty)
                }
                .settingAnchor(.fixedKeys, highlighted: highlightedAnchors)
            }

            // A search may have brought the user here for one of these keys: show them then.
            if showsFixedKeys || !searchText.isEmpty {
                colorPickerSection

                Section {
                    shortcutRow(title: L10n.t("选择 / 删除标注", "Select / Delete Annotation", isEnglish: en), subtitle: L10n.t("点击标注可拖动、缩放、改样式；双击文字可修改", "Click to move, resize, or restyle; double-click text to edit", isEnglish: en), key: "V / Delete")
                    shortcutRow(title: L10n.t("矩形 / 椭圆 / 箭头", "Rectangle / Ellipse / Arrow", isEnglish: en), key: "R / E / A")
                    shortcutRow(title: L10n.t("画笔 / 马赛克 / 高亮", "Pen / Mosaic / Highlight", isEnglish: en), key: "P / M / H")
                    shortcutRow(title: L10n.t("文字 / 序号", "Text / Step Number", isEnglish: en), key: "X / N")
                    shortcutRow(title: L10n.t("直线 / 标尺", "Line / Ruler", isEnglish: en), key: "L / U")
                    shortcutRow(title: L10n.t("聚光灯 / 放大镜 / 表情", "Spotlight / Magnifier / Stamp", isEnglish: en), key: "F / Z / K")
                    shortcutRow(title: L10n.t("撤销 / 重做", "Undo / Redo", isEnglish: en), key: "⌘Z / ⌘⇧Z")
                    shortcutRow(title: L10n.t("复制 / 保存 / 另存为", "Copy / Save / Save As", isEnglish: en), key: "Enter / Space / ⌘⇧S")
                    shortcutRow(title: L10n.t("贴图 / 取消", "Pin / Cancel", isEnglish: en), key: "T / Esc")
                    shortcutRow(title: L10n.t("全部按键", "All Keys", isEnglish: en), subtitle: L10n.t("截图时按 ? 显示", "Press ? while capturing", isEnglish: en), key: "?")
                } header: {
                    Text(L10n.t("框选后", "After Selecting", isEnglish: en))
                } footer: {
                    Text(L10n.t("标注时滚动滚轮，可调粗细、字号、打码大小、表情大小和聚光灯的变暗程度。", "While annotating, scroll to adjust the width, font size, redaction size, stamp size, or spotlight dim.", isEnglish: en))
                }

                Section {
                    shortcutRow(title: L10n.t("缩放", "Zoom", isEnglish: en), subtitle: "25% – 400%", key: L10n.t("滚轮 / 双指滑动", "Scroll", isEnglish: en))
                    shortcutRow(title: L10n.t("调节不透明度", "Adjust Opacity", isEnglish: en), subtitle: L10n.t("也可拖动贴图顶部的滑条", "Or drag the slider at the top of the pin", isEnglish: en), key: L10n.t("⌘ + 滚轮", "⌘ + Scroll", isEnglish: en))
                    shortcutRow(title: L10n.t("标注", "Annotate", isEnglish: en), subtitle: L10n.t("标注时用框选后的工具键（V R E A L P M H X N U F Z K）换工具，Esc 结束；⌘Z / ⌘⇧Z 撤销、重做", "While annotating, the tool keys from capturing (V R E A L P M H X N U F Z K) switch tools and Esc ends; ⌘Z / ⌘⇧Z undo and redo", isEnglish: en), key: "A")
                    shortcutRow(title: L10n.t("对比：半透明叠加 / 网格", "Compare: Overlay / Grid", isEnglish: en), subtitle: L10n.t("对照设计稿检查像素", "Check pixels against a design", isEnglish: en), key: "C / G")
                    shortcutRow(title: L10n.t("移动 1 px / 10 px", "Move 1 px / 10 px", isEnglish: en), key: L10n.t("方向键 / ⇧ + 方向键", "Arrows / ⇧ + Arrows", isEnglish: en))
                    shortcutRow(title: L10n.t("把图片拖到其他应用", "Drag the image into another app", isEnglish: en), key: L10n.t("⌥ + 拖动", "⌥ + Drag", isEnglish: en))
                    shortcutRow(title: L10n.t("复制 / 保存", "Copy / Save", isEnglish: en), subtitle: L10n.t("含标注", "With annotations", isEnglish: en), key: "⌘C / ⌘S")
                    shortcutRow(
                        title: L10n.t("关闭", "Close", isEnglish: en),
                        key: store.config.pin_double_click_closes
                            ? L10n.t("双击 / Esc", "Double-Click / Esc", isEnglish: en)
                            : "Esc"
                    )
                } header: {
                    Text(L10n.t("贴图", "Pins", isEnglish: en))
                } footer: {
                    Text(L10n.t(
                        "右键贴图还可以：恢复原始大小、另存为、识别文字、在编辑器中打开、关闭全部贴图。",
                        "Right-click a pin for more: actual size, Save As, recognize text, open in the editor, and close all pins.",
                        isEnglish: en
                    ))
                }
            }
        }
        .formStyle(.grouped)
        .alert(
            L10n.t("恢复默认快捷键？", "Restore Default Hotkeys?", isEnglish: en),
            isPresented: $showRestoreHotkeysConfirm
        ) {
            Button(L10n.t("取消", "Cancel", isEnglish: en), role: .cancel) {}
            Button(L10n.t("恢复默认", "Restore Defaults", isEnglish: en), role: .destructive) {
                let previous = store.config.hotkeys
                store.config.hotkeys = HotkeyConfigModel()
                // Undo puts back only the hotkeys, not anything else changed in the meantime.
                showNotice(L10n.t("已恢复默认快捷键", "Default hotkeys restored", isEnglish: en), undo: { [store] in
                    store.config.hotkeys = previous
                })
            }
        } message: {
            Text(L10n.t("你改过的全局快捷键都会换回默认组合。", "Every global hotkey you changed goes back to its default.", isEnglish: en))
        }
    }

    // MARK: - 3. Capture Page

    private var capturePage: some View {
        Form {
            Section {
                Toggle(L10n.t("显示十字线", "Show crosshair", isEnglish: en), isOn: $store.config.show_crosshair)
                    .settingAnchor(.crosshair, highlighted: highlightedAnchors)
                Toggle(L10n.t("显示放大镜", "Show magnifier", isEnglish: en), isOn: $store.config.show_magnifier)
                    .settingAnchor(.magnifier, highlighted: highlightedAnchors)

                Picker(L10n.t("选区内双击", "Double-click in selection", isEnglish: en), selection: $store.config.double_click_action) {
                    ForEach(SelectionDoubleClickAction.allCases) { action in
                        Text(action.displayName(isEnglish: en)).tag(action)
                    }
                }
                .settingAnchor(.doubleClick, highlighted: highlightedAnchors)

                Picker(L10n.t("延时截图等待", "Delayed capture waits", isEnglish: en), selection: $store.config.delay_seconds) {
                    ForEach(PickerChoices.presets([1, 3, 5, 10] as [UInt32], including: store.config.delay_seconds), id: \.self) { seconds in
                        Text(L10n.t("\(seconds) 秒", "\(seconds) sec", isEnglish: en)).tag(seconds)
                    }
                }
                .settingAnchor(.delay, highlighted: highlightedAnchors)

                Toggle(isOn: $store.config.detect_barcodes) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("识别选区里的二维码和条形码", "Detect QR codes and barcodes", isEnglish: en))
                        Text(L10n.t("找到时在选区上方提示，可以复制内容或打开链接。", "When the selection has one, a tip above it lets you copy the content or open the link.", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .settingAnchor(.barcodes, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("选区", "Selection", isEnglish: en))
            }

            Section {
                sliderRow(
                    title: L10n.t("选区外变暗", "Dim outside the selection", isEnglish: en),
                    value: Binding(
                        get: { store.config.overlay_dim_opacity },
                        set: { store.config.overlay_dim_opacity = ($0 * 20).rounded() / 20 }
                    ),
                    range: 0.1...0.8,
                    readout: "\(Int((store.config.overlay_dim_opacity * 100).rounded()))%"
                )
                .settingAnchor(.dim, highlighted: highlightedAnchors)
                Toggle(L10n.t("截取鼠标光标", "Capture mouse cursor", isEnglish: en), isOn: $store.config.capture_cursor)
                    .disabled(!ScreenCaptureService.supportsCaptureOptions)
                    .settingAnchor(.captureCursor, highlighted: highlightedAnchors)
                Toggle(isOn: $store.config.hide_desktop_icons) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("截图时隐藏桌面图标", "Hide desktop icons in captures", isEnglish: en))
                        Text(L10n.t("截图里只显示桌面壁纸，不显示桌面上的文件。", "Captures show the wallpaper instead of the files on your desktop.", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!ScreenCaptureService.supportsCaptureOptions)
                .settingAnchor(.desktopIcons, highlighted: highlightedAnchors)
                if !ScreenCaptureService.supportsCaptureOptions {
                    Text(L10n.t(
                        "截取鼠标光标和隐藏桌面图标需要 macOS 14 或更新版本。",
                        "Capturing the cursor and hiding desktop icons need macOS 14 or later.",
                        isEnglish: en
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Toggle(L10n.t("播放截图声音", "Play capture sound", isEnglish: en), isOn: $store.config.play_capture_sound)
                    .settingAnchor(.captureSound, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("截图画面", "Capture Screen", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 4. Output Page

    private var outputPage: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(L10n.t("保存位置", "Save location", isEnglish: en))
                        Spacer()
                        Text(Self.displayPath(store.config.save_dir, isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 240, alignment: .trailing)
                            .help(store.config.save_dir)
                        Button(L10n.t("打开", "Show", isEnglish: en), action: onOpenSaveDir)
                            .controlSize(.small)
                        Button(L10n.t("选择…", "Choose…", isEnglish: en)) {
                            chooseSaveDir()
                        }
                        .controlSize(.small)
                    }
                    if SecurityScopedFolderAccess.shared.needsUserAuthorization(forDirectory: store.config.save_dir) {
                        Text(L10n.t(
                            "沙盒版需要重新点击“选择…”以授权访问此文件夹。",
                            "Click “Choose…” once to grant sandboxed access to this folder.",
                            isEnglish: en
                        ))
                        .font(.caption)
                        .foregroundStyle(.orange)
                    }
                }
                .settingAnchor(.saveLocation, highlighted: highlightedAnchors)

                // Both save folders in one place, so where files go is read in one look.
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(L10n.t("录屏保存位置", "Save recordings to", isEnglish: en))
                        Spacer()
                        Text(store.config.record_save_dir.isEmpty
                             ? L10n.t("与截图相同", "Same as captures", isEnglish: en)
                             : Self.displayPath(store.config.record_save_dir, isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 240, alignment: .trailing)
                            .help(store.config.record_save_dir)
                        if !store.config.record_save_dir.isEmpty {
                            Button(L10n.t("与截图相同", "Same as Captures", isEnglish: en)) {
                                store.config.record_save_dir = ""
                                SecurityScopedFolderAccess.shared.clearBookmark(for: .recordings)
                            }
                            .controlSize(.small)
                        }
                        Button(L10n.t("选择…", "Choose…", isEnglish: en)) {
                            chooseRecordSaveDir()
                        }
                        .controlSize(.small)
                    }
                    if !store.config.record_save_dir.isEmpty,
                       SecurityScopedFolderAccess.shared.needsUserAuthorization(forDirectory: store.config.record_save_dir) {
                        Text(L10n.t(
                            "沙盒版需要重新点击“选择…”以授权访问此录屏文件夹。",
                            "Click “Choose…” once to grant sandboxed access to this recordings folder.",
                            isEnglish: en
                        ))
                        .font(.caption)
                        .foregroundStyle(.orange)
                    }
                }
                .settingAnchor(.recordSaveLocation, highlighted: highlightedAnchors)

                Picker(L10n.t("图片格式", "Image format", isEnglish: en), selection: Binding(
                    get: { store.config.default_format.effectiveFormat },
                    set: { store.config.default_format = $0 }
                )) {
                    ForEach(ImageFormatModel.selectableCases) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }
                .settingAnchor(.imageFormat, highlighted: highlightedAnchors)

                // Rule on these pages: a setting that only matters when a switch is on is hidden
                // while it is off; one that the chosen format cannot use stays visible, disabled,
                // with the reason.
                let isPng = store.config.default_format.effectiveFormat == .Png
                VStack(alignment: .leading, spacing: 3) {
                    sliderRow(
                        title: L10n.t("图片质量", "Quality", isEnglish: en),
                        value: Binding(
                            get: { store.config.lossy_quality * 100 },
                            set: { store.config.lossy_quality = ($0 / 5).rounded() * 5 / 100 }
                        ),
                        range: 30...100,
                        readout: isPng ? "—" : "\(Int((store.config.lossy_quality * 100).rounded()))%"
                    )
                    .disabled(isPng)
                    if isPng {
                        Text(L10n.t("PNG 是无损格式，不需要设置质量。", "PNG is lossless, so it has no quality setting.", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .settingAnchor(.quality, highlighted: highlightedAnchors)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L10n.t("文件名", "File name", isEnglish: en))
                        Spacer()
                        Menu(L10n.t("预设", "Presets", isEnglish: en)) {
                            ForEach(FilenameTemplateFormatter.presetTemplates, id: \.template) { preset in
                                Button(L10n.t(preset.labelZh, preset.labelEn, isEnglish: en)) {
                                    store.config.filename_template = preset.template
                                }
                            }
                        }
                        .controlSize(.small)
                        .frame(width: 100)
                    }

                    TextField(Self.filenamePlaceholder, text: $store.config.filename_template)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))

                    HStack(spacing: 6) {
                        Text(L10n.t("预览：", "Preview:", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        let previewName = FilenameTemplateFormatter.renderBaseName(
                            template: store.config.filename_template,
                            width: 1920,
                            height: 1080,
                            appName: "Safari",
                            format: store.config.default_format.effectiveFormat.fileExtension
                        )
                        Text("\(previewName).\(store.config.default_format.effectiveFormat.fileExtension)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    // Said before saving, instead of a file name that quietly differs from the template.
                    let forbidden = FilenameTemplateFormatter.forbiddenCharacters(in: store.config.filename_template)
                    if !forbidden.isEmpty {
                        let list = forbidden.map(String.init).joined(separator: " ")
                        Label(
                            L10n.t("文件名不能包含 \(list)，保存时会换成 _", "File names can’t contain \(list); each becomes _ when saved", isEnglish: en),
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(FilenameTemplateFormatter.availableTokens, id: \.token) { item in
                                Button {
                                    insertFilenameToken(item.token)
                                } label: {
                                    Text(item.token)
                                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Color.secondary.opacity(0.14), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .help(L10n.t(item.descZh, item.descEn, isEnglish: en))
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
                .settingAnchor(.fileName, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("保存", "Saving", isEnglish: en))
            }

            Section {
                Toggle(L10n.t("保存后同时复制", "Also copy after saving", isEnglish: en), isOn: $store.config.copy_to_clipboard_after_save)
                    .settingAnchor(.afterSaving, highlighted: highlightedAnchors)
                Toggle(L10n.t("保存后在访达中显示", "Show in Finder after saving", isEnglish: en), isOn: $store.config.reveal_after_save)
                    .help(L10n.t("对截图、长截图、带壳、录屏和贴图的保存都有效", "Applies to captures, scrolling captures, frames, recordings, and pins", isEnglish: en))
                // One choice instead of two switches, so turning confirmations off no longer hides
                // the thumbnail settings without saying why.
                Picker(L10n.t("完成后显示", "When done, show", isEnglish: en), selection: doneFeedbackBinding) {
                    Text(L10n.t("缩略图", "A thumbnail", isEnglish: en)).tag(DoneFeedbackStyle.thumbnail)
                    Text(L10n.t("一行提示", "A one-line confirmation", isEnglish: en)).tag(DoneFeedbackStyle.message)
                    Text(L10n.t("不显示", "Nothing", isEnglish: en)).tag(DoneFeedbackStyle.nothing)
                }
                .settingAnchor(.whenDone, highlighted: highlightedAnchors)
                if doneFeedbackBinding.wrappedValue == .thumbnail {
                    Picker(L10n.t("缩略图位置", "Thumbnail position", isEnglish: en), selection: $store.config.thumbnail_corner) {
                        ForEach(ThumbnailCorner.allCases) { corner in
                            Text(corner.displayName(isEnglish: en)).tag(corner)
                        }
                    }
                    Picker(L10n.t("缩略图停留", "Thumbnail stays for", isEnglish: en), selection: $store.config.thumbnail_duration_seconds) {
                        ForEach(PickerChoices.presets([3, 6, 10, 30], including: store.config.thumbnail_duration_seconds), id: \.self) { seconds in
                            Text(L10n.t("\(seconds) 秒", "\(seconds) sec", isEnglish: en)).tag(seconds)
                        }
                    }
                }
            } header: {
                Text(L10n.t("完成后", "When Done", isEnglish: en))
            } footer: {
                Text(doneFeedbackBinding.wrappedValue == .thumbnail
                    ? L10n.t("缩略图可拖到其他应用、再次编辑或贴图。出错时总会提示。", "Drag the thumbnail into another app, edit again, or pin it. Errors always show.", isEnglish: en)
                    : L10n.t("出错时总会提示。", "Errors always show.", isEnglish: en))
            }

            Section {
                Toggle(L10n.t("保存到截图历史", "Keep in history", isEnglish: en), isOn: $store.config.history_enabled)
                    .settingAnchor(.history, highlighted: highlightedAnchors)
                if store.config.history_enabled {
                    Picker(L10n.t("最多保留", "Keep up to", isEnglish: en), selection: $store.config.history_max_items) {
                        ForEach(PickerChoices.presets([50, 100, 200, 500], including: store.config.history_max_items), id: \.self) { count in
                            Text("\(count)").tag(count)
                        }
                    }
                }
                HStack {
                    Text(L10n.t("已占用空间", "Space used", isEnglish: en))
                    Spacer()
                    Text(historyDiskUsage ?? "…")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Button(L10n.t("管理…", "Manage…", isEnglish: en)) { onOpenHistory() }
                        .controlSize(.small)
                }
            } header: {
                Text(L10n.t("截图历史", "History", isEnglish: en))
            } footer: {
                Text(L10n.t(
                    "只保存在本机。超出数量后，最早的会在下次截图时删除。清空或删除单张截图在截图历史窗口里。",
                    "Stored only on this Mac. Over the limit, the oldest are deleted at the next capture. Clear it or delete single captures in the History window.",
                    isEnglish: en
                ))
            }
        }
        .formStyle(.grouped)
        .onAppear { refreshHistoryDiskUsage() }
    }

    static let filenamePlaceholder = "myShot_{date}_{time}"

    /// Puts a token where the cursor is in the file name field, or at the end when the field is
    /// not being edited, with a "_" before it when it would run into the text in front.
    private func insertFilenameToken(_ token: String) {
        // A click on a token does not take the keyboard, so while the file name is being typed its
        // field editor is still the first responder.
        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView,
           let field = editor.delegate as? NSTextField,
           (field.placeholderString ?? field.placeholderAttributedString?.string) == Self.filenamePlaceholder {
            let range = editor.selectedRange()
            let prefix = (editor.string as NSString).substring(to: range.location)
            editor.insertText(FilenameTemplateFormatter.tokenInsertion(token, after: prefix), replacementRange: range)
            return
        }
        let template = store.config.filename_template
        store.config.filename_template = template + FilenameTemplateFormatter.tokenInsertion(token, after: template)
    }

    /// The two settings behind "When done, show", as one choice.
    private var doneFeedbackBinding: Binding<DoneFeedbackStyle> {
        Binding(
            get: {
                guard store.config.show_action_feedback else { return .nothing }
                return store.config.show_capture_thumbnail ? .thumbnail : .message
            },
            set: { style in
                switch style {
                case .thumbnail:
                    store.config.show_action_feedback = true
                    store.config.show_capture_thumbnail = true
                case .message:
                    store.config.show_action_feedback = true
                    store.config.show_capture_thumbnail = false
                case .nothing:
                    store.config.show_action_feedback = false
                }
            }
        )
    }

    /// Measures the history folder off the main thread.
    private func refreshHistoryDiskUsage() {
        let dir = ScreenshotHistoryStore.defaultDirectoryURL()
        Task { @MainActor in
            let bytes = await Task.detached(priority: .utility) { allocatedSize(ofDirectory: dir) }.value
            historyDiskUsage = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        }
    }

    // MARK: - Watermark (part of the Beautify page)

    /// Text stamped on every exported image; a finishing touch, so it sits with frames and backdrops.
    private var watermarkSection: some View {
        Section {
            Toggle(L10n.t("添加水印", "Add watermark", isEnglish: en), isOn: $store.config.watermark_enabled)
                .settingAnchor(.watermark, highlighted: highlightedAnchors)

            if store.config.watermark_enabled {
                TextField(
                    L10n.t("水印文字，可用 {date} {time} {year}", "Watermark text; {date} {time} {year} allowed", isEnglish: en),
                    text: $store.config.watermark_text
                )
                .textFieldStyle(.roundedBorder)

                Picker(L10n.t("位置", "Position", isEnglish: en), selection: $store.config.watermark_position) {
                    ForEach(WatermarkPosition.allCases) { pos in
                        Text(pos.displayName(isEnglish: en)).tag(pos)
                    }
                }

                sliderRow(
                    title: L10n.t("字号", "Font size", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.watermark_font_size) },
                        set: { store.config.watermark_font_size = Float($0.rounded()) }
                    ),
                    range: 10...48,
                    readout: "\(Int(store.config.watermark_font_size.rounded())) pt"
                )

                sliderRow(
                    title: L10n.t("不透明度", "Opacity", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.watermark_opacity) },
                        set: { store.config.watermark_opacity = Float($0) }
                    ),
                    range: 0.1...1.0,
                    readout: "\(Int((store.config.watermark_opacity * 100).rounded()))%"
                )

                if store.config.watermark_position == .tiled || store.config.watermark_position == .center {
                    sliderRow(
                        title: L10n.t("角度", "Angle", isEnglish: en),
                        value: Binding(
                            get: { Double(store.config.watermark_angle) },
                            set: { store.config.watermark_angle = Float($0.rounded()) }
                        ),
                        range: -45...45,
                        readout: "\(Int(store.config.watermark_angle.rounded()))°"
                    )
                }

                HStack(spacing: 8) {
                    Text(L10n.t("颜色", "Color", isEnglish: en))
                    Spacer()
                    let colors: [FfiRgbaColor] = [.white, .red, .orange, .yellow, .green, .cyan, .blue, .purple]
                    ForEach(Array(colors.enumerated()), id: \.offset) { _, col in
                        let selected = store.config.watermark_color == col
                        Button {
                            store.config.watermark_color = col
                        } label: {
                            Circle()
                                .fill(Color(nsColor: col.nsColor))
                                .frame(width: 18, height: 18)
                                .overlay(
                                    Circle()
                                        .stroke(selected ? Color.accentColor : Color.primary.opacity(0.22), lineWidth: selected ? 2.2 : 1)
                                        .padding(selected ? -2 : 0)
                                )
                        }
                        .buttonStyle(.plain)
                        .iconHelp(col.paletteName ?? L10n.t("颜色", "Color", isEnglish: en))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                    ColorPicker(
                        "",
                        selection: Binding(
                            get: { Color(nsColor: store.config.watermark_color.nsColor) },
                            set: { newValue in
                                if let color = FfiRgbaColor(opaque: NSColor(newValue)) {
                                    store.config.watermark_color = color
                                }
                            }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .help(L10n.t("自定义颜色…", "Custom Color…", isEnglish: en))
                }

                // Preset chips + Save current as preset
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("预设（点击应用，右键重命名）", "Presets (click to apply, right-click to rename)", isEnglish: en))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(store.config.watermark_presets) { preset in
                                // The preset the watermark matches now is marked, so it is clear
                                // which one is in use and that a change has left it.
                                let isCurrent = watermarkMatches(preset)
                                HStack(spacing: 4) {
                                    Button {
                                        applyWatermarkPreset(preset)
                                    } label: {
                                        HStack(spacing: 3) {
                                            if isCurrent {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 9, weight: .bold))
                                            }
                                            Text(preset.displayName(isEnglish: en))
                                                .font(.system(size: 11.5, weight: isCurrent ? .semibold : .medium))
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                                    .contextMenu {
                                        Button(L10n.t("重命名…", "Rename…", isEnglish: en)) {
                                            renamingPresetName = preset.displayName(isEnglish: en)
                                            presetBeingRenamed = preset
                                        }
                                        if store.config.watermark_presets.count > 1 {
                                            Button(L10n.t("删除…", "Delete…", isEnglish: en)) {
                                                presetPendingDeletion = preset
                                            }
                                        }
                                    }
                                    .help(L10n.t("点击应用，右键可重命名", "Click to apply; right-click to rename", isEnglish: en))

                                    if store.config.watermark_presets.count > 1 {
                                        Button {
                                            presetPendingDeletion = preset
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                        .iconHelp(L10n.t("删除预设「\(preset.displayName(isEnglish: en))」", "Delete preset “\(preset.displayName(isEnglish: en))”", isEnglish: en))
                                    }
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.accentColor.opacity(isCurrent ? 0.24 : 0.12), in: Capsule())
                                .overlay(Capsule().stroke(isCurrent ? Color.accentColor.opacity(0.6) : Color.clear, lineWidth: 1))
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        TextField(
                            L10n.t("预设名称", "Preset name", isEnglish: en),
                            text: $newWatermarkPresetName
                        )
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)

                        Button(L10n.t("存为预设", "Save Preset", isEnglish: en)) {
                            saveCurrentWatermarkPreset()
                        }
                        .controlSize(.small)
                        .disabled(newWatermarkPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(.top, 2)
            }
        } header: {
            Text(L10n.t("水印", "Watermark", isEnglish: en))
        } footer: {
            Text(L10n.t("识别文字时会忽略水印。", "Text recognition ignores the watermark.", isEnglish: en))
        }
        .alert(
            L10n.t("删除预设「\(presetPendingDeletion?.displayName(isEnglish: en) ?? "")」？", "Delete the Preset “\(presetPendingDeletion?.displayName(isEnglish: en) ?? "")”?", isEnglish: en),
            isPresented: Binding(
                get: { presetPendingDeletion != nil },
                set: { if !$0 { presetPendingDeletion = nil } }
            )
        ) {
            Button(L10n.t("取消", "Cancel", isEnglish: en), role: .cancel) {}
            Button(L10n.t("删除", "Delete", isEnglish: en), role: .destructive) {
                if let preset = presetPendingDeletion {
                    store.config.watermark_presets.removeAll { $0.id == preset.id }
                }
                presetPendingDeletion = nil
            }
        } message: {
            Text(L10n.t("当前的水印设置不受影响。", "The current watermark stays as it is.", isEnglish: en))
        }
        .alert(
            L10n.t("重命名预设", "Rename Preset", isEnglish: en),
            isPresented: Binding(
                get: { presetBeingRenamed != nil },
                set: { if !$0 { presetBeingRenamed = nil } }
            )
        ) {
            TextField(L10n.t("预设名称", "Preset name", isEnglish: en), text: $renamingPresetName)
            Button(L10n.t("取消", "Cancel", isEnglish: en), role: .cancel) {}
            Button(L10n.t("重命名", "Rename", isEnglish: en)) {
                let name = renamingPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
                // Left as it was, a built-in name goes on following the language.
                if let preset = presetBeingRenamed, !name.isEmpty, name != preset.displayName(isEnglish: en),
                   let index = store.config.watermark_presets.firstIndex(where: { $0.id == preset.id }) {
                    store.config.watermark_presets[index].name = name
                }
                presetBeingRenamed = nil
            }
        }
    }

    /// Whether the watermark is set exactly as `preset` sets it.
    private func watermarkMatches(_ preset: WatermarkPreset) -> Bool {
        let c = store.config
        return c.watermark_text == preset.text
            && c.watermark_position == preset.position
            && c.watermark_opacity == preset.opacity
            && c.watermark_font_size == preset.font_size
            && c.watermark_color == preset.color
            && c.watermark_angle == preset.angle
    }

    // MARK: - 5. Recording Page

    private var recordPage: some View {
        Form {
            Section {
                Picker(L10n.t("格式", "Format", isEnglish: en), selection: $store.config.record_format) {
                    ForEach(RecordFormat.allCases) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }
                .pickerStyle(.segmented)
                .settingAnchor(.recordFormat, highlighted: highlightedAnchors)

                // Shows the nearest rate the format offers without storing it, so trying GIF and
                // going back to MP4 keeps 60 fps.
                Picker(L10n.t("帧率", "Frame rate", isEnglish: en), selection: Binding(
                    get: { store.config.record_format.supportedFrameRate(store.config.record_fps) },
                    set: { store.config.record_fps = $0 }
                )) {
                    ForEach(store.config.record_format.frameRates, id: \.self) { rate in
                        Text("\(rate) fps").tag(rate)
                    }
                }
                .settingAnchor(.frameRate, highlighted: highlightedAnchors)

                Group {
                    Toggle(L10n.t("录制系统声音", "Record system audio", isEnglish: en), isOn: $store.config.record_system_audio)
                    Toggle(L10n.t("录制麦克风", "Record microphone", isEnglish: en), isOn: $store.config.record_microphone)
                }
                .disabled(store.config.record_format == .gif)
                .settingAnchor(.recordAudio, highlighted: highlightedAnchors)

                Toggle(L10n.t("摄像头画中画", "Camera picture-in-picture", isEnglish: en), isOn: $store.config.record_camera_pip)
                    .settingAnchor(.camera, highlighted: highlightedAnchors)
                Toggle(
                    AppDistribution.supportsGlobalKeystrokeMonitoring
                        ? L10n.t("显示按键与点击", "Show keystrokes and clicks", isEnglish: en)
                        : L10n.t("显示点击波纹", "Show click highlights", isEnglish: en),
                    isOn: $store.config.record_input_highlights
                )
                    .settingAnchor(.inputHighlights, highlighted: highlightedAnchors)
                Toggle(L10n.t("录制鼠标光标", "Record mouse cursor", isEnglish: en), isOn: $store.config.record_show_cursor)
                    .settingAnchor(.recordCursor, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("默认参数", "Defaults", isEnglish: en))
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.config.record_format == .gif
                        ? L10n.t("GIF 不含声音，帧率最高 30 fps。录制前仍可在悬浮条里调整。", "GIF has no audio and goes up to 30 fps. You can still adjust these in the floating bar before recording.", isEnglish: en)
                        : L10n.t("录制前仍可在悬浮条里调整。", "You can still adjust these in the floating bar before recording.", isEnglish: en))
                    settingLink(L10n.t("录屏保存位置…", "Where recordings are saved…", isEnglish: en), to: .recordSaveLocation)
                }
            }

            Section {
                Picker(L10n.t("视频画质", "Video quality", isEnglish: en), selection: $store.config.record_quality) {
                    ForEach(RecordQuality.allCases) { quality in
                        Text(quality.displayName(isEnglish: en)).tag(quality)
                    }
                }
                .disabled(store.config.record_format == .gif)
                .settingAnchor(.videoQuality, highlighted: highlightedAnchors)

                Picker(L10n.t("分辨率", "Resolution", isEnglish: en), selection: $store.config.record_retina) {
                    Text(L10n.t("Retina 原始分辨率", "Full Retina", isEnglish: en)).tag(true)
                    Text(L10n.t("标准（1 倍）", "Standard (1×)", isEnglish: en)).tag(false)
                }
                .settingAnchor(.resolution, highlighted: highlightedAnchors)

                Picker(L10n.t("GIF 最大宽度", "GIF maximum width", isEnglish: en), selection: $store.config.record_gif_max_width) {
                    ForEach(PickerChoices.presets([480, 640, 960, 1280], including: store.config.record_gif_max_width), id: \.self) { width in
                        Text("\(width) px").tag(width)
                    }
                }
                .disabled(store.config.record_format != .gif)
                .settingAnchor(.gifWidth, highlighted: highlightedAnchors)

                Picker(L10n.t("开始前倒计时", "Countdown", isEnglish: en), selection: $store.config.record_countdown_seconds) {
                    ForEach(PickerChoices.presets([0, 3, 5], including: store.config.record_countdown_seconds), id: \.self) { seconds in
                        Text(seconds <= 0
                             ? L10n.t("不倒计时", "None", isEnglish: en)
                             : L10n.t("\(seconds) 秒", "\(seconds) sec", isEnglish: en))
                            .tag(seconds)
                    }
                }
                .settingAnchor(.countdown, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("画质", "Quality", isEnglish: en))
            } footer: {
                Text(
                    (store.config.record_format == .gif
                        ? L10n.t("视频画质只用于 MP4 和 MOV。", "Video quality applies to MP4 and MOV only. ", isEnglish: en)
                        : L10n.t("GIF 最大宽度只用于 GIF。", "GIF maximum width applies to GIF only. ", isEnglish: en))
                    + L10n.t(
                        "“标准（1 倍）”和“小文件”能明显减小文件体积，适合发给别人；画面里的小字会没那么清晰。",
                        "Standard (1×) and Small File make much smaller files, good for sharing; small text looks less sharp.",
                        isEnglish: en
                    )
                )
            }

        }
        .formStyle(.grouped)
    }

    // MARK: - 6. Beautify Page (corners, shadow, device frames, watermark)

    private var beautifyPage: some View {
        // The sample stays above the settings rather than scrolling away with them, so a backdrop
        // or watermark change further down is seen as it is made.
        VStack(spacing: 0) {
            beautifyPreviewBar
            Divider()
            beautifyForm
        }
    }

    /// The sample window above the Beautify settings; it can be folded to give the page more room.
    private var beautifyPreviewBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L10n.t("预览", "Preview", isEnglish: en))
                    .font(.system(size: 12, weight: .semibold))
                Text(L10n.t("示例窗口，随下面的设置实时更新", "A sample window, updated as you change the settings below", isEnglish: en))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                Button(showsBeautifyPreview ? L10n.t("隐藏", "Hide", isEnglish: en) : L10n.t("显示", "Show", isEnglish: en)) {
                    withAnimation(.easeOut(duration: 0.18)) { showsBeautifyPreview.toggle() }
                }
                .controlSize(.small)
            }
            if showsBeautifyPreview {
                BeautifyPreviewView(config: store.config, isEnglish: en)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private var beautifyForm: some View {
        Form {

            // Rounded corners and window shadow: the beautifying applied to every capture that is
            // not put in a device frame.
            Section {
                Toggle(isOn: $store.config.auto_round_corners) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("圆角", "Rounded corners", isEnglish: en))
                        Text(L10n.t(
                            "点选窗口截图时始终沿窗口自身的圆角裁切；打开后，框选区域也切成圆角。",
                            "Window captures always follow the window’s own corners. Turn this on to round area captures too.",
                            isEnglish: en
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .settingAnchor(.corners, highlighted: highlightedAnchors)
                if store.config.auto_round_corners {
                    sliderRow(
                        title: L10n.t("半径", "Radius", isEnglish: en),
                        value: Binding(
                            get: { Double(store.config.corner_radius_px) },
                            set: { store.config.corner_radius_px = UInt32($0.rounded()) }
                        ),
                        range: 4...48,
                        readout: "\(store.config.corner_radius_px) px"
                    )
                }

                Toggle(isOn: $store.config.add_shadow) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("窗口截图加阴影", "Shadow on window captures", isEnglish: en))
                        Text(L10n.t(
                            "点选窗口截图时加上 macOS 风格的阴影；框选区域保持原尺寸，不加透明边。",
                            "Window captures get a macOS-style shadow. Area captures keep their exact size, with no transparent margin.",
                            isEnglish: en
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .settingAnchor(.shadow, highlighted: highlightedAnchors)
                if store.config.add_shadow {
                    sliderRow(
                        title: L10n.t("大小", "Size", isEnglish: en),
                        value: Binding(
                            get: { Double(store.config.shadow_size_px) },
                            set: { store.config.shadow_size_px = UInt32($0.rounded()) }
                        ),
                        range: 4...40,
                        readout: "\(store.config.shadow_size_px) px"
                    )
                }
            } header: {
                Text(L10n.t("圆角与阴影", "Corners and Shadow", isEnglish: en))
            } footer: {
                Text(L10n.t("用于不加外壳的截图。", "For captures without a device frame.", isEnglish: en))
            }

            Section {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3),
                    spacing: 14
                ) {
                    ForEach(DeviceFrameStyle.allCases) { style in
                        deviceMockupCard(style: style)
                    }
                }
                .padding(.vertical, 4)
                .settingAnchor(.deviceFrame, highlighted: highlightedAnchors)

                Toggle(
                    captureKey.isEmpty
                        ? L10n.t("普通截图也加外壳", "Also frame regular captures", isEnglish: en)
                        : L10n.t("普通截图（\(captureKey)）也加外壳", "Also frame regular captures (\(captureKey))", isEnglish: en),
                    isOn: $store.config.beautify_enabled
                )

                // Only Frame Clipboard Image uses this: a capture is copied or saved with the toolbar's
                // Copy and Save, framed or not.
                Picker(L10n.t("剪贴板图片加壳后", "Framed clipboard images go to", isEnglish: en), selection: $store.config.beautify_output_mode) {
                    ForEach(BeautifyOutputMode.allCases) { mode in
                        Text(mode.displayName(isEnglish: en)).tag(mode)
                    }
                }
            } header: {
                Text(L10n.t("外壳", "Frame", isEnglish: en))
            } footer: {
                Text(L10n.t(
                    "MacBook、iMac、Studio Display、iPhone、iPad 或 macOS 窗口。截图工具栏里的 ✨ 也能开关外壳。",
                    "MacBook, iMac, Studio Display, iPhone, iPad, or a macOS window. The ✨ button in the capture toolbar also turns frames on or off.",
                    isEnglish: en
                ))
            }

            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(BeautifyPreset.allCases) { preset in
                            backdropSwatchButton(preset: preset)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .settingAnchor(.backdrop, highlighted: highlightedAnchors)
                sliderRow(
                    title: L10n.t("边距", "Padding", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.beautify_padding_px) },
                        set: { store.config.beautify_padding_px = UInt32($0.rounded()) }
                    ),
                    range: 16...120,
                    readout: "\(store.config.beautify_padding_px) px"
                )
            } header: {
                Text(L10n.t("背景", "Backdrop", isEnglish: en))
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.t("透明或渐变背景，放在外壳后面。", "Transparent or a gradient, behind the frame.", isEnglish: en))
                    Spacer()
                    Button(L10n.t("给剪贴板图片加壳", "Frame Clipboard Image", isEnglish: en), action: onBeautifyClipboard)
                        .controlSize(.small)
                    Button(L10n.t("加壳截图", "Capture with Frame", isEnglish: en), action: onTriggerBeautifyCapture)
                        .controlSize(.small)
                }
            }

            watermarkSection
        }
        .formStyle(.grouped)
    }

    /// White in light mode. In dark mode a mid gray: light enough for the near-black bezels of the
    /// thumbnails to stand out, without a row of bright white cards in a dark window.
    private static let mockupCardBackground = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 0.34, alpha: 1)
            : NSColor.white
    })

    private func deviceMockupCard(style: DeviceFrameStyle) -> some View {
        let selected = store.config.beautify_frame_style == style
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                store.config.beautify_frame_style = style
            }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Self.mockupCardBackground)
                        .frame(height: 92)
                        .overlay(
                            DeviceMockupThumbnail(style: style)
                                .padding(.horizontal, 8)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(selected ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: selected ? 2.4 : 1)
                        )
                        .shadow(color: selected ? Color.accentColor.opacity(0.22) : Color.black.opacity(0.07), radius: selected ? 8 : 4, y: 2)

                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(6)
                    }
                }

                Text(style.displayName(isEnglish: en))
                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func backdropSwatchButton(preset: BeautifyPreset) -> some View {
        let selected = store.config.beautify_preset == preset
        return Button {
            store.config.beautify_preset = preset
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    if preset.isTransparent {
                        checkerboardSwatch
                    } else {
                        LinearGradient(
                            colors: preset.swiftUIColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
                .frame(width: 54, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(selected ? Color.accentColor : Color.primary.opacity(0.16), lineWidth: selected ? 2.4 : 0.8)
                )
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)

                Text(preset.displayName(isEnglish: en))
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var checkerboardSwatch: some View {
        Canvas { context, size in
            let cell: CGFloat = 6
            let cols = Int(ceil(size.width / cell))
            let rows = Int(ceil(size.height / cell))
            for r in 0..<rows {
                for c in 0..<cols {
                    let isLight = (r + c) % 2 == 0
                    let rect = CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)
                    context.fill(Path(rect), with: .color(isLight ? Color.white : Color(white: 0.84)))
                }
            }
        }
    }

    // MARK: - 7. Annotation Page

    private var annotationPage: some View {
        Form {
            Section {
                annotationColorRow
                    .settingAnchor(.annotationColor, highlighted: highlightedAnchors)

                sliderRow(
                    title: L10n.t("线宽", "Stroke width", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.default_stroke_width) },
                        set: { store.config.default_stroke_width = Float($0.rounded()) }
                    ),
                    range: Double(AnnotationStyleMemory.strokeWidthRange.lowerBound)...Double(AnnotationStyleMemory.strokeWidthRange.upperBound),
                    readout: String(format: "%.0f px", store.config.default_stroke_width)
                )
                .settingAnchor(.strokeWidth, highlighted: highlightedAnchors)

                HStack {
                    Text(L10n.t("预览", "Preview", isEnglish: en))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Capsule()
                        .fill(Color(nsColor: store.config.default_annotation_color.nsColor))
                        .overlay(Capsule().stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
                        .frame(width: 140, height: CGFloat(store.config.default_stroke_width))
                }
                .frame(height: 22)

                sliderRow(
                    title: L10n.t("文字字号", "Text size", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.default_font_size) },
                        set: { store.config.default_font_size = Float($0.rounded()) }
                    ),
                    range: Double(AnnotationStyleMemory.fontSizeRange.lowerBound)...Double(AnnotationStyleMemory.fontSizeRange.upperBound),
                    readout: "\(Int(store.config.default_font_size.rounded())) pt"
                )
                .settingAnchor(.textSize, highlighted: highlightedAnchors)

                Picker(L10n.t("打码方式", "Redaction style", isEnglish: en), selection: $store.config.default_mosaic_mode) {
                    Text(L10n.t("马赛克", "Mosaic", isEnglish: en)).tag(MosaicMode.pixelate)
                    Text(L10n.t("毛玻璃", "Frosted", isEnglish: en)).tag(MosaicMode.frostedGlass)
                }
                .pickerStyle(.segmented)
                .settingAnchor(.redaction, highlighted: highlightedAnchors)

                sliderRow(
                    title: L10n.t("打码强度", "Redaction strength", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.default_mosaic_block_size) },
                        set: { store.config.default_mosaic_block_size = UInt32($0.rounded()) }
                    ),
                    range: Double(AnnotationStyleMemory.mosaicBlockSizeRange.lowerBound)...Double(AnnotationStyleMemory.mosaicBlockSizeRange.upperBound),
                    readout: "\(store.config.default_mosaic_block_size)"
                )
            } header: {
                Text(L10n.t("默认样式", "Default Style", isEnglish: en))
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.t("标注时滚动滚轮，可调粗细、字号、打码大小、表情大小和聚光灯的变暗程度。", "While annotating, scroll to adjust the width, font size, redaction size, stamp size, or spotlight dim.", isEnglish: en))
                    settingLink(L10n.t("标注按键…", "Annotation keys…", isEnglish: en), to: .fixedKeys)
                }
            }

            Section {
                toolDefaultsEditor
                    .settingAnchor(.toolDefaults, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("各工具默认", "Per-Tool Defaults", isEnglish: en))
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.t(
                        "没单独设置的工具用上面的默认颜色和线宽。",
                        "A tool not set here uses the default color and width above.",
                        isEnglish: en
                    ))
                    if store.config.annotation_tool_defaults != .builtInDefaults {
                        Button(L10n.t("全部恢复初始设置", "Reset All Tools", isEnglish: en)) {
                            // Every tool's own color and width go at once, so the change can be undone.
                            let previous = store.config.annotation_tool_defaults
                            store.config.annotation_tool_defaults = .builtInDefaults
                            showNotice(L10n.t("各工具已恢复初始设置", "Every tool is back to its initial style", isEnglish: en), undo: { [store] in
                                store.config.annotation_tool_defaults = previous
                            })
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                        .help(L10n.t("高亮回到黄色、放大镜回到白色边框，其他工具跟随默认样式", "Highlights go back to yellow and magnifiers to a white border; other tools follow the default style", isEnglish: en))
                    }
                }
            }

            Section {
                Toggle(isOn: $store.config.remember_annotation_style) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("记住上次使用的样式", "Remember the last style", isEnglish: en))
                        Text(L10n.t(
                            "下次截图沿用上次的颜色和大小，每个工具各记各的，重启后也保留。修改上面的默认样式或各工具默认后，从新的默认开始。",
                            "The next capture starts with the colors and sizes you used last, each tool its own, also after a relaunch. Changing a default above, or a tool’s own, starts from the new defaults.",
                            isEnglish: en
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .settingAnchor(.rememberStyle, highlighted: highlightedAnchors)
            }

            Section {
                annotationToolToggles
                    .settingAnchor(.annotationTools, highlighted: highlightedAnchors)

                Picker(L10n.t("工具栏外观", "Toolbar appearance", isEnglish: en), selection: $store.config.floating_bar_appearance) {
                    ForEach(FloatingBarAppearance.allCases) { appearance in
                        Text(appearance.displayName(isEnglish: en)).tag(appearance)
                    }
                }
                .pickerStyle(.segmented)
                .settingAnchor(.barAppearance, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("工具栏", "Toolbar", isEnglish: en))
            } footer: {
                Text(L10n.t(
                    "未勾选的工具收进工具栏的“更多工具”按钮里，按键照样可用。外观作用于截图和贴图的工具栏，下次截图起生效。",
                    "Unchecked tools move into the toolbar's More Tools button; their keys still work. The appearance applies to the capture and pin toolbars from the next capture.",
                    isEnglish: en
                ))
            }

        }
        .formStyle(.grouped)
    }

    /// One checkbox per annotation tool, in toolbar order: checked tools are on the toolbar.
    private var annotationToolToggles: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("工具栏上的工具", "Tools on the toolbar", isEnglish: en))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(AnnotationToolKind.customizable) { tool in
                    Toggle(isOn: Binding(
                        get: { !store.config.hiddenAnnotationTools.contains(tool) },
                        set: { shown in
                            var hidden = store.config.hiddenAnnotationTools
                            if shown { hidden.remove(tool) } else { hidden.insert(tool) }
                            store.config.hiddenAnnotationTools = hidden
                        }
                    )) {
                        HStack(spacing: 5) {
                            Image(systemName: tool.symbolName)
                                .frame(width: 16)
                            Text(tool.displayName(isEnglish: en))
                            Text(tool.shortcutKey)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            }
        }
    }

    /// One tool's own default color and width: pick the tool, then its color (or *Default*, the
    /// color above) and its width (or the width above).
    private var toolDefaultsEditor: some View {
        let tool = styleDefaultsTool
        let layout = AnnotationOptionsLayout(tool: tool)
        let defaults = store.config.annotation_tool_defaults
        let ownColor = defaults.colors[tool.rawValue]
        let ownWidth = defaults.strokeWidths[tool.rawValue]
        return VStack(alignment: .leading, spacing: 10) {
            Picker(L10n.t("工具", "Tool", isEnglish: en), selection: $styleDefaultsTool) {
                ForEach(ToolStyleMemory.styledTools) { item in
                    let isSet = defaults.colors[item.rawValue] != nil || defaults.strokeWidths[item.rawValue] != nil
                    Label(
                        item.displayName(isEnglish: en) + (isSet ? L10n.t("（已设置）", " (set)", isEnglish: en) : ""),
                        systemImage: item.symbolName
                    )
                    .tag(item)
                }
            }

            if layout.showsPalette {
                HStack(spacing: 6) {
                    Text(L10n.t("颜色", "Color", isEnglish: en))
                    Spacer()
                    Button {
                        store.config.annotation_tool_defaults.colors[tool.rawValue] = nil
                    } label: {
                        Text(L10n.t("默认", "Default", isEnglish: en))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(ownColor == nil ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12))
                            )
                            .overlay(Capsule().stroke(ownColor == nil ? Color.accentColor : Color.clear, lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("用上面的默认颜色", "Use the default color above", isEnglish: en))
                    .accessibilityAddTraits(ownColor == nil ? .isSelected : [])
                    ForEach(Array(FfiRgbaColor.annotationPalette.enumerated()), id: \.offset) { _, col in
                        let selected = ownColor == col
                        Button {
                            store.config.annotation_tool_defaults.colors[tool.rawValue] = col
                        } label: {
                            Circle()
                                .fill(Color(nsColor: col.nsColor))
                                .frame(width: 17, height: 17)
                                .overlay(
                                    Circle()
                                        .stroke(selected ? Color.accentColor : Color.primary.opacity(0.22), lineWidth: selected ? 2.2 : 1)
                                        .padding(selected ? -2 : 0)
                                )
                        }
                        .buttonStyle(.plain)
                        .iconHelp(col.paletteName ?? "")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                    ColorPicker(
                        "",
                        selection: Binding(
                            get: { Color(nsColor: (ownColor ?? store.config.default_annotation_color).nsColor) },
                            set: { newValue in
                                if let color = FfiRgbaColor(opaque: NSColor(newValue)) {
                                    store.config.annotation_tool_defaults.colors[tool.rawValue] = color
                                }
                            }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .help(L10n.t("自定义颜色…", "Custom Color…", isEnglish: en))
                }
            }

            if layout.showsStrokeWidth {
                let range = AnnotationStyleMemory.strokeWidthRange
                let width = ownWidth ?? store.config.default_stroke_width
                HStack(spacing: 12) {
                    Text(L10n.t("线宽", "Stroke width", isEnglish: en))
                    Spacer()
                    if ownWidth != nil {
                        Button(L10n.t("用默认", "Use Default", isEnglish: en)) {
                            store.config.annotation_tool_defaults.strokeWidths[tool.rawValue] = nil
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                        .help(L10n.t("用上面的默认线宽", "Use the default width above", isEnglish: en))
                    }
                    Slider(
                        value: Binding(
                            get: { Double(width) },
                            set: { store.config.annotation_tool_defaults.strokeWidths[tool.rawValue] = Float($0.rounded()) }
                        ),
                        in: Double(range.lowerBound)...Double(range.upperBound)
                    )
                    .frame(width: 176)
                    Text(ownWidth == nil
                         ? L10n.t("默认", "Default", isEnglish: en)
                         : String(format: "%.0f px", width))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .trailing)
                }
            }

            HStack {
                Text(L10n.t("预览", "Preview", isEnglish: en))
                    .foregroundStyle(.secondary)
                Spacer()
                let color = layout.showsPalette ? (ownColor ?? store.config.default_annotation_color) : store.config.default_annotation_color
                let previewWidth = layout.showsStrokeWidth ? CGFloat(ownWidth ?? store.config.default_stroke_width) : 8
                Capsule()
                    .fill(Color(nsColor: color.nsColor).opacity(tool == .highlight ? 0.45 : 1))
                    .overlay(Capsule().stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
                    .frame(width: 140, height: previewWidth)
            }
            .frame(height: 22)
        }
    }

    /// The default annotation color: the toolbar's palette, plus any other color.
    private var annotationColorRow: some View {
        HStack(spacing: 6) {
            Text(L10n.t("颜色", "Color", isEnglish: en))
            Spacer()
            ForEach(Array(FfiRgbaColor.annotationPalette.enumerated()), id: \.offset) { _, col in
                let selected = store.config.default_annotation_color == col
                Button {
                    store.config.default_annotation_color = col
                } label: {
                    Circle()
                        .fill(Color(nsColor: col.nsColor))
                        .frame(width: 17, height: 17)
                        .overlay(
                            Circle()
                                .stroke(selected ? Color.accentColor : Color.primary.opacity(0.22), lineWidth: selected ? 2.2 : 1)
                                .padding(selected ? -2 : 0)
                        )
                }
                .buttonStyle(.plain)
                .iconHelp(col.paletteName ?? "")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            ColorPicker(
                "",
                selection: Binding(
                    get: { Color(nsColor: store.config.default_annotation_color.nsColor) },
                    set: { newValue in
                        if let color = FfiRgbaColor(opaque: NSColor(newValue)) {
                            store.config.default_annotation_color = color
                        }
                    }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
            .help(L10n.t("自定义颜色…", "Custom Color…", isEnglish: en))
        }
    }

    // MARK: - 8. Pin Page

    private var pinPage: some View {
        Form {
            Section {
                sliderRow(
                    title: L10n.t("不透明度", "Opacity", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.pin_default_opacity) },
                        // In steps of 5%, like the other percentages on these pages.
                        set: { store.config.pin_default_opacity = Float(($0 * 20).rounded() / 20) }
                    ),
                    range: 0.2...1.0,
                    readout: "\(Int((store.config.pin_default_opacity * 100).rounded()))%"
                )
                .settingAnchor(.pinOpacity, highlighted: highlightedAnchors)

                HStack {
                    Text(L10n.t("预览", "Preview", isEnglish: en))
                        .foregroundStyle(.secondary)
                    Spacer()
                    pinOpacityPreview
                }

                Toggle(L10n.t("双击关闭贴图", "Double-click closes a pin", isEnglish: en), isOn: $store.config.pin_double_click_closes)
                    .settingAnchor(.pinDoubleClick, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("默认参数", "Defaults", isEnglish: en))
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.t(
                        "贴图在所有桌面和全屏应用中置顶。误关的贴图可以从菜单栏的“重新打开关闭的贴图”找回。",
                        "Pins stay on top in every Space and full-screen app. A pin closed by mistake comes back with Reopen Closed Pin in the menu bar menu.",
                        isEnglish: en
                    ))
                    settingLink(L10n.t("贴图按键…", "Pin keys…", isEnglish: en), to: .fixedKeys)
                }
            }

        }
        .formStyle(.grouped)
    }

    /// A pin as it looks on screen: a small capture, with its shadow, over a window behind it, at
    /// the chosen opacity, so the window shows through as it will.
    private var pinOpacityPreview: some View {
        let opacity = Double(store.config.pin_default_opacity)
        return ZStack {
            // What the pin floats over: a window with a few lines of text.
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor))
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach([0.9, 0.7, 0.85, 0.55], id: \.self) { width in
                            Capsule()
                                .fill(Color.secondary.opacity(0.35))
                                .frame(width: 150 * width, height: 4)
                        }
                    }
                    .padding(10)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
                )
            // The pin: a capture of something colorful.
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    Image(systemName: "photo")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                )
                .frame(width: 70, height: 42)
                .shadow(color: .black.opacity(0.3 * opacity), radius: 5, y: 2)
                .opacity(opacity)
                .offset(x: 28, y: 6)
        }
        .frame(width: 170, height: 64)
        .accessibilityHidden(true)
    }

    // MARK: - Before Selecting (part of the Hotkeys page): color picker and multi-window keys

    private var colorPickerSection: some View {
        Section {
            colorShortcutRow(
                title: L10n.t("复制 HEX", "Copy HEX", isEnglish: en),
                example: "#3898FF",
                swatch: Color(red: 56/255, green: 152/255, blue: 1.0),
                key: "H / C"
            )
            colorShortcutRow(
                title: L10n.t("复制 HEX（不带 #）", "Copy HEX (no #)", isEnglish: en),
                example: "3898FF",
                swatch: Color(red: 56/255, green: 152/255, blue: 1.0),
                key: "⇧H"
            )
            colorShortcutRow(
                title: L10n.t("复制 RGB", "Copy RGB", isEnglish: en),
                example: "rgb(56, 152, 255)",
                swatch: Color(red: 56/255, green: 152/255, blue: 1.0),
                key: "R"
            )
            shortcutRow(
                title: L10n.t("多窗口截图", "Multi-Window Capture", isEnglish: en),
                subtitle: L10n.t("按住 ⇧ 依次点击窗口", "Hold ⇧ and click each window", isEnglish: en),
                key: L10n.t("⇧ + 点击", "⇧ + Click", isEnglish: en)
            )
        } header: {
            Text(L10n.t("框选前", "Before Selecting", isEnglish: en))
        } footer: {
            Text(L10n.t("按 \(captureKey) 后对准像素，按 H、⇧H 或 R 复制颜色；截图不会结束，可以接着复制别处，按 Esc 退出。", "Press \(captureKey), point at a pixel, then press H, ⇧H, or R to copy its color. The capture stays open for more; Esc leaves.", isEnglish: en))
        }
    }

    // MARK: - 9. General Page

    private var generalPage: some View {
        Form {
            Section {
                Toggle(L10n.t("登录时启动", "Open at login", isEnglish: en), isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                .settingAnchor(.login, highlighted: highlightedAnchors)
                if launchAtLoginNeedsApproval {
                    HStack {
                        Text(L10n.t("需要在“系统设置 › 通用 › 登录项”中允许 myShot。", "Allow myShot in System Settings › General › Login Items.", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(L10n.t("打开登录项", "Open Login Items", isEnglish: en)) {
                            LaunchAtLoginService.openLoginItemsSettings()
                        }
                        .controlSize(.small)
                    }
                }
                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Toggle(isOn: Binding(
                    get: { store.config.hide_menu_bar_icon },
                    set: { hide in
                        // Hiding takes away the usual way back here, so it is confirmed first.
                        if hide {
                            showHideMenuBarIconConfirm = true
                        } else {
                            store.config.hide_menu_bar_icon = false
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("隐藏菜单栏图标", "Hide menu bar icon", isEnglish: en))
                        Text(L10n.t("快捷键照常可用。要回到设置，从访达或聚焦搜索再次打开 myShot。", "Hotkeys keep working. To get back to Settings, open myShot again from Finder or Spotlight.", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .alert(
                    L10n.t("隐藏菜单栏图标？", "Hide the Menu Bar Icon?", isEnglish: en),
                    isPresented: $showHideMenuBarIconConfirm
                ) {
                    Button(L10n.t("取消", "Cancel", isEnglish: en), role: .cancel) {}
                    Button(L10n.t("隐藏", "Hide", isEnglish: en)) {
                        store.config.hide_menu_bar_icon = true
                    }
                } message: {
                    Text(L10n.t(
                        "快捷键照常可用，录屏时图标会临时出现。之后要回到设置，请在访达或聚焦搜索中再次打开 myShot。",
                        "Hotkeys keep working, and the icon shows while recording. To get back to Settings later, open myShot again from Finder or Spotlight.",
                        isEnglish: en
                    ))
                }
                .settingAnchor(.menuBarIcon, highlighted: highlightedAnchors)
                HStack {
                    Text(L10n.t("欢迎窗口", "Welcome window", isEnglish: en))
                    Spacer()
                    Button(L10n.t("显示…", "Show…", isEnglish: en), action: onShowWelcome)
                        .controlSize(.small)
                }
                .settingAnchor(.welcome, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("启动", "Startup", isEnglish: en))
            }
            .onAppear { refreshSystemState() }

            Section {
                Picker(L10n.t("语言", "Language", isEnglish: en), selection: $store.config.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName(isEnglish: en)).tag(lang)
                    }
                }
                .settingAnchor(.language, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("语言", "Language", isEnglish: en))
            } footer: {
                Text(L10n.t("切换后立即生效。", "Takes effect immediately.", isEnglish: en))
            }

            Section {
                permissionRow(
                    title: L10n.t("屏幕录制", "Screen Recording", isEnglish: en),
                    detail: L10n.t("必需：截图、长截图和录屏", "Required for capturing and recording", isEnglish: en),
                    state: store.hasScreenPermission ? .granted : .denied,
                    isRequired: true,
                    openSettings: onOpenScreenPermission
                )
                .settingAnchor(.permissions, highlighted: highlightedAnchors)
                if AppDistribution.supportsAutoScrollCapture {
                    permissionRow(
                        title: L10n.t("辅助功能", "Accessibility", isEnglish: en),
                        detail: L10n.t("可选：长截图自动滚动", "Optional: Auto-Scroll", isEnglish: en),
                        state: optionalPermissions.accessibility ? .granted : .denied,
                        openSettings: { openPrivacyPane("Privacy_Accessibility") }
                    )
                }
                if AppDistribution.supportsGlobalKeystrokeMonitoring {
                    permissionRow(
                        title: L10n.t("输入监控", "Input Monitoring", isEnglish: en),
                        detail: L10n.t("可选：录屏时显示按键", "Optional: keystroke highlights while recording", isEnglish: en),
                        state: optionalPermissions.inputMonitoring ? .granted : .denied,
                        request: {
                            RecordInputHighlightController.requestInputMonitoringPermission()
                            optionalPermissions = OptionalPermissions.current()
                        },
                        openSettings: { openPrivacyPane("Privacy_ListenEvent") }
                    )
                }
                permissionRow(
                    title: L10n.t("麦克风", "Microphone", isEnglish: en),
                    detail: L10n.t("可选：录屏时录制麦克风", "Optional: recording with the microphone", isEnglish: en),
                    state: PermissionState(optionalPermissions.microphone),
                    request: { requestCaptureAccess(for: .audio) },
                    openSettings: { openPrivacyPane("Privacy_Microphone") }
                )
                permissionRow(
                    title: L10n.t("摄像头", "Camera", isEnglish: en),
                    detail: L10n.t("可选：录屏时的摄像头画中画", "Optional: camera picture-in-picture", isEnglish: en),
                    state: PermissionState(optionalPermissions.camera),
                    request: { requestCaptureAccess(for: .video) },
                    openSettings: { openPrivacyPane("Privacy_Camera") }
                )
            } header: {
                Text(L10n.t("权限", "Permissions", isEnglish: en))
            } footer: {
                // macOS applies Screen Recording only to a new process; the button does what the
                // welcome window's does, instead of leaving the quitting and reopening to the user.
                if !store.hasScreenPermission {
                    if Self.canRelaunch {
                        HStack(alignment: .firstTextBaseline) {
                            Text(L10n.t(
                                "在系统设置中允许屏幕录制后，要重新打开 myShot 才会生效。",
                                "After you allow Screen Recording in System Settings, myShot needs to reopen for it to take effect.",
                                isEnglish: en
                            ))
                            Spacer()
                            Button(L10n.t("已允许，重新打开 myShot", "Allowed? Reopen myShot", isEnglish: en), action: onRelaunch)
                                .controlSize(.small)
                        }
                    } else {
                        Text(L10n.t(
                            "在系统设置中允许屏幕录制后，需要退出并重新打开 myShot 才会生效。",
                            "After allowing Screen Recording in System Settings, quit and reopen myShot for it to take effect.",
                            isEnglish: en
                        ))
                    }
                }
            }

            if AppDistribution.supportsInAppUpdateChecks {
                Section {
                    Toggle(isOn: $store.config.check_updates_automatically) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t("启动时检查更新", "Check for updates on launch", isEnglish: en))
                            Text(L10n.t("默认关闭。只在开启或手动检查时连接 GitHub，只发送版本号。", "Off by default. Connects to GitHub only when on or when you check manually, and sends only the app version.", isEnglish: en))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .settingAnchor(.updates, highlighted: highlightedAnchors)

                    HStack(spacing: 10) {
                        updateStatusView
                        Spacer()
                        if case .updateAvailable(let release) = updateChecker.status {
                            Button(L10n.t("下载 \(release.tagName)", "Download \(release.tagName)", isEnglish: en)) {
                                updateChecker.openDownloadPage(for: release)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        Button(L10n.t("检查更新", "Check Now", isEnglish: en), action: onCheckForUpdates)
                            .controlSize(.small)
                            .disabled(updateChecker.status == .checking)
                    }
                } header: {
                    Text(L10n.t("更新", "Updates", isEnglish: en))
                }
            }

            // What stays on the Mac: worth knowing once, not what this page is opened for, so it
            // comes after the settings.
            Section {
                privacyRow("person.crop.circle.badge.xmark", L10n.t("不需要账号，没有遥测。", "No account, no telemetry.", isEnglish: en))
                    .settingAnchor(.privacy, highlighted: highlightedAnchors)
                privacyRow("desktopcomputer", L10n.t("截图、录屏、文字识别都在本机完成。", "Capture, recording, and text recognition run on your Mac.", isEnglish: en))
                privacyRow(
                    "network",
                    AppDistribution.supportsInAppUpdateChecks
                        ? L10n.t("唯一的网络请求是检查更新，默认关闭。", "The only network request is the update check, which is off by default.", isEnglish: en)
                        : L10n.t("不发起任何网络请求，完全离线运行。", "Makes no network requests — works completely offline.", isEnglish: en)
                )
                privacyRow("internaldrive", L10n.t("截图历史只存在本机，可随时清空。", "History stays on your Mac and can be cleared anytime.", isEnglish: en))

                HStack(spacing: 8) {
                    Spacer()
                    Button(L10n.t("管理截图历史", "Manage History", isEnglish: en)) {
                        onOpenHistory()
                    }
                    .controlSize(.small)
                    Button(L10n.t("打开数据文件夹", "Open Data Folder", isEnglish: en)) {
                        openDataFolder()
                    }
                    .controlSize(.small)
                }
            } header: {
                Text(L10n.t("隐私", "Privacy", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 10. Advanced Page

    /// What only some people need: calling myShot from other tools, and the settings file itself.
    private var advancedPage: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("可通过 URL Scheme、快捷指令和 Raycast 调用：", "Call myShot from URL schemes, Shortcuts, or Raycast:", isEnglish: en))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(AutomationRouter.documentedEndpoints) { endpoint in
                        HStack(spacing: 8) {
                            Text(L10n.t(endpoint.zhTitle, endpoint.enTitle, isEnglish: en))
                                .font(.system(size: 12))
                            Spacer()
                            Text(endpoint.url)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(endpoint.url, forType: .string)
                                showNotice(L10n.t("已复制 \(endpoint.url)", "Copied \(endpoint.url)", isEnglish: en))
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 11))
                            }
                            .buttonStyle(.borderless)
                            .iconHelp(L10n.t("复制 URL", "Copy URL", isEnglish: en))
                        }
                    }
                }
                .padding(.vertical, 2)
                .settingAnchor(.automation, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("自动化", "Automation", isEnglish: en))
            } footer: {
                // The Raycast scripts are not in the app; a DMG or Homebrew install has no repository
                // folder to point at, so the folder is linked on GitHub.
                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.t(
                        "Raycast：下载脚本后，在 Raycast 的 Extensions › Script Commands 中添加所在文件夹。快捷指令：在“快捷指令” App 中搜索 myShot。",
                        "Raycast: download the scripts, then add their folder under Extensions › Script Commands in Raycast. Shortcuts: search for myShot in the Shortcuts app.",
                        isEnglish: en
                    ))
                    Spacer()
                    Link(L10n.t("Raycast 脚本", "Raycast Scripts", isEnglish: en), destination: Self.raycastScriptsURL)
                        .controlSize(.small)
                }
            }

            Section {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("设置文件", "Settings file", isEnglish: en))
                        Text(L10n.t("导出后可在另一台 Mac 上导入。", "Export it to import on another Mac.", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L10n.t("在访达中显示", "Show in Finder", isEnglish: en)) {
                        revealSettingsFile()
                    }
                    .controlSize(.small)
                    Button(L10n.t("导入…", "Import…", isEnglish: en)) {
                        importSettings()
                    }
                    .controlSize(.small)
                    Button(L10n.t("导出…", "Export…", isEnglish: en)) {
                        exportSettings()
                    }
                    .controlSize(.small)
                }
                .settingAnchor(.settingsFile, highlighted: highlightedAnchors)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("恢复默认设置", "Restore defaults", isEnglish: en))
                        Text(L10n.t(
                            "导入或恢复默认后可以撤销，原来的设置也会备份为 config.backup.json。",
                            "An import or a reset can be undone, and the settings it replaced are kept as config.backup.json.",
                            isEnglish: en
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button(L10n.t("恢复默认…", "Restore Defaults…", isEnglish: en), role: .destructive) {
                        showResetConfirm = true
                    }
                    .controlSize(.small)
                }
                .settingAnchor(.restoreDefaults, highlighted: highlightedAnchors)
            } header: {
                Text(L10n.t("设置文件", "Settings File", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 11. About Page (Open-Source Standard)

    private static let repositoryURL = URL(string: "https://github.com/xmllein/myShot")!
    private static let newIssueURL = URL(string: "https://github.com/xmllein/myShot/issues/new/choose")!
    private static let raycastScriptsURL = URL(string: "https://github.com/xmllein/myShot/tree/main/integrations/raycast")!

    private var aboutPage: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    if let appIcon = AppBrandIcon.appIcon() {
                        Image(nsImage: appIcon)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 76, height: 76)
                    } else {
                        Image(systemName: "viewfinder.circle.fill")
                            .font(.system(size: 58))
                            .foregroundStyle(Color.accentColor.gradient)
                    }
                    Text("myShot")
                        .font(.system(size: 24, weight: .bold))
                    Text(L10n.t(
                        "开源、本地运行的 macOS 截图工具",
                        "Open-source screenshot tool that runs locally on your Mac",
                        isEnglish: en
                    ))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                    HStack(spacing: 8) {
                        let appVersion = AppVersion.current
                        statusPill(text: "v\(appVersion)", color: .blue)
                        statusPill(text: L10n.t("默认不联网 · 无遥测", "Offline by default · No telemetry", isEnglish: en), color: .green)
                        statusPill(text: "MIT / Apache-2.0", color: .teal)
                    }
                    .padding(.top, 2)
                }
                .padding(.top, 10)

                // Open-source principles & tech stack
                // What stays on the Mac is told once, under General → Privacy.
                VStack(alignment: .leading, spacing: 12) {
                    aboutInfoRow(
                        icon: "cpu.fill",
                        color: .blue,
                        title: L10n.t("技术栈", "Tech Stack", isEnglish: en),
                        detail: "Swift 5.10 • SwiftUI • AppKit • ScreenCaptureKit • CoreImage • Vision • AVFoundation"
                    )
                    Divider()
                    aboutInfoRow(
                        icon: "doc.text.fill",
                        color: .purple,
                        title: L10n.t("开源许可", "License", isEnglish: en),
                        detail: L10n.t("MIT 与 Apache-2.0 双协议。", "Dual-licensed under MIT and Apache-2.0.", isEnglish: en)
                    )
                }
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Where the project lives; these open in the browser.
                HStack(spacing: 10) {
                    Link(destination: Self.repositoryURL) {
                        Label(L10n.t("源代码", "Source Code", isEnglish: en), systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    if AppDistribution.supportsInAppUpdateChecks {
                        Link(destination: UpdateCheckerService.releasesPageURL) {
                            Label(L10n.t("更新日志", "Release Notes", isEnglish: en), systemImage: "list.bullet.rectangle")
                        }
                    }
                    Link(destination: Self.newIssueURL) {
                        Label(L10n.t("反馈问题", "Report a Problem", isEnglish: en), systemImage: "exclamationmark.bubble")
                    }
                }
                .buttonStyle(.bordered)
                // Checking for updates lives in General → Updates, with its setting and status.
            }
            .padding(24)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Reusable UI Helpers

    @ViewBuilder
    private var updateStatusView: some View {
        switch updateChecker.status {
        case .idle:
            Text(L10n.t("当前版本：v\(updateChecker.currentVersionString)", "Current version: v\(updateChecker.currentVersionString)", isEnglish: en))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .checking:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(L10n.t("正在检查更新…", "Checking for updates…", isEnglish: en))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .upToDate(let current):
            statusPill(text: L10n.t("已是最新（v\(current)）", "Up to date (v\(current))", isEnglish: en), color: .green)
        case .updateAvailable(let release):
            statusPill(text: L10n.t("发现新版本 \(release.tagName)", "Update available: \(release.tagName)", isEnglish: en), color: .blue)
        case .failed(let message):
            Text(message)
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(1)
        }
    }

    private func statusPill(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.13), in: Capsule())
    }

    /// One permission: what it is for, whether it is allowed, and the way to allow it.
    private func permissionRow(
        title: String,
        detail: String,
        state: PermissionState,
        isRequired: Bool = false,
        request: (() -> Void)? = nil,
        openSettings: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            switch state {
            case .granted:
                statusPill(text: L10n.t("已允许", "Allowed", isEnglish: en), color: .green)
            case .notAsked:
                statusPill(text: L10n.t("未询问", "Not Asked", isEnglish: en), color: .secondary)
                Button(L10n.t("允许…", "Allow…", isEnglish: en)) { (request ?? openSettings)() }
                    .controlSize(.small)
            case .denied:
                // Only the permission captures need is a problem when missing; an optional one
                // that is off just means its feature is off, so it is not shown as a warning.
                if isRequired {
                    statusPill(text: L10n.t("未允许", "Not Allowed", isEnglish: en), color: .orange)
                } else {
                    statusPill(text: L10n.t("未开启", "Off", isEnglish: en), color: .secondary)
                }
                Button(L10n.t("打开系统设置…", "Open System Settings…", isEnglish: en), action: openSettings)
                    .controlSize(.small)
            }
        }
    }

    private func openPrivacyPane(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Asks macOS for the microphone or camera; the answer shows in the row at once.
    private func requestCaptureAccess(for mediaType: AVMediaType) {
        Task { @MainActor in
            _ = await AVCaptureDevice.requestAccess(for: mediaType)
            optionalPermissions = OptionalPermissions.current()
        }
    }

    /// Re-reads what may have been changed in System Settings while myShot was in the background.
    private func refreshSystemState() {
        store.refreshPermission()
        optionalPermissions = OptionalPermissions.current()
        refreshLaunchAtLogin()
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        readout: String
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
            Spacer()
            Slider(value: value, in: range)
                .frame(width: 176)
            Text(readout)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLoginService.setEnabled(enabled)
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = L10n.t(
                "无法更改登录项：\(error.localizedDescription)",
                "Couldn’t change Login Items: \(error.localizedDescription)",
                isEnglish: en
            )
        }
        refreshLaunchAtLogin()
    }

    /// Re-reads the system state: the user may have changed it in System Settings meanwhile.
    private func refreshLaunchAtLogin() {
        launchAtLogin = LaunchAtLoginService.isEnabled || LaunchAtLoginService.needsApproval
        launchAtLoginNeedsApproval = LaunchAtLoginService.needsApproval
    }

    private func hotkeyTableRow<Options: View>(_ action: HotkeyAction, @ViewBuilder options: () -> Options) -> some View {
        GridRow {
            Text(action.displayName(isEnglish: en))
            HotkeyRecorderField(
                spec: store.config.hotkeys[action],
                problem: hotkeyProblem(for: action),
                isEnglish: en,
                onChange: { store.config.hotkeys[action] = $0 },
                onRecordingChange: { store.onHotkeyRecordingChanged?($0) }
            )
            options()
        }
    }

    /// What is wrong with `action`'s hotkey (it does not work, or it costs a typed character), or
    /// nil when nothing is.
    private func hotkeyProblem(for action: HotkeyAction) -> String? {
        let hotkeys = store.config.hotkeys
        if HotkeyManager.duplicateActions(in: hotkeys).contains(action) {
            let others = HotkeyAction.allCases
                .filter { $0 != action && HotkeyDisplay.symbols(hotkeys[$0]) == HotkeyDisplay.symbols(hotkeys[action]) }
                .map { $0.displayName(isEnglish: en) }
                .joined(separator: L10n.t("、", ", ", isEnglish: en))
            return L10n.t("与「\(others)」重复", "Same as \(others)", isEnglish: en)
        }
        if store.failedHotkeys.contains(action) {
            return L10n.t("已被系统或其他应用占用，请换一个", "Taken by macOS or another app — pick another", isEnglish: en)
        }
        // It works, but costs a character the user may need to type. The default is not warned about.
        let isDefault = HotkeyDisplay.symbols(hotkeys[action]) == HotkeyDisplay.symbols(HotkeyConfigModel()[action])
        if !isDefault, HotkeyManager.takesTypedCharacter(hotkeys[action]) {
            return L10n.t(
                "⌥ 加字母或数字会让 å、ß 这类字符在所有应用里都打不出来，建议改用 ⌃ 或 ⌘",
                "⌥ with a letter or digit stops characters such as å and ß from being typed in any app; ⌃ or ⌘ is better",
                isEnglish: en
            )
        }
        return nil
    }

    private func tryButton(_ action: @escaping () -> Void) -> some View {
        Button(L10n.t("试一下", "Try", isEnglish: en), action: action)
            .controlSize(.small)
    }

    private func shortcutRow(title: String, subtitle: String? = nil, key: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            keyCap(key)
        }
    }

    private func colorShortcutRow(title: String, example: String, swatch: Color, key: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(swatch)
                .frame(width: 22, height: 22)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(Color.primary.opacity(0.15), lineWidth: 0.8)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(example)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            keyCap(key)
        }
    }

    private func aboutInfoRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(color)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func keyCap(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Color.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(Color.secondary.opacity(0.24), lineWidth: 0.7)
            )
    }

    private func applyWatermarkPreset(_ preset: WatermarkPreset) {
        store.config.watermark_enabled = true
        store.config.watermark_text = preset.text
        store.config.watermark_position = preset.position
        store.config.watermark_opacity = preset.opacity
        store.config.watermark_font_size = preset.font_size
        store.config.watermark_color = preset.color
        store.config.watermark_angle = preset.angle
        showNotice(L10n.t("已应用预设「\(preset.displayName(isEnglish: en))」", "Applied preset “\(preset.displayName(isEnglish: en))”", isEnglish: en))
    }

    private func saveCurrentWatermarkPreset() {
        let name = newWatermarkPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let preset = WatermarkPreset(
            name: name,
            text: store.config.watermark_text,
            position: store.config.watermark_position,
            opacity: store.config.watermark_opacity,
            font_size: store.config.watermark_font_size,
            color: store.config.watermark_color,
            angle: store.config.watermark_angle
        )
        store.config.watermark_presets.append(preset)
        newWatermarkPresetName = ""
        showNotice(L10n.t("已保存预设「\(name)」", "Saved preset “\(name)”", isEnglish: en))
    }

    private func privacyRow(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(.green)
        }
    }

    /// Opens the folder holding config.json and the history archive, creating it if needed.
    private func openDataFolder() {
        let dir = ScreenshotHistoryStore.defaultDirectoryURL().deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    /// Shows config.json in Finder, writing it first so there is a file to show.
    private func revealSettingsFile() {
        store.saveToDisk()
        NSWorkspace.shared.activateFileViewerSelecting([AppConfigStore.settingsFileURL])
    }

    private func exportSettings() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "myShot Settings.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.exportSettings(to: url)
            showNotice(L10n.t("已导出设置", "Settings exported", isEnglish: en))
        } catch {
            showNotice(L10n.t("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)", isEnglish: en), isError: true)
        }
    }

    private func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let previous = try store.importSettings(from: url)
            showReplacedSettingsNotice(L10n.t("已导入设置", "Settings imported", isEnglish: store.isEnglish), previous: previous)
        } catch AppConfigStore.ImportError.notSettingsFile {
            showNotice(L10n.t("无法导入：这不是 myShot 的设置文件", "Couldn’t import: this isn’t a myShot settings file", isEnglish: en), isError: true)
        } catch {
            // The file could not be read at all (permissions, a file that went away): say why.
            showNotice(L10n.t("无法导入：\(error.localizedDescription)", "Couldn’t import: \(error.localizedDescription)", isEnglish: en), isError: true)
        }
    }

    /// A folder as Finder people read it: the home folder as ~, or a clear label for the
    /// default App Sandbox container folder.
    static func displayPath(_ path: String, isEnglish: Bool = false) -> String {
        if AppDistribution.isSandboxed {
            let defaultSandboxPath = URL(
                fileURLWithPath: AppDistribution.defaultSaveDirectoryPath(isSandboxed: true)
            ).standardizedFileURL.path
            let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
            if normalized == defaultSandboxPath {
                return L10n.t("myShot（应用容器）", "myShot (App Folder)", isEnglish: isEnglish)
            }
        }
        return (path as NSString).abbreviatingWithTildeInPath
    }

    private func chooseRecordSaveDir() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: store.config.effectiveRecordSaveDir)
        if panel.runModal() == .OK, let url = panel.url {
            SecurityScopedFolderAccess.shared.storeBookmark(for: url, slot: .recordings)
            store.config.record_save_dir = url.path
        }
    }

    private func chooseSaveDir() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: store.config.save_dir)
        if panel.runModal() == .OK, let url = panel.url {
            SecurityScopedFolderAccess.shared.storeBookmark(for: url, slot: .captures)
            store.config.save_dir = url.path
        }
    }
}

/// Removes the toolbar button that folds the sidebar away (macOS 14 and later).
private struct HidesSidebarToggle: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.toolbar(removing: .sidebarToggle)
        } else {
            content
        }
    }
}

/// Shows a hotkey as a key cap; click it, then press a new combination to change it.
/// Esc cancels. Letters and digits need ⌘, ⌥ or ⌃; F1–F12 may be used alone; other keys are refused.
private struct HotkeyRecorderField: View {
    let spec: String
    let problem: String?
    let isEnglish: Bool
    let onChange: (String) -> Void
    let onRecordingChange: (Bool) -> Void

    @State private var isRecording = false
    @State private var monitor: Any?
    /// The Settings window, whose keys are read while recording. Every other window keeps its keys.
    @State private var recordingWindow: NSWindow?

    private var isUnset: Bool { spec.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        HStack(spacing: 5) {
            Button {
                if isRecording { stopRecording() } else { startRecording() }
            } label: {
                Text(isRecording ? L10n.t("按下组合键…", "Press keys…", isEnglish: isEnglish) : (isUnset ? L10n.t("未设置", "None", isEnglish: isEnglish) : HotkeyDisplay.symbols(spec)))
                    .font(.system(size: 11, weight: .medium, design: isUnset && !isRecording ? .default : .monospaced))
                    .foregroundStyle(isRecording ? Color.accentColor : (isUnset ? Color.secondary : Color.primary))
                    .frame(minWidth: 70)
            }
            .controlSize(.small)
            .help(L10n.t("点击后按下新的快捷键", "Click, then press a new hotkey", isEnglish: isEnglish))
            .accessibilityLabel(isUnset
                ? L10n.t("未设置快捷键", "No hotkey", isEnglish: isEnglish)
                : L10n.t("快捷键 \(HotkeyDisplay.symbols(spec))", "Hotkey \(HotkeyDisplay.symbols(spec))", isEnglish: isEnglish))

            if let problem {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help(problem)
                    .accessibilityLabel(problem)
            }
        }
        .onDisappear { stopRecording() }
        // Settings hidden (e.g. by Try), another window brought forward, or another app in front:
        // stop, so the hotkeys come back and no other window's keys are taken as a new hotkey.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
            if isRecording, (note.object as? NSWindow) === recordingWindow { stopRecording() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopRecording()
        }
    }

    private func startRecording() {
        guard monitor == nil else { return }
        isRecording = true
        recordingWindow = NSApp.keyWindow
        onRecordingChange(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === recordingWindow else {
                stopRecording()
                return event
            }
            if event.keyCode == 53 { // Esc
                stopRecording()
                return nil
            }
            if event.keyCode == 51 || event.keyCode == 117 { // Delete, Forward Delete: no hotkey
                onChange("")
                stopRecording()
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if let newSpec = HotkeyManager.spec(
                keyCode: event.keyCode,
                control: flags.contains(.control),
                option: flags.contains(.option),
                shift: flags.contains(.shift),
                command: flags.contains(.command)
            ) {
                onChange(newSpec)
                stopRecording()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        recordingWindow = nil
        if isRecording {
            isRecording = false
            onRecordingChange(false)
        }
    }
}

/// Whether a permission is allowed, refused, or not asked for yet.
enum PermissionState: Equatable {
    case granted
    case denied
    case notAsked

    init(_ status: AVAuthorizationStatus) {
        switch status {
        case .authorized: self = .granted
        case .notDetermined: self = .notAsked
        default: self = .denied
        }
    }
}

/// The permissions myShot works without, each needed by one feature.
struct OptionalPermissions: Equatable {
    var accessibility: Bool
    /// Keystroke highlights read keys typed in other apps.
    var inputMonitoring: Bool
    var microphone: AVAuthorizationStatus
    var camera: AVAuthorizationStatus

    static func current() -> OptionalPermissions {
        #if APP_STORE
        let accessibility = false
        let inputMonitoring = false
        #else
        let accessibility = AXIsProcessTrusted()
        let inputMonitoring = CGPreflightListenEventAccess()
        #endif
        return OptionalPermissions(
            accessibility: accessibility,
            inputMonitoring: inputMonitoring,
            microphone: AVCaptureDevice.authorizationStatus(for: .audio),
            camera: AVCaptureDevice.authorizationStatus(for: .video)
        )
    }
}

/// What shows after a capture is copied or saved.
private enum DoneFeedbackStyle: Hashable {
    case thumbnail
    case message
    case nothing
}

/// Bytes a folder and everything in it take on disk.
private func allocatedSize(ofDirectory url: URL) -> Int64 {
    let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
    guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys) else { return 0 }
    var total: Int64 = 0
    for case let file as URL in enumerator {
        guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
        total += Int64(values.totalFileAllocatedSize ?? 0)
    }
    return total
}
