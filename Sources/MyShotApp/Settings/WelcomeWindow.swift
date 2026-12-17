import AppKit
import CoreGraphics
import SwiftUI

final class WelcomeState: ObservableObject {
    @Published var hasPermission: Bool
    /// The user asked for permission at least once; macOS only applies it after myShot reopens.
    @Published var askedForPermission = false
    @Published var launchAtLogin: Bool
    @Published var launchAtLoginError: String?

    init(hasPermission: Bool, launchAtLogin: Bool) {
        self.hasPermission = hasPermission
        self.launchAtLogin = launchAtLogin
    }
}

struct WelcomeView: View {
    @ObservedObject var state: WelcomeState
    let hotkeys: HotkeyConfigModel
    /// False when running outside an app bundle (for example `swift run`), where myShot cannot reopen itself.
    let canRelaunch: Bool
    let onOpenPermissionSettings: () -> Void
    let onRelaunch: () -> Void
    let onTryCapture: () -> Void
    let onSetLaunchAtLogin: (Bool) -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                if let icon = AppBrandIcon.appIcon() {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("欢迎使用 myShot", "Welcome to myShot"))
                        .font(.system(size: 20, weight: .semibold))
                    Text(L10n.t(
                        "截图、标注、录屏和识别文字，全部在本机完成。",
                        "Capture, annotate, record, and recognize text, all on your Mac."
                    ))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                }
            }

            card {
                HStack(alignment: .top, spacing: 12) {
                    Image(nsImage: AppBrandIcon.menuBarIcon(pointSize: 18))
                        .renderingMode(.template)
                        .foregroundStyle(.primary)
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.t("myShot 在菜单栏里", "myShot lives in the menu bar"))
                            .font(.system(size: 13, weight: .semibold))
                        Text(L10n.t(
                            "它没有程序坞图标。点击菜单栏右上角的这个图标，可以找到所有功能和设置。",
                            "It has no Dock icon. Click this icon at the top right of the menu bar for every action and for Settings."
                        ))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        stepTitle("1", L10n.t("允许录制屏幕", "Allow screen recording"))
                        Spacer()
                        statusPill
                    }
                    if state.hasPermission {
                        Text(L10n.t("已经可以截图了。", "You’re ready to capture."))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(L10n.t(
                            "macOS 需要你在“系统设置 › 隐私与安全性 › 录屏与系统录音”中打开 myShot，才能截图和录屏。画面只在本机处理。",
                            "macOS needs myShot turned on in System Settings › Privacy & Security › Screen & System Audio Recording before it can capture. Nothing leaves your Mac."
                        ))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Button(L10n.t("打开系统设置", "Open System Settings"), action: onOpenPermissionSettings)
                            if state.askedForPermission {
                                if canRelaunch {
                                    Button(L10n.t("已允许，重新打开 myShot", "Allowed? Reopen myShot"), action: onRelaunch)
                                        .buttonStyle(.borderedProminent)
                                } else {
                                    Text(L10n.t("允许后请退出并重新打开 myShot。", "After allowing it, quit and reopen myShot."))
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .controlSize(.small)
                        if state.askedForPermission {
                            Text(L10n.t(
                                "macOS 要在 myShot 重新打开后才会让权限生效。",
                                "macOS applies the permission only after myShot reopens."
                            ))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        stepTitle("2", L10n.t("试一下", "Try it"))
                        Spacer()
                        Button(L10n.t("现在截图", "Capture Now"), action: onTryCapture)
                            .controlSize(.small)
                            .disabled(!state.hasPermission)
                    }
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 5) {
                        hotkeyRow(L10n.t("截图", "Capture"), hotkeys.capture_area)
                        hotkeyRow(L10n.t("识别文字", "Capture Text (OCR)"), hotkeys.capture_ocr)
                        hotkeyRow(L10n.t("录屏", "Record Screen"), hotkeys.capture_record)
                        hotkeyRow(L10n.t("从剪贴板贴图", "Pin from Clipboard"), hotkeys.pin_from_clipboard)
                    }
                    Text(L10n.t(
                        "框选后：Enter 复制，Space 保存，T 贴图，Esc 取消；按 ? 查看全部快捷键。快捷键可在设置中修改。",
                        "After selecting: Enter copies, Space saves, T pins, Esc cancels; press ? for every key. Change hotkeys in Settings."
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Toggle(L10n.t("登录时启动", "Open at login"), isOn: Binding(
                        get: { state.launchAtLogin },
                        set: { onSetLaunchAtLogin($0) }
                    ))
                    if let error = state.launchAtLoginError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                Spacer()
                Button(L10n.t("开始使用", "Get Started"), action: onDone)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 22)
        // Clear of the traffic-light buttons in the transparent title bar.
        .padding(.top, 34)
        .frame(width: 520)
    }

    private var statusPill: some View {
        Label(
            state.hasPermission ? L10n.t("已允许", "Allowed") : L10n.t("未允许", "Not Allowed"),
            systemImage: state.hasPermission ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
        )
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(state.hasPermission ? Color.green : Color.orange)
    }

    private func stepTitle(_ number: String, _ title: String) -> some View {
        HStack(spacing: 7) {
            Text(number)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.accentColor, in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
        }
    }

    private func hotkeyRow(_ title: String, _ hotkey: String) -> some View {
        GridRow {
            Text(title)
                .font(.system(size: 12))
            Text(HotkeyDisplay.symbols(hotkey))
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}

/// First-launch window: where myShot is (the menu bar), the Screen Recording permission with a way
/// to reopen myShot once it is granted, and the main hotkeys. Also shown when a capture is started
/// without the permission. Closing it in any way counts as done.
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let state: WelcomeState
    private var permissionTimer: Timer?
    private let onFinished: () -> Void

    init(
        hotkeys: HotkeyConfigModel,
        onOpenPermissionSettings: @escaping () -> Void,
        onRelaunch: @escaping () -> Void,
        onTryCapture: @escaping () -> Void,
        onFinished: @escaping () -> Void
    ) {
        self.onFinished = onFinished
        let state = WelcomeState(
            hasPermission: ScreenCaptureService.hasPermission(),
            launchAtLogin: LaunchAtLoginService.isEnabled
        )
        self.state = state

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 560),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("欢迎使用 myShot", "Welcome to myShot")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isReleasedWhenClosed = false
        self.window = win
        super.init()
        win.delegate = self

        let view = WelcomeView(
            state: state,
            hotkeys: hotkeys,
            canRelaunch: Bundle.main.bundleURL.pathExtension == "app",
            onOpenPermissionSettings: { [weak self] in
                self?.state.askedForPermission = true
                // The first request shows the system prompt and adds myShot to the list in
                // System Settings; later ones do nothing, so the settings page is opened as well.
                ScreenCaptureService.requestPermission()
                onOpenPermissionSettings()
            },
            onRelaunch: onRelaunch,
            onTryCapture: { [weak self] in
                self?.window.close()
                onTryCapture()
            },
            onSetLaunchAtLogin: { [weak self] enabled in
                self?.setLaunchAtLogin(enabled)
            },
            onDone: { [weak self] in
                self?.window.close()
            }
        )
        let hosting = NSHostingView(rootView: view)
        win.contentView = hosting
        win.setContentSize(hosting.fittingSize)
        win.center()

        // Polled so the step turns green as soon as macOS reports the permission.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            self.refreshPermission()
        }
    }

    func show() {
        refreshPermission()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window.close()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        refreshPermission()
    }

    func windowWillClose(_ notification: Notification) {
        permissionTimer?.invalidate()
        permissionTimer = nil
        onFinished()
    }

    private func refreshPermission() {
        let granted = ScreenCaptureService.hasPermission()
        if state.hasPermission != granted {
            state.hasPermission = granted
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLoginService.setEnabled(enabled)
            state.launchAtLoginError = nil
        } catch {
            state.launchAtLoginError = error.localizedDescription
        }
        // Turned off earlier in Login Items, myShot is registered but waits for the user's OK
        // there: keep the switch on and say where, as Settings does, instead of flipping it back.
        let needsApproval = LaunchAtLoginService.needsApproval
        state.launchAtLogin = LaunchAtLoginService.isEnabled || needsApproval
        if enabled, needsApproval {
            state.launchAtLoginError = L10n.t(
                "需要在“系统设置 › 通用 › 登录项”中允许 myShot。",
                "Allow myShot in System Settings › General › Login Items."
            )
            LaunchAtLoginService.openLoginItemsSettings()
        }
    }
}
