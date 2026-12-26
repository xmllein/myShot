import AppKit
import CoreGraphics
import SwiftUI

// The recording setup bar and live recording pill, and the state they share with RecordSessionController.

final class RecordSessionState: ObservableObject {
    @Published var format: RecordFormat {
        didSet { formatChanged(from: oldValue) }
    }
    @Published var fps: Int
    @Published var captureSystemAudio: Bool
    @Published var captureMicrophone: Bool
    /// The microphone the user chose, nil for the system default. Kept while it is unplugged, so it
    /// is used again once it is back; `activeMicDeviceUID` is the one to use now.
    @Published var selectedMicDeviceUID: String?
    @Published var availableMicDevices: [AudioInputDevice] = []
    @Published var defaultMicName: String = ""
    @Published var micLevel: Float = 0
    @Published var cameraPipEnabled: Bool
    @Published var showInputHighlights: Bool {
        didSet { refreshKeystrokePermission() }
    }
    /// Keystrokes are to be shown, but macOS does not let myShot see those typed in other apps.
    @Published private(set) var keystrokesBlocked: Bool = false {
        didSet {
            if oldValue != keystrokesBlocked {
                onLayoutChange?()
            }
        }
    }
    private let canMonitorKeystrokes: () -> Bool
    @Published var showCursor: Bool
    @Published var isRecording: Bool = false
    @Published var isPaused: Bool = false
    /// Stop was pressed and the file is being finished; the live pill says so in place of its buttons.
    @Published var isSaving: Bool = false {
        didSet {
            if oldValue != isSaving {
                onLayoutChange?()
            }
        }
    }
    @Published var elapsedSeconds: Int = 0 {
        didSet {
            // The hours make the time wider, and the pill's panel is sized to fit it.
            if (oldValue >= 3600) != (elapsedSeconds >= 3600) {
                onLayoutChange?()
            }
        }
    }
    /// The live pill asks "Discard this recording?" in place of its buttons; recording goes on meanwhile.
    @Published var confirmingDiscard: Bool = false {
        didSet {
            if oldValue != confirmingDiscard {
                onLayoutChange?()
            }
        }
    }
    /// Configured record hotkey, shown as symbols (e.g. "⌃⇧W") in tooltips; empty when none is set.
    let recordHotkey: String
    @Published var errorMessage: String? {
        didSet {
            if oldValue != errorMessage {
                onLayoutChange?()
            }
        }
    }
    var onLayoutChange: (() -> Void)?
    /// The frame rate in use before switching to GIF, put back when switching to a video format.
    private var videoFPS: Int?

    init(
        config: AppConfigModel,
        canMonitorKeystrokes: @escaping () -> Bool = RecordInputHighlightController.hasInputMonitoringPermission
    ) {
        self.canMonitorKeystrokes = canMonitorKeystrokes
        self.format = config.record_format
        self.fps = config.record_format.supportedFrameRate(config.record_fps)
        self.captureSystemAudio = config.record_system_audio
        self.captureMicrophone = config.record_microphone
        self.selectedMicDeviceUID = config.record_mic_device_uid
        self.cameraPipEnabled = config.record_camera_pip
        self.showInputHighlights = config.record_input_highlights
        self.showCursor = config.record_show_cursor
        self.recordHotkey = HotkeyDisplay.symbols(config.hotkeys.capture_record)
        // Settings on GIF still hold the video rate; it returns when switching to a video format.
        if config.record_format == .gif, config.record_fps > fps {
            videoFPS = RecordFormat.mp4.supportedFrameRate(config.record_fps)
        }
        refreshMicDevices()
        // The permission may have been taken away since keystrokes were last turned on.
        refreshKeystrokePermission()
    }

    func refreshKeystrokePermission() {
        keystrokesBlocked = showInputHighlights && !canMonitorKeystrokes()
    }

    /// GIF starts at 15 fps, which keeps files small. MP4 and MOV offer the same rates, so going
    /// from one to the other keeps the rate, and coming back from GIF restores it.
    private func formatChanged(from oldFormat: RecordFormat) {
        guard oldFormat != format else { return }
        if format == .gif {
            videoFPS = fps
            fps = 15
        } else if oldFormat == .gif {
            fps = videoFPS ?? (fps == 15 ? 30 : fps)
        }
    }

    func refreshMicDevices() {
        self.availableMicDevices = AudioInputDeviceManager.listInputDevices()
        self.defaultMicName = AudioInputDeviceManager.defaultInputDeviceName() ?? L10n.t("默认麦克风", "Default Microphone")
    }

    /// The chosen microphone if it is connected; nil records from the system default.
    var activeMicDeviceUID: String? {
        selectedMicDeviceUID.flatMap { uid in
            availableMicDevices.contains(where: { $0.uid == uid }) ? uid : nil
        }
    }

    var activeMicDisplayName: String {
        if let uid = activeMicDeviceUID,
           let dev = availableMicDevices.first(where: { $0.uid == uid }) {
            return dev.name
        }
        return defaultMicName
    }

    var formattedTime: String {
        RecordElapsedTime.string(seconds: elapsedSeconds, padsMinutes: true)
    }
}

/// Elapsed recording time in the live pill and the menu bar: "07:05", and "1:07:05" from an hour on.
enum RecordElapsedTime {
    static func string(seconds: Int, padsMinutes: Bool) -> String {
        let hours = seconds / 3600
        let minutes = seconds / 60 % 60
        let rest = seconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, rest)
        }
        return String(format: padsMinutes ? "%02d:%02d" : "%d:%02d", minutes, rest)
    }
}

struct RecordControlBarView: View {
    @ObservedObject var state: RecordSessionState
    let onToggleCameraPip: () -> Void
    let onStart: () -> Void
    let onTogglePause: () -> Void
    let onStop: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            if let err = state.errorMessage {
                Text(err)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(0.88), in: Capsule())
            }

            if !state.isRecording, state.keystrokesBlocked {
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.fill")
                        .foregroundStyle(.orange)
                    Text(L10n.t("要录下按键，需在“输入监控”中允许 myShot；点击波纹不受影响", "Showing keystrokes needs Input Monitoring permission; clicks are shown without it"))
                        .font(.system(size: 11))
                    Button(L10n.t("允许…", "Allow…")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .controlSize(.mini)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                // Back from System Settings.
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    state.refreshKeystrokePermission()
                }
            }

            if !state.isRecording {
                // Pre-recording setup bar (iShot "先设置、后录制")
                HStack(spacing: 10) {
                    Picker(L10n.t("格式", "Format"), selection: $state.format) {
                        ForEach(RecordFormat.allCases) { fmt in
                            Text(fmt.displayName).tag(fmt)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 126)

                    Picker(L10n.t("帧率", "Frame rate"), selection: $state.fps) {
                        ForEach(state.format.frameRates, id: \.self) { rate in
                            Text("\(rate) fps").tag(rate)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 78)

                    Divider().frame(height: 18)

                    Button {
                        state.captureSystemAudio.toggle()
                    } label: {
                        Image(systemName: state.captureSystemAudio && state.format != .gif ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 13))
                            .frame(width: 26, height: 26)
                            .background(state.captureSystemAudio && state.format != .gif ? Color.accentColor.opacity(0.22) : Color.clear)
                            .foregroundStyle(state.format == .gif ? Color.secondary.opacity(0.4) : (state.captureSystemAudio ? Color.accentColor : Color.secondary))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(state.format == .gif)
                    .iconToggleHelp(
                        state.format == .gif ? L10n.t("GIF 格式不含音频", "GIF does not include audio") : L10n.t("录制系统声音", "Record system audio"),
                        label: L10n.t("系统声音", "System audio"),
                        isOn: state.captureSystemAudio && state.format != .gif
                    )

                    HStack(spacing: 1) {
                        Button {
                            state.refreshMicDevices()
                            state.captureMicrophone.toggle()
                        } label: {
                            Image(systemName: state.captureMicrophone && state.format != .gif ? "mic.fill" : "mic.slash.fill")
                                .font(.system(size: 13))
                                .frame(width: 24, height: 26)
                                .background(state.captureMicrophone && state.format != .gif ? Color.accentColor.opacity(0.22) : Color.clear)
                                .foregroundStyle(state.format == .gif ? Color.secondary.opacity(0.4) : (state.captureMicrophone ? Color.accentColor : Color.secondary))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(state.format == .gif)
                        .iconToggleHelp(
                            state.format == .gif
                                ? L10n.t("GIF 格式不含音频", "GIF does not include audio")
                                : L10n.t("录制麦克风：\(state.activeMicDisplayName)", "Record microphone: \(state.activeMicDisplayName)"),
                            isOn: state.captureMicrophone && state.format != .gif
                        )

                        if state.format != .gif {
                            Menu {
                                Button {
                                    state.selectedMicDeviceUID = nil
                                    state.captureMicrophone = true
                                } label: {
                                    if state.activeMicDeviceUID == nil {
                                        Label(L10n.t("跟随系统默认 (\(state.defaultMicName))", "System Default (\(state.defaultMicName))"), systemImage: "checkmark")
                                    } else {
                                        Text(L10n.t("跟随系统默认 (\(state.defaultMicName))", "System Default (\(state.defaultMicName))"))
                                    }
                                }
                                if !state.availableMicDevices.isEmpty {
                                    Divider()
                                    ForEach(state.availableMicDevices) { dev in
                                        Button {
                                            state.selectedMicDeviceUID = dev.uid
                                            state.captureMicrophone = true
                                        } label: {
                                            if state.activeMicDeviceUID == dev.uid {
                                                Label(dev.name, systemImage: "checkmark")
                                            } else {
                                                Text(dev.name)
                                            }
                                        }
                                    }
                                }
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .frame(width: 14, height: 26)
                                    .foregroundStyle(.secondary)
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .iconHelp(L10n.t("选择麦克风", "Choose microphone"))
                        }
                    }

                    Button(action: onToggleCameraPip) {
                        Image(systemName: state.cameraPipEnabled ? "person.crop.circle.fill" : "person.crop.circle")
                            .font(.system(size: 13.5))
                            .frame(width: 26, height: 26)
                            .background(state.cameraPipEnabled ? Color.accentColor.opacity(0.22) : Color.clear)
                            .foregroundStyle(state.cameraPipEnabled ? Color.accentColor : .secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .iconToggleHelp(
                        L10n.t("摄像头画中画：拖动移动，滚轮缩放，双击换形状", "Camera PiP: drag to move, scroll to resize, double-click to change shape"),
                        label: L10n.t("摄像头画中画", "Camera picture-in-picture"),
                        isOn: state.cameraPipEnabled
                    )

                    Button {
                        state.showInputHighlights.toggle()
                        // The row above the bar says what is missing; this makes macOS ask the first time.
                        if state.keystrokesBlocked {
                            RecordInputHighlightController.requestInputMonitoringPermission()
                        }
                    } label: {
                        Image(systemName: AppDistribution.supportsGlobalKeystrokeMonitoring ? "command.circle.fill" : "cursorarrow.click.2")
                            .font(.system(size: 13.5))
                            .frame(width: 26, height: 26)
                            .background(state.showInputHighlights ? Color.accentColor.opacity(0.22) : Color.clear)
                            .foregroundStyle(state.showInputHighlights ? Color.accentColor : .secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .iconToggleHelp(
                        AppDistribution.supportsGlobalKeystrokeMonitoring
                            ? L10n.t("显示按键与点击", "Show keystrokes and clicks")
                            : L10n.t("显示点击波纹", "Show click highlights"),
                        isOn: state.showInputHighlights
                    )

                    Button {
                        state.showCursor.toggle()
                    } label: {
                        Image(systemName: "cursorarrow")
                            .font(.system(size: 13))
                            .frame(width: 26, height: 26)
                            .background(state.showCursor ? Color.accentColor.opacity(0.22) : Color.clear)
                            .foregroundStyle(state.showCursor ? Color.accentColor : .secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .iconToggleHelp(L10n.t("录制鼠标光标", "Record mouse cursor"), isOn: state.showCursor)

                    Divider().frame(height: 18)

                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .iconHelp(L10n.t("取消 (Esc)", "Cancel (Esc)"), label: L10n.t("取消", "Cancel"))

                    Button(action: onStart) {
                        HStack(spacing: 5) {
                            Circle().fill(Color.white).frame(width: 7, height: 7)
                            Text(L10n.t("开始录制", "Start Recording")).font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.red)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("开始录制 (Enter)", "Start Recording (Enter)"))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.2), lineWidth: 1))
                .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
            } else {
                // Active recording compact pill
                HStack(spacing: 10) {
                    Circle()
                        .fill(state.isPaused ? Color.orange : Color.red)
                        .frame(width: 8, height: 8)
                        .accessibilityElement()
                        .iconHelp(state.isPaused ? L10n.t("录屏已暂停", "Recording paused") : L10n.t("正在录屏", "Recording"))
                    Text(state.formattedTime)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    Text("\(state.format.displayName) • \(state.fps) fps")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    if state.captureMicrophone && state.format != .gif {
                        HStack(spacing: 3) {
                            Image(systemName: "mic.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(state.micLevel > 0.03 ? Color.green : Color.secondary)
                            Capsule()
                                .fill(Color.secondary.opacity(0.25))
                                .frame(width: 24, height: 5)
                                .overlay(alignment: .leading) {
                                    Capsule()
                                        .fill(state.micLevel > 0.7 ? Color.orange : Color.green)
                                        .frame(width: max(3, CGFloat(min(1.0, state.micLevel * 2.2)) * 24), height: 5)
                                }
                        }
                        .accessibilityElement(children: .ignore)
                        .iconHelp(L10n.t("麦克风已开启：\(state.activeMicDisplayName)", "Microphone on: \(state.activeMicDisplayName)"))
                    }

                    if state.captureSystemAudio && state.format != .gif {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .iconHelp(L10n.t("正在录制系统声音", "Recording system audio"))
                    }

                    if state.cameraPipEnabled {
                        Image(systemName: "video.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.green)
                            .iconHelp(L10n.t("摄像头已开启", "Camera on"))
                    }

                    Divider().frame(height: 16)

                    if state.isSaving {
                        savingIndicator
                    } else if state.confirmingDiscard {
                        discardConfirmation
                    } else {
                        liveButtons
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.red.opacity(0.45), lineWidth: 1))
                .shadow(color: .black.opacity(0.28), radius: 12, y: 5)
            }
        }
    }

    private var stopHelp: String {
        state.recordHotkey.isEmpty
            ? L10n.t("停止并保存", "Stop and Save")
            : L10n.t("停止并保存 (\(state.recordHotkey))", "Stop and Save (\(state.recordHotkey))")
    }

    /// Pause, Discard and Stop. Discard sits away from Stop and asks first, so a missed click on
    /// Stop never throws the recording away.
    @ViewBuilder
    private var liveButtons: some View {
        Button {
            state.confirmingDiscard = true
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 11.5))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .iconHelp(L10n.t("放弃这段录屏… (Esc)", "Discard Recording… (Esc)"))

        Button(action: onTogglePause) {
            Image(systemName: state.isPaused ? "play.fill" : "pause.fill")
                .font(.system(size: 12))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .iconHelp(state.isPaused ? L10n.t("继续录制", "Resume") : L10n.t("暂停录制", "Pause"))

        Button(action: onStop) {
            HStack(spacing: 4) {
                Image(systemName: "stop.fill").font(.system(size: 10))
                Text(L10n.t("停止", "Stop")).font(.system(size: 12, weight: .semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.red)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(stopHelp)
    }

    /// Finishing a long GIF can take a moment, during which Stop, Pause and Discard do nothing.
    private var savingIndicator: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.small)
            Text(L10n.t("正在保存…", "Saving…"))
                .font(.system(size: 12, weight: .medium))
        }
    }

    /// Asked in the pill itself rather than in an alert, which the recording overlays could cover.
    @ViewBuilder
    private var discardConfirmation: some View {
        Text(L10n.t("放弃这段录屏？", "Discard this recording?"))
            .font(.system(size: 12, weight: .medium))

        Button(L10n.t("保留", "Keep")) {
            state.confirmingDiscard = false
        }
        .controlSize(.small)
        .help(L10n.t("保留录屏，继续录制 (Esc)", "Keep the recording and go on (Esc)"))

        Button(action: onCancel) {
            Text(L10n.t("放弃", "Discard"))
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.red)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(L10n.t("删除这段录屏，不保存", "Delete the recording without saving it"))
    }
}
