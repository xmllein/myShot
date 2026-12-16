import AppKit
import CoreGraphics
import SwiftUI

final class RecordSessionState: ObservableObject {
    @Published var format: RecordFormat
    @Published var fps: Int
    @Published var captureSystemAudio: Bool
    @Published var captureMicrophone: Bool
    @Published var selectedMicDeviceUID: String?
    @Published var availableMicDevices: [AudioInputDevice] = []
    @Published var defaultMicName: String = ""
    @Published var micLevel: Float = 0
    @Published var cameraPipEnabled: Bool
    @Published var showInputHighlights: Bool
    @Published var showCursor: Bool
    @Published var isRecording: Bool = false
    @Published var isPaused: Bool = false
    @Published var elapsedSeconds: Int = 0
    /// Configured record hotkey, shown as symbols (e.g. "⌥W") in tooltips.
    let recordHotkey: String
    @Published var errorMessage: String? {
        didSet {
            if oldValue != errorMessage {
                onLayoutChange?()
            }
        }
    }
    var onLayoutChange: (() -> Void)?

    init(config: AppConfigModel) {
        self.format = config.record_format
        self.fps = config.record_fps
        self.captureSystemAudio = config.record_system_audio
        self.captureMicrophone = config.record_microphone
        self.selectedMicDeviceUID = config.record_mic_device_uid
        self.cameraPipEnabled = config.record_camera_pip
        self.showInputHighlights = config.record_input_highlights
        self.showCursor = config.capture_cursor
        self.recordHotkey = HotkeyDisplay.symbols(config.hotkeys.capture_record)
        refreshMicDevices()
    }

    func refreshMicDevices() {
        self.availableMicDevices = AudioInputDeviceManager.listInputDevices()
        self.defaultMicName = AudioInputDeviceManager.defaultInputDeviceName() ?? L10n.t("默认麦克风", "Default Mic")
        if let uid = selectedMicDeviceUID, !availableMicDevices.contains(where: { $0.uid == uid }) {
            selectedMicDeviceUID = nil
        }
    }

    var activeMicDisplayName: String {
        if let uid = selectedMicDeviceUID,
           let dev = availableMicDevices.first(where: { $0.uid == uid }) {
            return dev.name
        }
        return defaultMicName
    }

    var formattedTime: String {
        let m = elapsedSeconds / 60
        let s = elapsedSeconds % 60
        return String(format: "%02d:%02d", m, s)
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

            if !state.isRecording {
                // Pre-recording setup bar (iShot "先设置、后录制")
                HStack(spacing: 10) {
                    Picker("", selection: $state.format) {
                        ForEach(RecordFormat.allCases) { fmt in
                            Text(fmt.displayName).tag(fmt)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 126)
                    .onChange(of: state.format) { newFmt in
                        if newFmt == .gif {
                            state.fps = 15
                        } else if state.fps == 15 {
                            state.fps = 30
                        }
                    }

                    Picker("", selection: $state.fps) {
                        Text("15 fps").tag(15)
                        Text("30 fps").tag(30)
                        if state.format != .gif {
                            Text("60 fps").tag(60)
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
                        state.format == .gif ? L10n.t("GIF 格式不含音频", "GIF does not include audio") : L10n.t("录制系统内音", "Capture system audio"),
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
                                    if state.selectedMicDeviceUID == nil {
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
                                            if state.selectedMicDeviceUID == dev.uid {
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
                        if state.showInputHighlights && !RecordInputHighlightController.hasInputMonitoringPermission() {
                            RecordInputHighlightController.requestInputMonitoringPermission()
                            state.errorMessage = L10n.t(
                                "全局按键提示需在「系统设置 > 隐私与安全性 > 输入监控」中授权 myShot",
                                "Global keystroke HUD requires Input Monitoring permission in System Settings"
                            )
                        } else if !state.showInputHighlights {
                            state.errorMessage = nil
                        }
                    } label: {
                        Image(systemName: "command.circle.fill")
                            .font(.system(size: 13.5))
                            .frame(width: 26, height: 26)
                            .background(state.showInputHighlights ? Color.accentColor.opacity(0.22) : Color.clear)
                            .foregroundStyle(state.showInputHighlights ? Color.accentColor : .secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .iconToggleHelp(L10n.t("按键与鼠标点击高亮提示", "Keystroke & Mouse Click Highlights"), isOn: state.showInputHighlights)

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
                    .iconToggleHelp(L10n.t("录制鼠标光标", "Show mouse cursor"), isOn: state.showCursor)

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
                            Text(L10n.t("开始录制", "Start")).font(.system(size: 12, weight: .semibold))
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
                    Text(state.formattedTime)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    Text("\(state.format.displayName) • \(state.fps)fps")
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
                    .help(L10n.t("停止并保存 (\(state.recordHotkey))", "Stop & Save (\(state.recordHotkey))"))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.red.opacity(0.45), lineWidth: 1))
                .shadow(color: .black.opacity(0.28), radius: 12, y: 5)
            }
        }
    }
}

private final class RecordBorderView: NSView {
    var isRecording: Bool = false {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()
        let inset = bounds.insetBy(dx: 1.5, dy: 1.5)
        let path = NSBezierPath(rect: inset)
        NSColor.systemRed.withAlphaComponent(isRecording ? 0.9 : 0.75).setStroke()
        path.lineWidth = 2.0
        if !isRecording {
            path.setLineDash([7, 4], count: 2, phase: 0)
        }
        path.stroke()
    }
}

/// How a recording session ended, reported once through `onFinished`.
enum RecordSessionOutcome {
    case saved(URL)
    case cancelled
    /// Stopping finished but no file could be written (no frames yet, or the writer failed).
    case failed
    /// The system ended the stream; the part recorded until then is in `savedURL` if it could be kept.
    case interrupted(RecordStreamInterruption, savedURL: URL?)
}

final class RecordSessionController {
    let displayID: CGDirectDisplayID
    /// The display's CoreGraphics bounds when the session began, to notice it being resized or removed.
    let displayBounds: CGRect
    private let screenFrame: NSRect
    private let selectionTopLeft: CGRect
    private let scaleFactor: CGFloat
    private let configStore: AppConfigStore
    private let onFinished: (RecordSessionOutcome) -> Void

    private let state: RecordSessionState
    private let recorder = ScreenRecorderService()
    private let borderPanel: NSPanel
    private let borderView: RecordBorderView
    private let controlPanel: NSPanel
    private var countdownHUD: CountdownHUDController?
    private var cameraPipController: RecordCameraPiPController?
    private var cameraPipInitTask: Task<Void, Never>?
    private var inputHighlightController: RecordInputHighlightController?

    private var timer: Timer?
    private var stopRequested = false
    /// Set by `cancel()`, so a recorder start that is still in flight is stopped and discarded.
    private var cancelRequested = false
    /// Set when ScreenCaptureKit ends the stream by itself; the recording is then saved as it stands.
    private var interruption: RecordStreamInterruption?
    /// Wall-clock bookkeeping for the elapsed time, so pauses and timer drift do not skew it.
    private var recordingStartedAt: Date?
    private var pausedSince: Date?
    private var pausedDuration: TimeInterval = 0

    /// Elapsed recording seconds while recording (for the menu bar), nil once it ends.
    var onElapsedChange: ((Int?) -> Void)?
    private var keyMonitor: Any?

    var isCurrentlyRecording: Bool { state.isRecording }

    init(
        screen: NSScreen,
        displayID: CGDirectDisplayID,
        selectionTopLeft: CGRect,
        scaleFactor: CGFloat,
        configStore: AppConfigStore,
        onFinished: @escaping (RecordSessionOutcome) -> Void
    ) {
        self.displayID = displayID
        self.displayBounds = CGDisplayBounds(displayID)
        self.screenFrame = screen.frame
        self.selectionTopLeft = selectionTopLeft
        self.scaleFactor = scaleFactor
        self.configStore = configStore
        self.onFinished = onFinished
        self.state = RecordSessionState(config: configStore.config)

        let sf = screen.frame
        let appKitSel = NSRect(
            x: sf.minX + selectionTopLeft.minX,
            y: sf.maxY - selectionTopLeft.maxY,
            width: selectionTopLeft.width,
            height: selectionTopLeft.height
        )

        // 1. Border strictly outside selection & invisible to ScreenCaptureKit
        let borderRect = appKitSel.insetBy(dx: -5, dy: -5)
        let bView = RecordBorderView(frame: NSRect(origin: .zero, size: borderRect.size))
        self.borderView = bView
        let bPanel = NSPanel(
            contentRect: borderRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        bPanel.level = .screenSaver
        bPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        bPanel.isOpaque = false
        bPanel.backgroundColor = .clear
        bPanel.hasShadow = false
        bPanel.ignoresMouseEvents = true
        bPanel.sharingType = .none
        bPanel.contentView = bView
        self.borderPanel = bPanel

        // 2. Frosted setup / status control bar (invisible to ScreenCaptureKit)
        let cPanel = NSPanel(
            contentRect: NSRect(x: appKitSel.minX, y: max(sf.minY + 18, appKitSel.minY - 56), width: 460, height: 48),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        cPanel.level = .screenSaver
        cPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        cPanel.isOpaque = false
        cPanel.backgroundColor = .clear
        cPanel.hasShadow = false
        cPanel.sharingType = .none
        self.controlPanel = cPanel

        let barView = RecordControlBarView(
            state: state,
            onToggleCameraPip: { [weak self] in self?.toggleCameraPipPreview() },
            onStart: { [weak self] in self?.startRecording() },
            onTogglePause: { [weak self] in self?.togglePause() },
            onStop: { [weak self] in self?.stopAndSave() },
            onCancel: { [weak self] in self?.cancel() }
        )
        let host = NSHostingView(rootView: barView)
        cPanel.contentView = host
        state.onLayoutChange = { [weak self] in
            self?.repositionControlPanelAsync()
        }
        repositionControlPanel(for: appKitSel, fittingSize: host.fittingSize)

        borderPanel.orderFrontRegardless()
        controlPanel.orderFrontRegardless()

        if state.cameraPipEnabled {
            enableCameraPipOverlay(in: appKitSel)
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !self.state.isRecording else { return event }
            if event.keyCode == 53 { self.cancel(); return nil }
            if event.keyCode == 36 || event.keyCode == 76 { self.startRecording(); return nil }
            return event
        }
    }

    private func repositionControlPanelAsync() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let host = self.controlPanel.contentView else { return }
            host.layoutSubtreeIfNeeded()
            self.repositionControlPanel(for: self.appKitSelectionRect, fittingSize: host.fittingSize)
        }
    }

    private func repositionControlPanel(for appKitSel: NSRect, fittingSize: NSSize) {
        let sf = screenFrame
        let cx = max(sf.minX + 12, min(appKitSel.midX - fittingSize.width * 0.5, sf.maxX - fittingSize.width - 12))
        let cy = appKitSel.minY - fittingSize.height - 10 >= sf.minY + 12
            ? appKitSel.minY - fittingSize.height - 10
            : sf.minY + 20
        controlPanel.setFrame(NSRect(x: cx, y: cy, width: fittingSize.width, height: fittingSize.height), display: true)
    }

    private var appKitSelectionRect: NSRect {
        NSRect(
            x: screenFrame.minX + selectionTopLeft.minX,
            y: screenFrame.maxY - selectionTopLeft.maxY,
            width: selectionTopLeft.width,
            height: selectionTopLeft.height
        )
    }

    private func toggleCameraPipPreview() {
        if state.cameraPipEnabled {
            state.cameraPipEnabled = false
            cameraPipController?.close()
            cameraPipController = nil
        } else {
            state.cameraPipEnabled = true
            enableCameraPipOverlay(in: appKitSelectionRect)
        }
    }

    private func enableCameraPipOverlay(in appKitSel: NSRect) {
        guard cameraPipController == nil else { return }
        cameraPipInitTask?.cancel()
        cameraPipInitTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.cameraPipInitTask = nil }
            do {
                let pip = try await RecordCameraPiPController.create(in: appKitSel)
                if self.state.cameraPipEnabled {
                    self.cameraPipController = pip
                    self.state.errorMessage = nil
                } else {
                    pip.close()
                }
            } catch {
                self.state.cameraPipEnabled = false
                self.state.errorMessage = error.localizedDescription
                self.repositionControlPanelAsync()
            }
        }
    }

    private func startRecording() {
        guard countdownHUD == nil, !state.isRecording else { return }

        // Persist user's chosen recording preferences
        configStore.config.record_format = state.format
        configStore.config.record_fps = state.fps
        configStore.config.record_system_audio = state.captureSystemAudio
        configStore.config.record_microphone = state.captureMicrophone
        configStore.config.record_mic_device_uid = state.selectedMicDeviceUID
        configStore.config.record_camera_pip = state.cameraPipEnabled
        configStore.config.record_input_highlights = state.showInputHighlights

        // Hide setup bar during 3-second countdown centered inside the recording region
        controlPanel.orderOut(nil)
        let appKitSel = appKitSelectionRect
        countdownHUD = CountdownHUDController(
            seconds: 3,
            centerIn: appKitSel,
            accentColor: .red,
            subtitle: L10n.t("即将开始录屏", "Recording")
        ) { [weak self] in
            self?.countdownHUD = nil
            self?.beginActualRecording()
        }
    }

    private func beginActualRecording() {
        let appKitSel = appKitSelectionRect
        var createdNewOverlay = false
        if state.showInputHighlights && inputHighlightController == nil {
            inputHighlightController = RecordInputHighlightController(selectionAppKitFrame: appKitSel)
            createdNewOverlay = true
        }

        let stateForLevel = self.state
        recorder.onMicrophoneLevel = { peak in
            DispatchQueue.main.async {
                stateForLevel.micLevel = peak
            }
        }
        // A failed earlier start may have left one behind; only this attempt's stream counts.
        interruption = nil
        recorder.onStreamInterrupted = { [weak self] reason in
            self?.handleStreamInterruption(reason)
        }
        recorder.onGIFFrameLimit = { [weak self] event in
            guard let self, self.state.isRecording else { return }
            switch event {
            case .approaching:
                self.state.errorMessage = L10n.t(
                    "GIF 即将达到长度上限，届时将自动停止并保存",
                    "GIF is near its length limit and will stop and save automatically"
                )
            case .reached:
                self.stopAndSave()
            }
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            // Ensure any in-flight Camera PiP initialization completes so its windowID is captured in SCContentFilter.
            if self.state.cameraPipEnabled, let initTask = self.cameraPipInitTask {
                await initTask.value
            }
            // Allow WindowServer a brief tick to register newly ordered-front overlay windows for SCShareableContent.
            if createdNewOverlay || self.cameraPipController != nil {
                try? await Task.sleep(nanoseconds: 60_000_000)
            }

            var includedIDs: [CGWindowID] = []
            if self.state.cameraPipEnabled, let pip = self.cameraPipController {
                includedIDs.append(pip.windowID)
            }
            if self.state.showInputHighlights, let hl = self.inputHighlightController {
                includedIDs.append(hl.windowID)
            }

            let opts = RecordOptions(
                displayID: self.displayID,
                selectionTopLeft: self.selectionTopLeft,
                scaleFactor: self.scaleFactor,
                format: self.state.format,
                fps: self.state.fps,
                captureSystemAudio: self.state.captureSystemAudio,
                captureMicrophone: self.state.captureMicrophone,
                preferredMicDeviceUID: self.state.selectedMicDeviceUID,
                showCursor: self.state.showCursor,
                includedWindowIDs: includedIDs,
                outputDirectory: self.configStore.config.save_dir
            )

            do {
                _ = try await self.recorder.start(options: opts)
                if self.cancelRequested {
                    // Cancelled while the recorder was starting: discard what it began writing.
                    if let url = await self.recorder.stop() {
                        try? FileManager.default.removeItem(at: url)
                    }
                    return
                }
                self.state.errorMessage = nil
                self.state.isRecording = true
                self.state.isPaused = false
                self.state.elapsedSeconds = 0
                self.recordingStartedAt = Date()
                self.pausedSince = nil
                self.pausedDuration = 0
                self.onElapsedChange?(0)
                self.borderView.isRecording = true
                if self.interruption != nil {
                    // The stream already ended while the recorder was starting: keep what it has.
                    self.stopAndSave()
                    return
                }

                // Show compact active recording pill after SwiftUI updates fittingSize
                self.repositionControlPanelAsync()
                self.controlPanel.orderFrontRegardless()

                // Scheduled from the main actor, so the timer fires on the main run loop and can
                // update state directly. Wrapping this in `Task { @MainActor }` would capture the
                // non-Sendable controller in a @Sendable closure (#SendableClosureCaptures).
                self.timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                    self?.updateElapsed()
                }
            } catch {
                self.inputHighlightController?.close()
                self.inputHighlightController = nil
                guard !self.cancelRequested else { return }
                self.state.errorMessage = L10n.t("启动录屏失败：\(error.localizedDescription)", "Failed to start recording: \(error.localizedDescription)")
                self.repositionControlPanelAsync()
                self.controlPanel.orderFrontRegardless()
            }
        }
    }

    private func togglePause() {
        state.isPaused.toggle()
        recorder.setPaused(state.isPaused)
        inputHighlightController?.isPaused = state.isPaused
        if state.isPaused {
            pausedSince = Date()
        } else if let since = pausedSince {
            pausedDuration += Date().timeIntervalSince(since)
            pausedSince = nil
        }
        updateElapsed()
    }

    private func updateElapsed() {
        guard let start = recordingStartedAt else { return }
        let now = Date()
        let paused = pausedDuration + (pausedSince.map { now.timeIntervalSince($0) } ?? 0)
        let seconds = max(0, Int(now.timeIntervalSince(start) - paused))
        if seconds != state.elapsedSeconds {
            state.elapsedSeconds = seconds
            onElapsedChange?(seconds)
        }
    }

    func stopAndSave() {
        // The GIF frame limit can trigger this while the user also clicks Stop; save only once.
        guard !stopRequested, !cancelRequested else { return }
        stopRequested = true
        timer?.invalidate()
        timer = nil
        Task { @MainActor in
            let url = await recorder.stop()
            teardown()
            if let interruption {
                onFinished(.interrupted(interruption, savedURL: url))
            } else if let url {
                onFinished(.saved(url))
            } else {
                onFinished(.failed)
            }
        }
    }

    /// The stream ended without the user pressing Stop (menu bar indicator, display unplugged,
    /// permission revoked). Save what was recorded instead of leaving the bar counting on.
    private func handleStreamInterruption(_ reason: RecordStreamInterruption) {
        guard interruption == nil, !stopRequested, !cancelRequested else { return }
        interruption = reason
        // Before `isRecording` is set, the start path checks `interruption` and saves from there.
        if state.isRecording {
            stopAndSave()
        }
    }

    func cancel() {
        guard !cancelRequested, !stopRequested else { return }
        cancelRequested = true
        timer?.invalidate()
        timer = nil
        if state.isRecording {
            Task { @MainActor in
                // A cancelled recording must not leave a file behind in the save folder.
                if let url = await recorder.stop() {
                    try? FileManager.default.removeItem(at: url)
                }
                teardown()
                onFinished(.cancelled)
            }
        } else {
            teardown()
            onFinished(.cancelled)
        }
    }

    private func teardown() {
        recordingStartedAt = nil
        onElapsedChange?(nil)
        countdownHUD?.cancel()
        countdownHUD = nil
        cameraPipInitTask?.cancel()
        cameraPipInitTask = nil
        cameraPipController?.close()
        cameraPipController = nil
        inputHighlightController?.close()
        inputHighlightController = nil
        if let mon = keyMonitor {
            NSEvent.removeMonitor(mon)
            keyMonitor = nil
        }
        borderPanel.orderOut(nil)
        controlPanel.orderOut(nil)
    }
}
