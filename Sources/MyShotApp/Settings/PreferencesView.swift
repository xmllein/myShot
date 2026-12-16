import AppKit
import Combine
import SwiftUI

enum PrefCategory: String, CaseIterable, Identifiable {
    case quickStart
    case capture
    case record
    case beautify
    case annotation
    case pin
    case general
    case about

    var id: String { rawValue }

    private static let lastViewedKey = "preferencesLastCategory"

    /// The Preferences page last looked at, so the window reopens where the user left it.
    static var lastViewed: PrefCategory {
        get { UserDefaults.standard.string(forKey: lastViewedKey).flatMap(PrefCategory.init(rawValue:)) ?? .quickStart }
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
        case "start", "help": return .quickStart
        case "hotkeys", "shortcuts", "save": return .capture
        case "recording", "video": return .record
        case "frames", "frame", "mockup": return .beautify
        case "annotate", "annotations": return .annotation
        case "pins": return .pin
        case "privacy", "language", "permissions", "updates": return .general
        default: return nil
        }
    }

    func title(isEnglish: Bool) -> String {
        switch self {
        case .quickStart: return L10n.t("快速上手", "Quick Start", isEnglish: isEnglish)
        case .capture: return L10n.t("截图", "Capture", isEnglish: isEnglish)
        case .record: return L10n.t("录屏", "Recording", isEnglish: isEnglish)
        case .beautify: return L10n.t("带壳", "Frames", isEnglish: isEnglish)
        case .annotation: return L10n.t("标注", "Annotate", isEnglish: isEnglish)
        case .pin: return L10n.t("贴图", "Pin", isEnglish: isEnglish)
        case .general: return L10n.t("通用", "General", isEnglish: isEnglish)
        case .about: return L10n.t("关于", "About", isEnglish: isEnglish)
        }
    }

    func subtitle(isEnglish: Bool) -> String {
        switch self {
        case .quickStart:
            return L10n.t("常用功能和快捷键", "Core features and shortcuts", isEnglish: isEnglish)
        case .capture:
            return L10n.t("快捷键、取色、保存和水印", "Hotkeys, color picker, saving, and watermark", isEnglish: isEnglish)
        case .record:
            return L10n.t("录屏的默认参数", "Default recording settings", isEnglish: isEnglish)
        case .beautify:
            return L10n.t("为截图加上设备外壳和背景", "Add a device frame and backdrop", isEnglish: isEnglish)
        case .annotation:
            return L10n.t("线宽和标注快捷键", "Stroke width and annotation keys", isEnglish: isEnglish)
        case .pin:
            return L10n.t("让图片置顶显示", "Keep images on top", isEnglish: isEnglish)
        case .general:
            return L10n.t("隐私、语言、权限和更新", "Privacy, language, permissions, and updates", isEnglish: isEnglish)
        case .about:
            return L10n.t("开源的 macOS 截图工具", "Open-source screenshot tool for macOS", isEnglish: isEnglish)
        }
    }

    var symbol: String {
        switch self {
        case .quickStart: return "sparkles"
        case .capture: return "viewfinder"
        case .record: return "record.circle"
        case .beautify: return "macwindow.on.rectangle"
        case .annotation: return "pencil.and.outline"
        case .pin: return "pin.fill"
        case .general: return "gearshape.fill"
        case .about: return "info.circle.fill"
        }
    }

    var badgeColor: Color {
        switch self {
        case .quickStart: return .blue
        case .capture: return .indigo
        case .record: return .red
        case .beautify: return .purple
        case .annotation: return .orange
        case .pin: return .pink
        case .general: return .gray
        case .about: return .teal
        }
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

    /// Opens on the page last looked at; Quick Start only the first time.
    @State private var selectedCategory: PrefCategory = PrefCategory.lastViewed
    /// A short confirmation of something done on these pages ("Applied preset …"); clears itself.
    @State private var notice: String?
    @State private var noticeToken = UUID()
    @State private var showResetConfirm: Bool = false
    @State private var newWatermarkPresetName: String = ""
    @State private var launchAtLogin: Bool = LaunchAtLoginService.isEnabled
    @State private var launchAtLoginNeedsApproval: Bool = LaunchAtLoginService.needsApproval
    @State private var launchAtLoginError: String?

    private var en: Bool { store.isEnglish }
    private var captureKey: String { HotkeyDisplay.symbols(store.config.hotkeys.capture_area) }

    private func showNotice(_ text: String) {
        notice = text
        noticeToken = UUID()
    }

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
                // Consistent detail header bar
                pageHeader(for: selectedCategory)

                Divider()

                Group {
                    switch selectedCategory {
                    case .quickStart: quickStartPage
                    case .capture: capturePage
                    case .record: recordPage
                    case .beautify: beautifyPage
                    case .annotation: annotationPage
                    case .pin: pinPage
                    case .general: generalPage
                    case .about: aboutPage
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()

                // Subtle bottom status bar
                HStack(spacing: 10) {
                    if let notice {
                        Label(notice, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .transition(.opacity)
                    } else {
                        // What the user needs to know here is whether capturing works, not what
                        // the last capture did (that is confirmed where it happens).
                        HStack(spacing: 6) {
                            Circle()
                                .fill(store.hasScreenPermission ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(store.hasScreenPermission
                                 ? L10n.t("已获得屏幕录制权限", "Screen Recording allowed", isEnglish: en)
                                 : L10n.t("还没有屏幕录制权限，无法截图", "No Screen Recording permission — captures won’t work", isEnglish: en))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if !store.hasScreenPermission {
                                Button(L10n.t("去允许", "Allow…", isEnglish: en)) { onOpenScreenPermission() }
                                    .controlSize(.small)
                            }
                        }
                    }
                    Spacer()
                    Button {
                        onTriggerCapture()
                    } label: {
                        Label(
                            captureKey.isEmpty
                                ? L10n.t("截图", "Capture", isEnglish: en)
                                : L10n.t("截图 (\(captureKey))", "Capture (\(captureKey))", isEnglish: en),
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
        .onChange(of: selectedCategory) { PrefCategory.lastViewed = $0 }
        .task(id: noticeToken) {
            guard notice != nil else { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { notice = nil }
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
                store.resetDefaults()
                showNotice(L10n.t("已恢复默认设置", "Defaults restored", isEnglish: en))
            }
        } message: {
            Text(L10n.t(
                "所有设置都会恢复为默认值。",
                "All settings will return to their defaults.",
                isEnglish: en
            ))
        }
    }

    // MARK: - Shared Header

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

    // MARK: - 1. Quick Start Page

    private var quickStartPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Label(
                    L10n.t("所有处理都在本机完成，不上传任何内容。", "Everything is processed on your Mac. Nothing is uploaded.", isEnglish: en),
                    systemImage: "lock.shield.fill"
                )
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.green)

                // Quick Actions Grid (2x2)
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(
                        L10n.t("常用功能", "Core Features", isEnglish: en),
                        subtitle: L10n.t("点击卡片即可使用，也可以用快捷键。", "Click a card, or use its hotkey.", isEnglish: en)
                    )

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        quickActionCard(
                            icon: "viewfinder",
                            color: .blue,
                            title: L10n.t("截图", "Capture", isEnglish: en),
                            description: L10n.t("框选区域或窗口，可标注、打码、加外壳。", "Select an area or window, then annotate, blur, or frame it.", isEnglish: en),
                            shortcut: store.config.hotkeys.capture_area,
                            buttonTitle: L10n.t("截图", "Capture", isEnglish: en),
                            action: onTriggerCapture
                        )
                        quickActionCard(
                            icon: "text.viewfinder",
                            color: .teal,
                            title: L10n.t("截图 OCR", "Capture Text (OCR)", isEnglish: en),
                            description: L10n.t("框选区域，识别其中的中英文。", "Select an area to recognize its text.", isEnglish: en),
                            shortcut: store.config.hotkeys.capture_ocr,
                            buttonTitle: L10n.t("识别", "Recognize", isEnglish: en),
                            action: onTriggerOCR
                        )
                        quickActionCard(
                            icon: "video.fill",
                            color: .red,
                            title: L10n.t("录屏", "Record Screen", isEnglish: en),
                            description: L10n.t("录制选定区域，支持 MP4、MOV 和 GIF。", "Record an area as MP4, MOV, or GIF.", isEnglish: en),
                            shortcut: store.config.hotkeys.capture_record,
                            buttonTitle: L10n.t("录屏", "Record", isEnglish: en),
                            action: onTriggerRecord
                        )
                        quickActionCard(
                            icon: "pin.fill",
                            color: .pink,
                            title: L10n.t("从剪贴板贴图", "Pin from Clipboard", isEnglish: en),
                            description: L10n.t("让剪贴板里的图片置顶显示。", "Keep the clipboard image on top of other windows.", isEnglish: en),
                            shortcut: store.config.hotkeys.pin_from_clipboard,
                            buttonTitle: L10n.t("贴图", "Pin", isEnglish: en),
                            action: onTriggerPin
                        )
                    }
                }

                // 3-Step Guided Workflow
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(
                        L10n.t("三步完成", "Three Steps", isEnglish: en),
                        subtitle: L10n.t("常用操作都能用单个按键完成。", "Common actions take a single key.", isEnglish: en)
                    )

                    HStack(spacing: 12) {
                        workflowStepCard(
                            step: "1",
                            title: L10n.t("选区", "Select", isEnglish: en),
                            detail: L10n.t("按 \(captureKey) 开始，悬停选窗口或拖拽框选；⇧ + 点击可选多个窗口。", "Press \(captureKey), hover to pick a window or drag to select; ⇧ + Click picks several windows.", isEnglish: en)
                        )
                        workflowStepCard(
                            step: "2",
                            title: L10n.t("标注", "Annotate", isEnglish: en),
                            detail: L10n.t("按 R/E/A/P/M/H/X/N 切换工具，滚动滚轮调粗细和字号。", "Press R/E/A/P/M/H/X/N to switch tools; scroll to adjust width or font size.", isEnglish: en)
                        )
                        workflowStepCard(
                            step: "3",
                            title: L10n.t("输出", "Finish", isEnglish: en),
                            detail: L10n.t("Enter 复制，Space 保存，T 贴图，S 长截图，O 识别文字。", "Enter copies, Space saves, T pins, S scrolls, O recognizes text.", isEnglish: en)
                        )
                    }
                }
            }
            .padding(20)
        }
        .background(Color(nsColor: .windowBackgroundColor))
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
                keyCap(HotkeyDisplay.symbols(shortcut))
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

    // MARK: - 2. Capture Page

    private var capturePage: some View {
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
                    hotkeyTableRow(.captureDelayed) {
                        HStack(spacing: 8) {
                            Picker("", selection: $store.config.delay_seconds) {
                                Text(L10n.t("1 秒", "1 sec", isEnglish: en)).tag(UInt32(1))
                                Text(L10n.t("3 秒", "3 sec", isEnglish: en)).tag(UInt32(3))
                                Text(L10n.t("5 秒", "5 sec", isEnglish: en)).tag(UInt32(5))
                                Text(L10n.t("10 秒", "10 sec", isEnglish: en)).tag(UInt32(10))
                            }
                            .labelsHidden()
                            .frame(width: 82)
                            tryButton(onTriggerDelayed)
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
                        Text(L10n.t("或框选后按 S", "Or S after selecting", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    hotkeyTableRow(.frameClipboard) {
                        Button(L10n.t("试一下", "Try", isEnglish: en), action: onBeautifyClipboard)
                            .controlSize(.small)
                    }
                    captureTableRow(L10n.t("多窗口截图", "Multi-Window Capture", isEnglish: en), key: L10n.t("⇧ + 点击", "⇧ + Click", isEnglish: en)) {
                        EmptyView()
                    }
                }
            } header: {
                Text(L10n.t("截图模式", "Capture Modes", isEnglish: en))
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.t(
                        "快捷键在任何应用中都能用。点击快捷键后按下新的组合即可修改：字母和数字需配合 ⌘、⌥ 或 ⌃，F1–F12 可单独使用；按 ⌫ 清除，按 Esc 取消。",
                        "Hotkeys work in any app. Click one and press a new combination to change it: letters and digits need ⌘, ⌥, or ⌃, and F1–F12 work on their own. ⌫ clears it, Esc cancels.",
                        isEnglish: en
                    ))
                    Spacer()
                    Button(L10n.t("恢复默认快捷键", "Restore Default Hotkeys", isEnglish: en)) {
                        store.config.hotkeys = HotkeyConfigModel()
                    }
                    .controlSize(.small)
                    .disabled(store.config.hotkeys == HotkeyConfigModel())
                }
            }

            Section {
                Toggle(L10n.t("显示十字线", "Show crosshair", isEnglish: en), isOn: $store.config.show_crosshair)
                Toggle(L10n.t("显示放大镜", "Show magnifier", isEnglish: en), isOn: $store.config.show_magnifier)
                Toggle(L10n.t("截取鼠标光标", "Capture mouse cursor", isEnglish: en), isOn: $store.config.capture_cursor)

                Picker(L10n.t("选区内双击", "Double-click in selection", isEnglish: en), selection: $store.config.double_click_action) {
                    ForEach(SelectionDoubleClickAction.allCases) { action in
                        Text(action.displayName(isEnglish: en)).tag(action)
                    }
                }

                Toggle(L10n.t("圆角", "Rounded corners", isEnglish: en), isOn: $store.config.auto_round_corners)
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

                Toggle(L10n.t("阴影", "Shadow", isEnglish: en), isOn: $store.config.add_shadow)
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
                Text(L10n.t("效果", "Effects", isEnglish: en))
            }

            Section {
                HStack(spacing: 8) {
                    Text(L10n.t("保存位置", "Save Location", isEnglish: en))
                    Spacer()
                    Text(store.config.save_dir)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 240, alignment: .trailing)
                    Button(L10n.t("打开", "Show", isEnglish: en), action: onOpenSaveDir)
                        .controlSize(.small)
                    Button(L10n.t("选择…", "Choose…", isEnglish: en)) {
                        chooseSaveDir()
                    }
                    .controlSize(.small)
                }

                Picker(L10n.t("图片格式", "Image format", isEnglish: en), selection: Binding(
                    get: { store.config.default_format.effectiveFormat },
                    set: { store.config.default_format = $0 }
                )) {
                    ForEach(ImageFormatModel.selectableCases) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }

                Toggle(L10n.t("保存后同时复制", "Also copy after saving", isEnglish: en), isOn: $store.config.copy_to_clipboard_after_save)
                Toggle(L10n.t("完成后显示提示", "Show a confirmation when done", isEnglish: en), isOn: $store.config.show_action_feedback)
                Toggle(L10n.t("保存后在访达中显示", "Show in Finder after saving", isEnglish: en), isOn: $store.config.reveal_after_save)
                    .help(L10n.t("对截图、长截图、带壳、录屏和贴图的保存都有效", "Applies to captures, scrolling captures, frames, recordings, and pins", isEnglish: en))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L10n.t("文件名", "File name", isEnglish: en))
                        Spacer()
                        Menu(L10n.t("模板", "Presets", isEnglish: en)) {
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
                            format: store.config.default_format.effectiveFormat.fileExtension
                        )
                        Text("\(previewName).\(store.config.default_format.effectiveFormat.fileExtension)")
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
                Text(L10n.t("保存", "Saving", isEnglish: en))
            }

            Section {
                Toggle(L10n.t("添加水印", "Add watermark", isEnglish: en), isOn: $store.config.watermark_enabled)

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
                        }
                    }

                    // Preset chips + Save current as preset
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.t("预设（点击应用）", "Presets (click to apply)", isEnglish: en))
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
                                            .iconHelp(L10n.t("删除预设「\(preset.name)」", "Delete preset \"\(preset.name)\"", isEnglish: en))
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

            Section {
                Toggle(L10n.t("保存到截图历史", "Keep in history", isEnglish: en), isOn: $store.config.history_enabled)
                if store.config.history_enabled {
                    Picker(L10n.t("最多保留", "Keep up to", isEnglish: en), selection: $store.config.history_max_items) {
                        Text("50").tag(50)
                        Text("100").tag(100)
                        Text("200").tag(200)
                        Text("500").tag(500)
                    }
                }
            } header: {
                Text(L10n.t("截图历史", "History", isEnglish: en))
            } footer: {
                HStack {
                    Spacer()
                    Button(L10n.t("打开截图历史", "Open History", isEnglish: en)) { onOpenHistory() }
                        .controlSize(.small)
                }
            }

            colorPickerSection
        }
        .formStyle(.grouped)
    }

    // MARK: - Recording Page

    private var recordPage: some View {
        Form {
            Section {
                Picker(L10n.t("格式", "Format", isEnglish: en), selection: $store.config.record_format) {
                    ForEach(RecordFormat.allCases) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }
                .pickerStyle(.segmented)

                Picker(L10n.t("帧率", "Frame rate", isEnglish: en), selection: $store.config.record_fps) {
                    Text("15 fps").tag(15)
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }

                Group {
                    Toggle(L10n.t("录制系统声音", "Record system audio", isEnglish: en), isOn: $store.config.record_system_audio)
                    Toggle(L10n.t("录制麦克风", "Record microphone", isEnglish: en), isOn: $store.config.record_microphone)
                }
                .disabled(store.config.record_format == .gif)

                Toggle(L10n.t("摄像头画中画", "Camera picture-in-picture", isEnglish: en), isOn: $store.config.record_camera_pip)
                Toggle(L10n.t("显示按键与点击", "Show keystrokes and clicks", isEnglish: en), isOn: $store.config.record_input_highlights)
            } header: {
                Text(L10n.t("默认参数", "Defaults", isEnglish: en))
            } footer: {
                Text(store.config.record_format == .gif
                    ? L10n.t("GIF 不含声音。录制前仍可在悬浮条里调整。", "GIF has no audio. You can still adjust these in the floating bar before recording.", isEnglish: en)
                    : L10n.t("录制前仍可在悬浮条里调整。", "You can still adjust these in the floating bar before recording.", isEnglish: en))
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
                                L10n.t("外壳", "Frame", isEnglish: en),
                                subtitle: L10n.t("MacBook、iMac、Studio Display、iPhone、iPad 和 macOS 窗口。", "MacBook, iMac, Studio Display, iPhone, iPad, or a macOS window.", isEnglish: en)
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
                            L10n.t("背景", "Backdrop", isEnglish: en),
                            subtitle: L10n.t("透明或渐变背景。截图工具栏里的 ✨ 也能开关外壳。", "Transparent or gradient. The ✨ button in the capture toolbar also toggles frames.", isEnglish: en)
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
                            title: L10n.t("边距", "Padding", isEnglish: en),
                            value: Binding(
                                get: { Double(store.config.beautify_padding_px) },
                                set: { store.config.beautify_padding_px = UInt32($0.rounded()) }
                            ),
                            range: 16...120,
                            readout: "\(store.config.beautify_padding_px) px"
                        )

                        Divider()

                        Toggle(
                            L10n.t("普通截图（\(captureKey)）也加外壳", "Also frame regular captures (\(captureKey))", isEnglish: en),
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
                    Text(L10n.t("输出到", "Output to", isEnglish: en))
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
                        L10n.t("给剪贴板图片加壳", "Frame Clipboard Image", isEnglish: en),
                        systemImage: "doc.on.clipboard"
                    )
                }
                .controlSize(.regular)

                Button {
                    onTriggerBeautifyCapture()
                } label: {
                    Text(L10n.t("试一下", "Try", isEnglish: en))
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
                    title: L10n.t("线宽", "Stroke width", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.default_stroke_width) },
                        set: { store.config.default_stroke_width = Float($0) }
                    ),
                    range: 1...12,
                    readout: String(format: "%.0f px", store.config.default_stroke_width)
                )

                HStack {
                    Text(L10n.t("预览", "Preview", isEnglish: en))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Capsule()
                        .fill(Color.red)
                        .frame(width: 140, height: CGFloat(store.config.default_stroke_width))
                }
                .frame(height: 22)
            } header: {
                Text(L10n.t("默认参数", "Defaults", isEnglish: en))
            } footer: {
                Text(L10n.t("标注时滚动滚轮，可调粗细、字号和马赛克大小。", "While annotating, scroll to adjust width, font size, or mosaic size.", isEnglish: en))
            }

            Section {
                shortcutRow(title: L10n.t("选择 / 删除标注", "Select / Delete Annotation", isEnglish: en), subtitle: L10n.t("点击标注可拖动、缩放、改样式；双击文字可修改", "Click to move, resize, or restyle; double-click text to edit", isEnglish: en), key: "V / Delete")
                shortcutRow(title: L10n.t("矩形 / 椭圆 / 箭头", "Rectangle / Ellipse / Arrow", isEnglish: en), key: "R / E / A")
                shortcutRow(title: L10n.t("画笔 / 马赛克 / 高亮", "Pen / Mosaic / Highlight", isEnglish: en), key: "P / M / H")
                shortcutRow(title: L10n.t("文字 / 序号", "Text / Step Number", isEnglish: en), key: "X / N")
                shortcutRow(title: L10n.t("撤销 / 重做", "Undo / Redo", isEnglish: en), key: "⌘Z / ⌘⇧Z")
                shortcutRow(title: L10n.t("复制 / 保存 / 贴图 / 取消", "Copy / Save / Pin / Cancel", isEnglish: en), key: "Enter / Space / T / Esc")
            } header: {
                Text(L10n.t("快捷键（框选后按）", "Shortcuts (after selecting)", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 5. Pin Page

    private var pinPage: some View {
        Form {
            Section {
                sliderRow(
                    title: L10n.t("不透明度", "Opacity", isEnglish: en),
                    value: Binding(
                        get: { Double(store.config.pin_default_opacity) },
                        set: { store.config.pin_default_opacity = Float($0) }
                    ),
                    range: 0.2...1.0,
                    readout: "\(Int((store.config.pin_default_opacity * 100).rounded()))%"
                )

                HStack {
                    Text(L10n.t("预览", "Preview", isEnglish: en))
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
                Text(L10n.t("默认参数", "Defaults", isEnglish: en))
            } footer: {
                Text(L10n.t("贴图在所有桌面和全屏应用中置顶。右键可恢复原始大小或复制。", "Pins stay on top in every Space and full-screen app. Right-click to reset size or copy.", isEnglish: en))
            }

            Section {
                shortcutRow(title: L10n.t("缩放", "Zoom", isEnglish: en), subtitle: "25% – 400%", key: L10n.t("滚轮 / 双指滑动", "Scroll Wheel", isEnglish: en))
                shortcutRow(title: L10n.t("调节不透明度", "Adjust Opacity", isEnglish: en), subtitle: L10n.t("也可拖动贴图顶部的滑条", "Or drag the slider at the top of the pin", isEnglish: en), key: L10n.t("⌘ + 滚轮", "⌘ + Scroll", isEnglish: en))
                shortcutRow(title: L10n.t("关闭", "Close", isEnglish: en), key: L10n.t("双击 / Esc", "Double-Click / Esc", isEnglish: en))
            } header: {
                Text(L10n.t("操作", "Controls", isEnglish: en))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Color Picker (part of the Capture page)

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
        } header: {
            Text(L10n.t("取色（截图时、框选前）", "Color Picker (while capturing, before selecting)", isEnglish: en))
        } footer: {
            Text(L10n.t("按 \(captureKey) 后对准像素，按 H、⇧H 或 R 复制颜色并退出。", "Press \(captureKey), point at a pixel, then press H, ⇧H, or R to copy its color and exit.", isEnglish: en))
        }
    }

    // MARK: - 7. General Page

    private var generalPage: some View {
        Form {
            Section {
                privacyRow("person.crop.circle.badge.xmark", L10n.t("不需要账号，没有遥测。", "No account, no telemetry.", isEnglish: en))
                privacyRow("desktopcomputer", L10n.t("截图、录屏、文字识别都在本机完成。", "Capture, recording, and text recognition run on your Mac.", isEnglish: en))
                privacyRow("network", L10n.t("唯一的网络请求是检查更新，默认关闭。", "The only network request is the update check, which is off by default.", isEnglish: en))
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

            Section {
                Toggle(L10n.t("登录时启动", "Open at login", isEnglish: en), isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                if launchAtLoginNeedsApproval {
                    HStack {
                        Text(L10n.t("需要在系统设置的“登录项”中允许 myShot。", "Allow myShot in System Settings → Login Items.", isEnglish: en))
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
            } header: {
                Text(L10n.t("启动", "Startup", isEnglish: en))
            }
            .onAppear { refreshLaunchAtLogin() }

            Section {
                Picker(L10n.t("语言", "Language", isEnglish: en), selection: $store.config.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName(isEnglish: en)).tag(lang)
                    }
                }
            } header: {
                Text(L10n.t("语言", "Language", isEnglish: en))
            } footer: {
                Text(L10n.t("切换后立即生效。", "Takes effect immediately.", isEnglish: en))
            }

            Section {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("录屏权限", "Screen Recording", isEnglish: en))
                        Text(L10n.t("截图、长截图和录屏都需要", "Needed for capturing and recording", isEnglish: en))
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
                Text(L10n.t("权限", "Permissions", isEnglish: en))
            }

            Section {
                Toggle(isOn: $store.config.check_updates_automatically) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("启动时检查更新", "Check for updates on launch", isEnglish: en))
                        Text(L10n.t("默认关闭。只在开启或手动检查时连接 GitHub，只发送版本号。", "Off by default. Connects to GitHub only when on or when you check manually, and sends only the app version.", isEnglish: en))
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
                    Button(L10n.t("检查更新", "Check Now", isEnglish: en), action: onCheckForUpdates)
                        .controlSize(.small)
                        .disabled(updateChecker.status == .checking)
                }
            } header: {
                Text(L10n.t("更新", "Updates", isEnglish: en))
            }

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
            } header: {
                Text(L10n.t("自动化", "Automation", isEnglish: en))
            } footer: {
                Text(L10n.t("Raycast：把仓库里的 integrations/raycast 加到 Extensions → Script Commands。快捷指令：搜索 myShot。", "Raycast: add integrations/raycast under Extensions → Script Commands. Shortcuts: search for myShot.", isEnglish: en))
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("恢复默认设置", "Restore Defaults", isEnglish: en))
                        Text(L10n.t("配置文件：~/Library/Application Support/io.myshot.myShot/config.json", "Config file: ~/Library/Application Support/io.myshot.myShot/config.json", isEnglish: en))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L10n.t("恢复默认…", "Restore Defaults…", isEnglish: en), role: .destructive) {
                        showResetConfirm = true
                    }
                }
            } header: {
                Text(L10n.t("配置", "Configuration", isEnglish: en))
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
                VStack(alignment: .leading, spacing: 12) {
                    aboutInfoRow(
                        icon: "lock.shield.fill",
                        color: .green,
                        title: L10n.t("本地运行", "Runs Locally", isEnglish: en),
                        detail: L10n.t("默认不联网，无遥测，不上传。截图、录屏和 OCR 都在本机完成。", "Offline by default. No telemetry, no uploads. Capture, recording, and OCR stay on your Mac.", isEnglish: en)
                    )
                    Divider()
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

    private func captureTableRow<Options: View>(_ title: String, key: String, @ViewBuilder options: () -> Options) -> some View {
        GridRow {
            Text(title)
            keyCap(key)
            options()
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

    /// Why `action`'s hotkey does not work, or nil when it does.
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
        showNotice(L10n.t("已应用预设「\(preset.name)」", "Applied preset \"\(preset.name)\"", isEnglish: en))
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
        showNotice(L10n.t("已保存预设「\(name)」", "Saved preset \"\(name)\"", isEnglish: en))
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
    }

    private func startRecording() {
        guard monitor == nil else { return }
        isRecording = true
        onRecordingChange(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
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
        if isRecording {
            isRecording = false
            onRecordingChange(false)
        }
    }
}
