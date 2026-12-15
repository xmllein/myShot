import AppKit
import SwiftUI

enum PrefCategory: String, CaseIterable, Identifiable {
    case quickStart
    case history
    case capture
    case beautify
    case annotation
    case pin
    case colorPicker
    case general
    case about

    var id: String { rawValue }

    func title(isEnglish: Bool) -> String {
        switch self {
        case .quickStart: return L10n.t("快速上手", "Quick Start", isEnglish: isEnglish)
        case .history: return L10n.t("历史画廊", "History", isEnglish: isEnglish)
        case .capture: return L10n.t("截图与录制", "Capture & Record", isEnglish: isEnglish)
        case .beautify: return L10n.t("带壳美化", "Beautify", isEnglish: isEnglish)
        case .annotation: return L10n.t("标注工具", "Annotations", isEnglish: isEnglish)
        case .pin: return L10n.t("悬浮贴图", "Pin Windows", isEnglish: isEnglish)
        case .colorPicker: return L10n.t("屏幕取色", "Color Picker", isEnglish: isEnglish)
        case .general: return L10n.t("通用与语言", "General", isEnglish: isEnglish)
        case .about: return L10n.t("关于", "About", isEnglish: isEnglish)
        }
    }

    func subtitle(isEnglish: Bool) -> String {
        switch self {
        case .quickStart:
            return L10n.t("检查权限、一键体验核心功能，30 秒掌握常用快捷键。", "Verify permissions, try core features, and master shortcuts in 30 seconds.", isEnglish: isEnglish)
        case .history:
            return L10n.t("本地离线归档历史截图，支持关键词检索、二次矢量编辑、重新贴图与一键清理。", "Local-first screenshot archive with instant search, vector re-editing, re-pinning, and one-click cleanup.", isEnglish: isEnglish)
        case .capture:
            return L10n.t("配置全局快捷键、文件名模板、本地水印预设、圆角阴影导出与保存路径。", "Configure global hotkeys, filename templates, local watermark presets, export effects, and save paths.", isEnglish: isEnglish)
        case .beautify:
            return L10n.t("为截图自动套用渐变背景与 macOS 窗口外壳，适合文档与社交媒体分享。", "Wrap screenshots in curated gradients and macOS window frames for docs and social posts.", isEnglish: isEnglish)
        case .annotation:
            return L10n.t("自定义默认线宽，查看框选后的单键标注、二次选中编辑与滚轮调参技巧。", "Set default stroke width and review single-key annotation, selection editing & scroll-wheel controls.", isEnglish: isEnglish)
        case .pin:
            return L10n.t("将截图或剪贴板图片置顶悬浮于所有桌面与全屏应用之上，方便对照参考。", "Keep screenshots floating above all Spaces and full-screen apps for side-by-side reference.", isEnglish: isEnglish)
        case .colorPicker:
            return L10n.t("在截图未框选状态下，借助像素放大镜一键复制 HEX 或 RGB 色值。", "Sample exact pixel colors with the loupe before dragging a selection and copy HEX or RGB.", isEnglish: isEnglish)
        case .general:
            return L10n.t("切换界面语言、检查系统权限或恢复默认配置。", "Switch interface language, check macOS permissions, or reset settings.", isEnglish: isEnglish)
        case .about:
            return L10n.t("开源、本地优先、100% 原生 Swift 构建的 macOS 效率工具。", "Open-source, local-first macOS capture suite built in 100% native Swift.", isEnglish: isEnglish)
        }
    }

    var symbol: String {
        switch self {
        case .quickStart: return "sparkles"
        case .history: return "photo.on.rectangle.angled"
        case .capture: return "viewfinder"
        case .beautify: return "macwindow.on.rectangle"
        case .annotation: return "pencil.and.outline"
        case .pin: return "pin.fill"
        case .colorPicker: return "eyedropper.halffull"
        case .general: return "gearshape.fill"
        case .about: return "info.circle.fill"
        }
    }

    var badgeColor: Color {
        switch self {
        case .quickStart: return .blue
        case .history: return .cyan
        case .capture: return .indigo
        case .beautify: return .purple
        case .annotation: return .orange
        case .pin: return .pink
        case .colorPicker: return .mint
        case .general: return .gray
        case .about: return .teal
        }
    }
}

struct PreferencesView: View {
    @ObservedObject var store: AppConfigStore
    @ObservedObject var historyStore: ScreenshotHistoryStore
    @ObservedObject var updateChecker: UpdateCheckerService
    let onOpenScreenPermission: () -> Void
    let onRelaunch: () -> Void
    let onCheckForUpdates: () -> Void
    let onTriggerCapture: () -> Void
    let onTriggerBeautifyCapture: () -> Void
    let onBeautifyClipboard: () -> Void
    let onTriggerOCR: () -> Void
    let onTriggerRecord: () -> Void
    let onTriggerPin: () -> Void
    let onTriggerDelayed: () -> Void
    let onOpenSaveDir: () -> Void
    let onCopyHistoryItem: (ScreenshotHistoryItem) -> Void
    let onReEditHistoryItem: (ScreenshotHistoryItem) -> Void
    let onRePinHistoryItem: (ScreenshotHistoryItem) -> Void
    let onSaveOrRevealHistoryItem: (ScreenshotHistoryItem) -> Void

    @State private var selectedCategory: PrefCategory = .quickStart
    @State private var showResetConfirm: Bool = false
    @State private var newWatermarkPresetName: String = ""

    private var en: Bool { store.isEnglish }

    var body: some View {
        NavigationSplitView {
            List(PrefCategory.allCases, selection: $selectedCategory) { cat in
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
            .navigationSplitViewColumnWidth(min: 185, ideal: 200, max: 225)
        } detail: {
            VStack(spacing: 0) {
                if !store.hasScreenPermission && selectedCategory != .quickStart {
                    permissionBanner
                }

                // Consistent detail header bar
                pageHeader(for: selectedCategory)

                Divider()

                Group {
                    switch selectedCategory {
                    case .quickStart: quickStartPage
                    case .history:
                        HistoryGalleryView(
                            historyStore: historyStore,
                            configStore: store,
                            onCopy: onCopyHistoryItem,
                            onReEdit: onReEditHistoryItem,
                            onRePin: onRePinHistoryItem,
                            onSaveOrReveal: onSaveOrRevealHistoryItem
                        )
                    case .capture: capturePage
                    case .beautify: beautifyPage
                    case .annotation: annotationPage
                    case .pin: pinPage
                    case .colorPicker: colorPickerPage
                    case .general: generalPage
                    case .about: aboutPage
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()

                // Subtle bottom status bar
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(store.hasScreenPermission ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                        Text(store.statusMessage)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer()
                    Button {
                        onTriggerCapture()
                    } label: {
                        Label(
                            L10n.t("立即截图 (⌥A)", "Capture Now (⌥A)", isEnglish: en),
                            systemImage: "viewfinder"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(.bar)
            }
        }
        .frame(minWidth: 780, minHeight: 540)
        .alert(
            L10n.t("恢复默认配置？", "Reset All Settings?", isEnglish: en),
            isPresented: $showResetConfirm
        ) {
            Button(L10n.t("取消", "Cancel", isEnglish: en), role: .cancel) {}
            Button(L10n.t("确认重置", "Reset", isEnglish: en), role: .destructive) {
                store.resetDefaults()
            }
        } message: {
            Text(L10n.t(
                "所有截图、美化、标注、贴图与语言偏好将恢复为初始默认值。",
                "All capture, beautify, annotation, pin, and language preferences will be restored to defaults.",
                isEnglish: en
            ))
        }
    }

    // MARK: - Shared Header & Permission Banner

    private func pageHeader(for category: PrefCategory) -> some View {
        HStack(spacing: 12) {
            Image(systemName: category.symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(category.badgeColor.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(category.title(isEnglish: en))
                    .font(.system(size: 16, weight: .semibold))
                Text(category.subtitle(isEnglish: en))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .background(.bar)
    }

    private var permissionBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 18))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("需要「屏幕录制」权限", "Screen Recording Permission Required", isEnglish: en))
                    .font(.system(size: 12.5, weight: .semibold))
                Text(L10n.t(
                    "请在 系统设置 → 隐私与安全性 → 录屏与系统录音 中开启 myShot，然后重启应用。",
                    "Enable myShot in System Settings → Privacy & Security → Screen & System Audio Recording, then relaunch.",
                    isEnglish: en
                ))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(L10n.t("刷新", "Refresh", isEnglish: en)) {
                store.refreshPermission()
            }
            .controlSize(.small)
            Button(L10n.t("前往系统设置", "Open Settings", isEnglish: en), action: onOpenScreenPermission)
                .controlSize(.small)
            Button(L10n.t("重启应用", "Relaunch", isEnglish: en), action: onRelaunch)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.11))
    }

    // MARK: - 1. Quick Start Page

    private var quickStartPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Permission & Status Card
                permissionStatusCard

                // Quick Actions Grid (2x2)
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(
                        L10n.t("一键体验核心功能", "Try Core Features", isEnglish: en),
                        subtitle: L10n.t("点击下方卡片立即试玩，或随时使用右侧全局快捷键唤起。", "Click any card to launch immediately, or invoke anytime via global hotkeys.", isEnglish: en)
                    )

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        quickActionCard(
                            icon: "viewfinder",
                            color: .blue,
                            title: L10n.t("区域 / 窗口截图", "Area & Window Capture", isEnglish: en),
                            description: L10n.t("自动吸附窗口、矢量标注、GPU 马赛克与一键带壳美化。", "Auto window snap, vector annotations, GPU mosaic & instant beautify.", isEnglish: en),
                            shortcut: store.config.hotkeys.capture_area,
                            buttonTitle: L10n.t("开始截图", "Capture", isEnglish: en),
                            action: onTriggerCapture
                        )
                        quickActionCard(
                            icon: "text.viewfinder",
                            color: .teal,
                            title: L10n.t("离线 OCR 识字", "Offline OCR", isEnglish: en),
                            description: L10n.t("基于 Apple Vision 本地高精度识别中英文，支持编辑与合并换行。", "Local Apple Vision text extraction with editing & line-merge.", isEnglish: en),
                            shortcut: store.config.hotkeys.capture_ocr,
                            buttonTitle: L10n.t("框选识字", "Run OCR", isEnglish: en),
                            action: onTriggerOCR
                        )
                        quickActionCard(
                            icon: "video.fill",
                            color: .red,
                            title: L10n.t("区域录屏 / GIF", "Screen Record & GIF", isEnglish: en),
                            description: L10n.t("先选 MP4 / MOV / GIF、帧率与系统内音，倒计时后开始录制。", "Configure MP4 / MOV / GIF, FPS & system audio before recording.", isEnglish: en),
                            shortcut: store.config.hotkeys.capture_record,
                            buttonTitle: L10n.t("选择区域", "Record", isEnglish: en),
                            action: onTriggerRecord
                        )
                        quickActionCard(
                            icon: "pin.fill",
                            color: .pink,
                            title: L10n.t("剪贴板贴图", "Pin from Clipboard", isEnglish: en),
                            description: L10n.t("将剪贴板图片无边框置顶悬浮，支持滚轮缩放与跨全屏对照。", "Float clipboard images above all Spaces & full-screen windows.", isEnglish: en),
                            shortcut: store.config.hotkeys.pin_from_clipboard,
                            buttonTitle: L10n.t("立即贴图", "Pin Now", isEnglish: en),
                            action: onTriggerPin
                        )
                    }
                }

                // 3-Step Guided Workflow
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(
                        L10n.t("3 步高效工作流", "3-Step Workflow", isEnglish: en),
                        subtitle: L10n.t("所有常用操作均支持纯键盘单键触发，无需反复移动鼠标。", "Every frequent action supports single-key shortcuts without breaking flow.", isEnglish: en)
                    )

                    HStack(spacing: 12) {
                        workflowStepCard(
                            step: "1",
                            title: L10n.t("唤起与选区", "Trigger & Select", isEnglish: en),
                            detail: L10n.t("按 ⌥A 唤起，悬停吸附窗口或拖拽框选；按住 ⇧ 点击可组合多窗口。", "Press ⌥A, hover to snap or drag to select; ⇧+Click selects multiple windows.", isEnglish: en)
                        )
                        workflowStepCard(
                            step: "2",
                            title: L10n.t("单键标注与调参", "Annotate & Tune", isEnglish: en),
                            detail: L10n.t("按 R/E/A/P/M/H/X/N 切换标注，滑动滚轮实时调节粗细与字号。", "Hit R/E/A/P/M/H/X/N for tools; scroll wheel adjusts width, font, or mosaic.", isEnglish: en)
                        )
                        workflowStepCard(
                            step: "3",
                            title: L10n.t("一键导出", "Instant Output", isEnglish: en),
                            detail: L10n.t("Enter 复制、Space 保存、T 置顶贴图、S 滚动长截图、O 文字识别。", "Enter copies, Space saves, T pins, S starts scrolling capture, O runs OCR.", isEnglish: en)
                        )
                    }
                }
            }
            .padding(20)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var permissionStatusCard: some View {
        HStack(spacing: 14) {
            Image(systemName: store.hasScreenPermission ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                .font(.system(size: 26))
                .foregroundStyle(store.hasScreenPermission ? Color.green : Color.orange)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(store.hasScreenPermission
                         ? L10n.t("系统权限已就绪", "System Permissions Ready", isEnglish: en)
                         : L10n.t("首次使用：请开启「屏幕录制」权限", "First-Time Setup: Enable Screen Recording", isEnglish: en))
                        .font(.system(size: 13.5, weight: .semibold))
                    statusPill(
                        text: store.hasScreenPermission
                            ? L10n.t("已授权", "Granted", isEnglish: en)
                            : L10n.t("未授权", "Action Needed", isEnglish: en),
                        color: store.hasScreenPermission ? .green : .orange
                    )
                }
                Text(store.hasScreenPermission
                     ? L10n.t("myShot 已常驻顶部菜单栏，随时可通过快捷键或菜单图标使用。", "myShot is running in your menu bar and ready for global hotkeys.", isEnglish: en)
                     : L10n.t("macOS 要求授权「录屏与系统录音」后方可截取屏幕内容；授权后点击右侧重启生效。", "macOS requires Screen & System Audio Recording permission to capture displays. Grant access and relaunch.", isEnglish: en))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if store.hasScreenPermission {
                Button(L10n.t("打开保存目录", "Open Folder", isEnglish: en), action: onOpenSaveDir)
                    .controlSize(.small)
            } else {
                HStack(spacing: 8) {
                    Button(L10n.t("刷新状态", "Refresh", isEnglish: en)) {
                        store.refreshPermission()
                    }
                    .controlSize(.small)
                    Button(L10n.t("系统设置", "Settings", isEnglish: en), action: onOpenScreenPermission)
                        .controlSize(.small)
                    Button(L10n.t("重启生效", "Relaunch", isEnglish: en), action: onRelaunch)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(store.hasScreenPermission ? Color.green.opacity(0.07) : Color.orange.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(store.hasScreenPermission ? Color.green.opacity(0.22) : Color.orange.opacity(0.32), lineWidth: 1)
        )
    }

    private func quickActionCard(
        icon: String,
        color: Color,
        title: String,
        description: String,
        shortcut: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(color.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                keyCap(shortcut)
            }

            Text(description)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button(buttonTitle, action: action)
                    .controlSize(.small)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func workflowStepCard(step: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Text(step)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Color.accentColor.gradient, in: Circle())
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    // MARK: - 2. Capture & Record Page

    private var capturePage: some View {
        Form {
            Section {
                shortcutRow(
                    title: L10n.t("标准区域 / 窗口截图", "Area & Window Capture", isEnglish: en),
                    subtitle: L10n.t("悬停吸附窗口、拖拽框选、取色与矢量标注", "Hover to snap windows, drag to crop, sample colors & annotate", isEnglish: en),
                    key: store.config.hotkeys.capture_area
                )
                shortcutRow(
                    title: L10n.t("截取上次区域", "Capture Last Area", isEnglish: en),
                    subtitle: L10n.t("一键复用上一次选区位置，适合连续对比截图", "Reuse the previous selection bounds for repeatable captures", isEnglish: en),
                    key: store.config.hotkeys.capture_last_area
                )
                shortcutRow(
                    title: L10n.t("截取光标下窗口", "Capture Window Under Cursor", isEnglish: en),
                    subtitle: L10n.t("无需激活目标窗口，直接将悬停窗口复制到剪贴板", "Copy the hovered window straight to clipboard without focusing it", isEnglish: en),
                    key: store.config.hotkeys.capture_window_under_cursor
                )
                shortcutRow(
                    title: L10n.t("从剪贴板贴图", "Pin from Clipboard", isEnglish: en),
                    subtitle: L10n.t("创建无边框置顶悬浮贴图，支持跨桌面与全屏应用", "Float clipboard images across all Spaces and full-screen apps", isEnglish: en),
                    key: store.config.hotkeys.pin_from_clipboard
                )
                shortcutRow(
                    title: L10n.t("离线 OCR 文字识别", "Offline OCR", isEnglish: en),
                    subtitle: L10n.t("Apple Vision 本地高精度中英文提取，零网络上传", "On-device Apple Vision text recognition with zero cloud uploads", isEnglish: en),
                    key: store.config.hotkeys.capture_ocr
                )
                shortcutRow(
                    title: L10n.t("屏幕录制 / GIF", "Screen Recording / GIF", isEnglish: en),
                    subtitle: L10n.t("框选后可先调格式、帧率与系统内音，再倒计时录制", "Select region, adjust format/FPS/audio, then record after countdown", isEnglish: en),
                    key: store.config.hotkeys.capture_record
                )
                shortcutRow(
                    title: L10n.t("打开本地截图历史画廊", "Open Screenshot History Gallery", isEnglish: en),
                    subtitle: L10n.t("随时检索历史截图、二次编辑矢量标注或重新贴图", "Search past captures, re-edit vector annotations, or re-pin anytime", isEnglish: en),
                    key: store.config.hotkeys.open_history
                )
                shortcutRow(
                    title: L10n.t("滚动长截图 / 多窗口组合", "Scrolling Capture & Multi-Window", isEnglish: en),
                    subtitle: L10n.t("框选后按 S 启动滚动拼接 • 按住 ⇧ 点击可组合多个窗口", "Press S after selecting to stitch • ⇧+Click merges multiple windows", isEnglish: en),
                    key: "S / ⇧+Click"
                )

                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("延时倒计时截图", "Delayed Capture", isEnglish: en))
                        Text(L10n.t("显示悬浮倒计时 HUD，适合截取悬停菜单与弹出层", "Shows a floating countdown HUD — ideal for hover menus and popovers", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $store.config.delay_seconds) {
                        Text(L10n.t("1 秒", "1 sec", isEnglish: en)).tag(UInt32(1))
                        Text(L10n.t("3 秒", "3 sec", isEnglish: en)).tag(UInt32(3))
                        Text(L10n.t("5 秒", "5 sec", isEnglish: en)).tag(UInt32(5))
                        Text(L10n.t("10 秒", "10 sec", isEnglish: en)).tag(UInt32(10))
                    }
                    .labelsHidden()
                    .frame(width: 82)
                    Button(L10n.t("试一下", "Try", isEnglish: en), action: onTriggerDelayed)
                        .controlSize(.small)
                    keyCap(store.config.hotkeys.capture_delayed)
                }
            } header: {
                Text(L10n.t("截图模式与全局快捷键", "Capture Modes & Global Hotkeys", isEnglish: en))
            } footer: {
                Text(L10n.t("全局快捷键在任意应用中均可直接触发，无需先打开 myShot 窗口。", "Global hotkeys work from any app without opening the myShot window.", isEnglish: en))
            }

            Section {
                Toggle(L10n.t("显示截图辅助十字线", "Show alignment crosshair", isEnglish: en), isOn: $store.config.show_crosshair)
                Toggle(L10n.t("显示像素放大镜与取色器", "Show pixel magnifier & color loupe", isEnglish: en), isOn: $store.config.show_magnifier)
                Toggle(L10n.t("截图时包含鼠标光标", "Include mouse cursor in captures", isEnglish: en), isOn: $store.config.capture_cursor)

                Picker(L10n.t("选区内双击动作", "Double-Click Inside Selection", isEnglish: en), selection: $store.config.double_click_action) {
                    ForEach(SelectionDoubleClickAction.allCases) { action in
                        Text(action.displayName(isEnglish: en)).tag(action)
                    }
                }

                Toggle(L10n.t("导出时自动裁剪圆角", "Auto-apply rounded corners on export", isEnglish: en), isOn: $store.config.auto_round_corners)
                if store.config.auto_round_corners {
                    sliderRow(
                        title: L10n.t("圆角半径", "Corner Radius", isEnglish: en),
                        value: Binding(
                            get: { Double(store.config.corner_radius_px) },
                            set: { store.config.corner_radius_px = UInt32($0.rounded()) }
                        ),
                        range: 4...48,
                        readout: "\(store.config.corner_radius_px) px"
                    )
                }

                Toggle(L10n.t("导出时添加 macOS 高斯外阴影", "Add macOS Gaussian drop shadow", isEnglish: en), isOn: $store.config.add_shadow)
                if store.config.add_shadow {
                    sliderRow(
                        title: L10n.t("阴影半径", "Shadow Size", isEnglish: en),
                        value: Binding(
                            get: { Double(store.config.shadow_size_px) },
                            set: { store.config.shadow_size_px = UInt32($0.rounded()) }
                        ),
                        range: 4...40,
                        readout: "\(store.config.shadow_size_px) px"
                    )
                }
            } header: {
                Text(L10n.t("视觉辅助与导出效果", "Overlay Aids & Export Effects", isEnglish: en))
            } footer: {
                Text(L10n.t("圆角与阴影通过 CoreGraphics / CoreImage GPU 管线实时渲染，完整保留 Retina DPI 清晰度。", "Rounded corners and shadows render via CoreGraphics/CoreImage while preserving full Retina DPI.", isEnglish: en))
            }

            Section {
                Picker(L10n.t("默认录制格式", "Default Format", isEnglish: en), selection: $store.config.record_format) {
                    ForEach(RecordFormat.allCases) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }
                .pickerStyle(.segmented)

                Picker(L10n.t("默认帧率", "Default Frame Rate", isEnglish: en), selection: $store.config.record_fps) {
                    Text("15 fps").tag(15)
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }

                Toggle(L10n.t("默认录制系统内音（MP4 / MOV）", "Capture system audio by default (MP4 / MOV)", isEnglish: en), isOn: $store.config.record_system_audio)
                Toggle(L10n.t("默认录制麦克风并双轨混音（MP4 / MOV）", "Capture microphone with dual-track mixing (MP4 / MOV)", isEnglish: en), isOn: $store.config.record_microphone)
                Toggle(L10n.t("默认开启摄像头画中画", "Enable camera picture-in-picture by default", isEnglish: en), isOn: $store.config.record_camera_pip)
                Toggle(L10n.t("默认开启按键 / 鼠标点击高亮提示", "Show keystroke & mouse click highlights by default", isEnglish: en), isOn: $store.config.record_input_highlights)
            } header: {
                Text(L10n.t("录屏默认参数", "Recording Defaults", isEnglish: en))
            } footer: {
                Text(L10n.t("开始录制前仍可在屏幕下方的悬浮设置条中随时调整以上参数。", "You can still override format, FPS, and audio in the floating setup bar before recording starts.", isEnglish: en))
            }

            Section {
                HStack(spacing: 8) {
                    Text(L10n.t("默认保存目录", "Save Directory", isEnglish: en))
                    Spacer()
                    Text(store.config.save_dir)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 240, alignment: .trailing)
                    Button(L10n.t("打开", "Reveal", isEnglish: en), action: onOpenSaveDir)
                        .controlSize(.small)
                    Button(L10n.t("选择…", "Choose…", isEnglish: en)) {
                        chooseSaveDir()
                    }
                    .controlSize(.small)
                }

                Picker(L10n.t("截图导出格式", "Image Format", isEnglish: en), selection: $store.config.default_format) {
                    ForEach(ImageFormatModel.allCases) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }

                Toggle(L10n.t("保存文件后同时复制到剪贴板", "Also copy image to clipboard after saving", isEnglish: en), isOn: $store.config.copy_to_clipboard_after_save)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L10n.t("导出文件名模板", "Filename Template", isEnglish: en))
                        Spacer()
                        Menu(L10n.t("快速模板", "Presets", isEnglish: en)) {
                            ForEach(FilenameTemplateFormatter.presetTemplates, id: \.template) { preset in
                                Button(L10n.t(preset.labelZh, preset.labelEn, isEnglish: en)) {
                                    store.config.filename_template = preset.template
                                }
                            }
                        }
                        .controlSize(.small)
                        .frame(width: 100)
                    }

                    TextField("myShot_{date}_{time}", text: $store.config.filename_template)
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
                            format: store.config.default_format.fileExtension
                        )
                        Text("\(previewName).\(store.config.default_format.fileExtension)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(FilenameTemplateFormatter.availableTokens, id: \.token) { item in
                                Button {
                                    if store.config.filename_template.isEmpty {
                                        store.config.filename_template = item.token
                                    } else {
                                        store.config.filename_template += "_\(item.token)"
                                    }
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
            } header: {
                Text(L10n.t("文件保存、命名模板与剪贴板", "Saving, Filename Templates & Clipboard", isEnglish: en))
            }

            Section {
                Toggle(L10n.t("导出截图时自动添加本地水印", "Apply local text watermark on export", isEnglish: en), isOn: $store.config.watermark_enabled)

                if store.config.watermark_enabled {
                    TextField(
                        L10n.t("水印文字（支持 {date} / {time} / {year}）", "Watermark text (supports {date} / {time} / {year})", isEnglish: en),
                        text: $store.config.watermark_text
                    )
                    .textFieldStyle(.roundedBorder)

                    Picker(L10n.t("水印位置", "Position", isEnglish: en), selection: $store.config.watermark_position) {
                        ForEach(WatermarkPosition.allCases) { pos in
                            Text(pos.displayName(isEnglish: en)).tag(pos)
                        }
                    }

                    sliderRow(
                        title: L10n.t("水印字号", "Font Size", isEnglish: en),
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
                            title: L10n.t("旋转角度", "Angle", isEnglish: en),
                            value: Binding(
                                get: { Double(store.config.watermark_angle) },
                                set: { store.config.watermark_angle = Float($0.rounded()) }
                            ),
                            range: -45...45,
                            readout: "\(Int(store.config.watermark_angle.rounded()))°"
                        )
                    }

                    HStack(spacing: 8) {
                        Text(L10n.t("水印颜色", "Color", isEnglish: en))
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
                        }
                    }

                    // Preset chips + Save current as preset
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.t("本地水印预设（点击应用）", "Local Watermark Presets (Click to Apply)", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.config.watermark_presets) { preset in
                                    HStack(spacing: 4) {
                                        Button {
                                            applyWatermarkPreset(preset)
                                        } label: {
                                            Text(preset.name)
                                                .font(.system(size: 11.5, weight: .medium))
                                        }
                                        .buttonStyle(.plain)

                                        if store.config.watermark_presets.count > 1 {
                                            Button {
                                                store.config.watermark_presets.removeAll { $0.id == preset.id }
                                            } label: {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 9, weight: .semibold))
                                                    .foregroundStyle(.secondary)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            TextField(
                                L10n.t("输入新预设名称…", "New preset name…", isEnglish: en),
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
                Text(L10n.t("本地水印预设", "Local Watermark Presets", isEnglish: en))
            } footer: {
                Text(L10n.t("水印在本地 CoreGraphics 管线中实时绘制；OCR 识字时会自动跳过水印以保证识别准确率。", "Watermarks render locally via CoreGraphics and are automatically bypassed during OCR for maximum accuracy.", isEnglish: en))
            }

            Section {
                Toggle(L10n.t("自动归档截图到本地历史画廊", "Archive captures to local history gallery", isEnglish: en), isOn: $store.config.history_enabled)
                if store.config.history_enabled {
                    Picker(L10n.t("最大保留条数", "Maximum History Items", isEnglish: en), selection: $store.config.history_max_items) {
                        Text("50").tag(50)
                        Text("100").tag(100)
                        Text("200").tag(200)
                        Text("500").tag(500)
                    }
                }
            } header: {
                Text(L10n.t("本地历史归档", "Local History Archive", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 3. Beautify / Device Mockup Gallery Page

    private var beautifyPage: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 3-Column Apple Device Mockup Gallery
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            sectionTitle(
                                L10n.t("选择设备外壳样式", "Choose a Device Frame", isEnglish: en),
                                subtitle: L10n.t("支持 MacBook、iMac、Studio Display、iPhone、iPad 与 macOS 窗口，导出为高清矢量带壳图。", "Wrap screenshots in crisp high-DPI MacBook, iMac, Studio Display, iPhone, iPad, or macOS frames.", isEnglish: en)
                            )
                            Spacer()
                            statusPill(
                                text: store.config.beautify_frame_style.displayName(isEnglish: en),
                                color: .accentColor
                            )
                        }

                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 14),
                                GridItem(.flexible(), spacing: 14),
                                GridItem(.flexible(), spacing: 14)
                            ],
                            spacing: 14
                        ) {
                            ForEach(DeviceFrameStyle.allCases) { style in
                                deviceMockupCard(style: style)
                            }
                        }
                    }

                    // Compact Backdrop & Padding Settings Card
                    VStack(alignment: .leading, spacing: 14) {
                        sectionTitle(
                            L10n.t("背景与留白微调", "Backdrop & Spacing", isEnglish: en),
                            subtitle: L10n.t("支持透明背景（PNG 透明底）或精选渐变画布，也可在截屏工具栏点击 ✨ 随时开关。", "Use a transparent PNG backdrop or curated gradients — also toggleable via ✨ in the capture toolbar.", isEnglish: en)
                        )

                        // Backdrop Swatches
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(BeautifyPreset.allCases) { preset in
                                    backdropSwatchButton(preset: preset)
                                }
                            }
                            .padding(.vertical, 2)
                        }

                        Divider()

                        sliderRow(
                            title: L10n.t("背景留白边距", "Backdrop Padding", isEnglish: en),
                            value: Binding(
                                get: { Double(store.config.beautify_padding_px) },
                                set: { store.config.beautify_padding_px = UInt32($0.rounded()) }
                            ),
                            range: 16...120,
                            readout: "\(store.config.beautify_padding_px) px"
                        )

                        Divider()

                        Toggle(
                            L10n.t("默认在普通截图（⌥A）中也启用带壳美化", "Apply device mockup to regular captures (⌥A) by default", isEnglish: en),
                            isOn: $store.config.beautify_enabled
                        )
                    }
                    .padding(16)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                }
                .padding(20)
            }
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Dedicated Bottom Action Bar (matching iShot-style "保存截图至 ... [去体验]")
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text(L10n.t("保存截图至", "Export To", isEnglish: en))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $store.config.beautify_output_mode) {
                        ForEach(BeautifyOutputMode.allCases) { mode in
                            Text(mode.displayName(isEnglish: en)).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 136)
                }

                Spacer()

                Button {
                    onBeautifyClipboard()
                } label: {
                    Label(
                        L10n.t("美化剪贴板图片", "Frame Clipboard", isEnglish: en),
                        systemImage: "doc.on.clipboard"
                    )
                }
                .controlSize(.regular)

                Button {
                    onTriggerBeautifyCapture()
                } label: {
                    Text(L10n.t("去体验", "Try Now", isEnglish: en))
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
            .background(.regularMaterial)
        }
    }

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
                        .fill(Color.white)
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

    // MARK: - 4. Annotation Page

    private var annotationPage: some View {
        Form {
            Section {
                sliderRow(
                    title: L10n.t("默认线宽", "Default Stroke Width", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.default_stroke_width) },
                        set: { store.config.default_stroke_width = Float($0) }
                    ),
                    range: 1...12,
                    readout: String(format: "%.0f px", store.config.default_stroke_width)
                )

                HStack {
                    Text(L10n.t("线宽预览", "Stroke Preview", isEnglish: en))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Capsule()
                        .fill(Color.red)
                        .frame(width: 140, height: CGFloat(store.config.default_stroke_width))
                }
                .frame(height: 22)
            } header: {
                Text(L10n.t("标注默认参数", "Default Parameters", isEnglish: en))
            } footer: {
                Text(L10n.t("标注过程中随时滚动鼠标滚轮（或双指上下滑），即可实时调整线条粗细、字号与马赛克块大小。", "Scroll your mouse wheel or trackpad anytime during annotation to adjust stroke width, font size, or mosaic block size live.", isEnglish: en))
            }

            Section {
                shortcutRow(title: L10n.t("选择 / 二次编辑已绘制标注", "Select & Edit Drawn Annotations", isEnglish: en), subtitle: L10n.t("点击任意标注即可拖拽移动、8 控制点缩放、改样式；双击文字可重编辑内容", "Click any annotation to drag, resize with handles, or restyle; double-click text to edit", isEnglish: en), key: "V / Delete")
                shortcutRow(title: L10n.t("矩形 / 椭圆 / 箭头", "Rectangle / Ellipse / Arrow", isEnglish: en), subtitle: L10n.t("基础矢量图形标注", "Crisp vector shapes", isEnglish: en), key: "R / E / A")
                shortcutRow(title: L10n.t("画笔 / 马赛克 / 高亮", "Freehand / Mosaic / Highlight", isEnglish: en), subtitle: L10n.t("支持 GPU CoreImage 隐私打码", "Includes GPU CoreImage pixelation", isEnglish: en), key: "P / M / H")
                shortcutRow(title: L10n.t("文字 / 序号步骤", "Text / Step Counter", isEnglish: en), subtitle: L10n.t("原生支持中文输入法（CJK IME）与自动递增编号", "Native CJK IME text input & auto-incrementing counters", isEnglish: en), key: "X / N")
                shortcutRow(title: L10n.t("撤销 / 重做", "Undo / Redo", isEnglish: en), subtitle: L10n.t("逐步回退或恢复标注历史", "Step backward or forward through edits", isEnglish: en), key: "⌘Z / ⌘⇧Z")
                shortcutRow(title: L10n.t("复制 / 保存 / 贴图 / 取消", "Copy / Save / Pin / Cancel", isEnglish: en), subtitle: L10n.t("完成标注后的快捷输出动作", "Quick output actions after annotating", isEnglish: en), key: "Enter / Space / T / Esc")
            } header: {
                Text(L10n.t("单键快捷键速查（框选后直接按）", "Single-Key Shortcuts (After Selecting)", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 5. Pin Page

    private var pinPage: some View {
        Form {
            Section {
                sliderRow(
                    title: L10n.t("默认不透明度", "Default Opacity", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.pin_default_opacity) },
                        set: { store.config.pin_default_opacity = Float($0) }
                    ),
                    range: 0.2...1.0,
                    readout: "\(Int((store.config.pin_default_opacity * 100).rounded()))%"
                )

                HStack {
                    Text(L10n.t("透明度预览", "Opacity Preview", isEnglish: en))
                        .foregroundStyle(.secondary)
                    Spacer()
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.blue.opacity(0.25), .purple.opacity(0.25)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        Text("myShot Pin")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .foregroundStyle(.white)
                            .opacity(Double(store.config.pin_default_opacity))
                    }
                    .frame(width: 140, height: 28)
                }
            } header: {
                Text(L10n.t("贴图默认行为", "Pin Defaults", isEnglish: en))
            } footer: {
                Text(L10n.t("所有贴图均原生开启跨桌面（Spaces）与全屏应用置顶，右键贴图可快速重置 1:1 尺寸或再次复制。", "Pinned windows float across all macOS Spaces and full-screen apps. Right-click a pin to reset 1:1 scale or copy.", isEnglish: en))
            }

            Section {
                shortcutRow(title: L10n.t("缩放贴图尺寸", "Zoom Pin Window", isEnglish: en), subtitle: L10n.t("保持高清插值缩放（25% – 400%）", "High-quality scaling from 25% to 400%", isEnglish: en), key: L10n.t("滚轮 / 双指滑动", "Scroll Wheel", isEnglish: en))
                shortcutRow(title: L10n.t("调节贴图透明度", "Adjust Opacity", isEnglish: en), subtitle: L10n.t("也支持将鼠标悬停在贴图顶部拖动滑条", "Or hover the top edge for the frosted opacity bar", isEnglish: en), key: L10n.t("⌘ + 滚轮", "⌘ + Scroll", isEnglish: en))
                shortcutRow(title: L10n.t("关闭贴图", "Close Pin", isEnglish: en), subtitle: L10n.t("快速关闭当前悬浮窗", "Dismiss the active floating pin", isEnglish: en), key: L10n.t("双击 / Esc", "Double-Click / Esc", isEnglish: en))
            } header: {
                Text(L10n.t("交互与手势速查", "Controls & Gestures", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 6. Color Picker Page

    private var colorPickerPage: some View {
        Form {
            Section {
                colorShortcutRow(
                    title: L10n.t("复制标准 #HEX 色值", "Copy #HEX Color", isEnglish: en),
                    example: "#3898FF",
                    swatch: Color(red: 56/255, green: 152/255, blue: 1.0),
                    key: "H / C"
                )
                colorShortcutRow(
                    title: L10n.t("复制无 # 前缀 HEX 色值", "Copy Raw HEX (No #)", isEnglish: en),
                    example: "3898FF",
                    swatch: Color(red: 56/255, green: 152/255, blue: 1.0),
                    key: "⇧H"
                )
                colorShortcutRow(
                    title: L10n.t("复制 CSS RGB 色值", "Copy CSS RGB Color", isEnglish: en),
                    example: "rgb(56, 152, 255)",
                    swatch: Color(red: 56/255, green: 152/255, blue: 1.0),
                    key: "R"
                )
            } header: {
                Text(L10n.t("屏幕取色快捷键（按 ⌥A 后未框选状态）", "Color Sampling Shortcuts (Pre-Selection)", isEnglish: en))
            } footer: {
                Text(L10n.t("按下 ⌥A 进入截图后，移动光标对准像素并直接按 H、⇧H 或 R，色值将立即写入剪贴板并自动退出截图。", "Press ⌥A, aim the loupe at any pixel, and press H, ⇧H, or R to copy the color and exit immediately.", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 7. General Page

    private var generalPage: some View {
        Form {
            Section {
                Picker(L10n.t("界面语言", "Interface Language", isEnglish: en), selection: $store.config.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName(isEnglish: en)).tag(lang)
                    }
                }
            } header: {
                Text(L10n.t("外观与语言", "Language", isEnglish: en))
            } footer: {
                Text(L10n.t("切换语言后，偏好设置、菜单栏与浮层文案将立即更新，无需重启。", "Preferences, menu bar, and floating controls update immediately with no restart required.", isEnglish: en))
            }

            Section {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("屏幕录制权限", "Screen Recording Permission", isEnglish: en))
                        Text(L10n.t("用于全屏截图、窗口吸附识别、长截图与录屏", "Required for display capture, window snapping, scrolling capture & recording", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    statusPill(
                        text: store.hasScreenPermission
                            ? L10n.t("已授权", "Granted", isEnglish: en)
                            : L10n.t("未授权", "Not Granted", isEnglish: en),
                        color: store.hasScreenPermission ? .green : .orange
                    )
                    Button(L10n.t("刷新", "Refresh", isEnglish: en)) {
                        store.refreshPermission()
                    }
                    .controlSize(.small)
                    Button(L10n.t("系统设置", "Settings", isEnglish: en), action: onOpenScreenPermission)
                        .controlSize(.small)
                }
            } header: {
                Text(L10n.t("系统权限", "Permissions", isEnglish: en))
            }

            Section {
                Toggle(isOn: $store.config.check_updates_automatically) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("启动时自动检查新版本（可选）", "Check for Updates on Launch (Optional)", isEnglish: en))
                        Text(L10n.t("基于 GitHub Releases，默认关闭；开启前不会发起任何网络请求", "Powered by GitHub Releases. Disabled by default — zero network requests unless opted in.", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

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
                    Button(L10n.t("立即检查更新", "Check Now", isEnglish: en), action: onCheckForUpdates)
                        .controlSize(.small)
                        .disabled(updateChecker.status == .checking)
                }
            } header: {
                Text(L10n.t("软件更新", "Software Updates", isEnglish: en))
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("支持通过 URL Scheme、macOS 快捷指令（Shortcuts）与 Raycast 快速调用 myShot 功能：", "Trigger myShot actions from URL Schemes, macOS Shortcuts (AppIntents), or Raycast Script Commands:", isEnglish: en))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(AutomationRouter.documentedEndpoints) { endpoint in
                        HStack(spacing: 8) {
                            Text(en ? endpoint.enTitle : endpoint.zhTitle)
                                .font(.system(size: 12))
                            Spacer()
                            Text(endpoint.url)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(endpoint.url, forType: .string)
                                store.statusMessage = L10n.t("已复制 \(endpoint.url)", "Copied \(endpoint.url)")
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 11))
                            }
                            .buttonStyle(.borderless)
                            .help(L10n.t("复制 URL", "Copy URL", isEnglish: en))
                        }
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text(L10n.t("自动化与生态联动", "Automation & Ecosystem", isEnglish: en))
            } footer: {
                Text(L10n.t("Raycast 用户可将仓库内的 integrations/raycast 目录添加到 Raycast → Extensions → Script Commands；macOS 快捷指令中可直接搜索 myShot。", "For Raycast, add integrations/raycast in Raycast → Extensions → Script Commands. In macOS Shortcuts, search for myShot.", isEnglish: en))
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("恢复默认配置", "Reset Preferences", isEnglish: en))
                        Text(L10n.t("配置文件保存在 ~/Library/Application Support/io.myshot.myShot/config.json", "Stored locally at ~/Library/Application Support/io.myshot.myShot/config.json", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L10n.t("重置所有设置…", "Reset Defaults…", isEnglish: en), role: .destructive) {
                        showResetConfirm = true
                    }
                }
            } header: {
                Text(L10n.t("配置管理", "Configuration", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 8. About Page (Open-Source Standard)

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
                        "快速、轻量、本地优先的开源 macOS 截图与效率工具",
                        "Fast, lightweight, local-first open-source macOS screenshot & capture suite",
                        isEnglish: en
                    ))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                    HStack(spacing: 8) {
                        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
                        statusPill(text: "v\(appVersion)", color: .blue)
                        statusPill(text: "MIT / Apache-2.0", color: .teal)
                        statusPill(text: "100% Native Swift", color: .indigo)
                    }
                    .padding(.top, 2)
                }
                .padding(.top, 10)

                // Open-source principles & tech stack
                VStack(alignment: .leading, spacing: 12) {
                    aboutInfoRow(
                        icon: "lock.shield.fill",
                        color: .green,
                        title: L10n.t("100% 本地优先与隐私保护", "100% Local-First & Private", isEnglish: en),
                        detail: L10n.t("无遥测、无云端上传。截图、录屏与 Apple Vision OCR 均在您的 Mac 本地完成。", "Zero telemetry and zero cloud uploads. Capture, recording, and Apple Vision OCR run entirely on-device.", isEnglish: en)
                    )
                    Divider()
                    aboutInfoRow(
                        icon: "cpu.fill",
                        color: .blue,
                        title: L10n.t("原生技术栈", "Native Apple Stack", isEnglish: en),
                        detail: "Swift 5.10 • SwiftUI • AppKit • ScreenCaptureKit • CoreImage • Vision • AVFoundation"
                    )
                    Divider()
                    aboutInfoRow(
                        icon: "doc.text.fill",
                        color: .purple,
                        title: L10n.t("双协议开源许可", "Dual Open-Source License", isEnglish: en),
                        detail: L10n.t("基于 MIT 与 Apache-2.0 双协议开源，欢迎查阅 README 与提交贡献。", "Dual-licensed under MIT and Apache-2.0. See README.md & README.zh-CN.md for full documentation.", isEnglish: en)
                    )
                }
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                HStack(spacing: 10) {
                    Button {
                        selectedCategory = .quickStart
                    } label: {
                        Label(L10n.t("返回快速上手", "Back to Quick Start", isEnglish: en), systemImage: "sparkles")
                    }
                    Button {
                        onOpenSaveDir()
                    } label: {
                        Label(L10n.t("打开保存目录", "Open Save Folder", isEnglish: en), systemImage: "folder")
                    }
                    Button {
                        onCheckForUpdates()
                    } label: {
                        Label(L10n.t("检查更新", "Check for Updates", isEnglish: en), systemImage: "arrow.triangle.2.circlepath")
                    }
                }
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
                Text(L10n.t("正在检查 GitHub Releases…", "Checking GitHub Releases…", isEnglish: en))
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

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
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

    private func shortcutRow(title: String, subtitle: String, key: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        store.statusMessage = L10n.t("已应用水印预设「\(preset.name)」", "Applied watermark preset \"\(preset.name)\"")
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
        store.statusMessage = L10n.t("已保存本地水印预设「\(name)」", "Saved local watermark preset \"\(name)\"")
    }

    private func chooseSaveDir() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: store.config.save_dir)
        if panel.runModal() == .OK, let url = panel.url {
            store.config.save_dir = url.path
        }
    }
}
