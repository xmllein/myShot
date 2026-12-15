import AppKit
import CoreGraphics
import SwiftUI

final class RecordSessionState: ObservableObject {
    @Published var format: RecordFormat
    @Published var fps: Int
    @Published var captureSystemAudio: Bool
    @Published var showCursor: Bool
    @Published var isRecording: Bool = false
    @Published var isPaused: Bool = false
    @Published var elapsedSeconds: Int = 0
    @Published var errorMessage: String?

    init(config: AppConfigModel) {
        self.format = config.record_format
        self.fps = config.record_fps
        self.captureSystemAudio = config.record_system_audio
        self.showCursor = config.capture_cursor
    }

    var formattedTime: String {
        let m = elapsedSeconds / 60
        let s = elapsedSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }
}

struct RecordControlBarView: View {
    @ObservedObject var state: RecordSessionState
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
                    .help(state.format == .gif ? L10n.t("GIF 格式不含音频", "GIF does not include audio") : L10n.t("录制系统内音", "Capture system audio"))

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
                    .help(L10n.t("录制鼠标光标", "Show mouse cursor"))

                    Divider().frame(height: 18)

                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("取消 (Esc)", "Cancel (Esc)"))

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

                    Divider().frame(height: 16)

                    Button(action: onTogglePause) {
                        Image(systemName: state.isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 12))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .help(state.isPaused ? L10n.t("继续录制", "Resume") : L10n.t("暂停录制", "Pause"))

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
                    .help(L10n.t("停止并保存 (⌥W)", "Stop & Save (⌥W)"))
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

final class RecordSessionController {
    private let displayID: CGDirectDisplayID
    private let screenFrame: NSRect
    private let selectionTopLeft: CGRect
    private let scaleFactor: CGFloat
    private let configStore: AppConfigStore
    private let onFinished: (URL?) -> Void

    private let state: RecordSessionState
    private let recorder = ScreenRecorderService()
    private let borderPanel: NSPanel
    private let borderView: RecordBorderView
    private let controlPanel: NSPanel
    private var countdownHUD: CountdownHUDController?

    private var timer: Timer?
    private var keyMonitor: Any?

    var isCurrentlyRecording: Bool { state.isRecording }

    init(
        screen: NSScreen,
        displayID: CGDirectDisplayID,
        selectionTopLeft: CGRect,
        scaleFactor: CGFloat,
        configStore: AppConfigStore,
        onFinished: @escaping (URL?) -> Void
    ) {
        self.displayID = displayID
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
            onStart: { [weak self] in self?.startRecording() },
            onTogglePause: { [weak self] in self?.togglePause() },
            onStop: { [weak self] in self?.stopAndSave() },
            onCancel: { [weak self] in self?.cancel() }
        )
        let host = NSHostingView(rootView: barView)
        cPanel.contentView = host
        repositionControlPanel(for: appKitSel, fittingSize: host.fittingSize)

        borderPanel.orderFrontRegardless()
        controlPanel.orderFrontRegardless()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !self.state.isRecording else { return event }
            if event.keyCode == 53 { self.cancel(); return nil }
            if event.keyCode == 36 || event.keyCode == 76 { self.startRecording(); return nil }
            return event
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

    private func startRecording() {
        guard countdownHUD == nil, !state.isRecording else { return }

        // Persist user's chosen recording preferences
        configStore.config.record_format = state.format
        configStore.config.record_fps = state.fps
        configStore.config.record_system_audio = state.captureSystemAudio

        // Hide setup bar during 3-second countdown centered inside the recording region
        controlPanel.orderOut(nil)
        let appKitSel = NSRect(
            x: screenFrame.minX + selectionTopLeft.minX,
            y: screenFrame.maxY - selectionTopLeft.maxY,
            width: selectionTopLeft.width,
            height: selectionTopLeft.height
        )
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
        let opts = RecordOptions(
            displayID: displayID,
            selectionTopLeft: selectionTopLeft,
            scaleFactor: scaleFactor,
            format: state.format,
            fps: state.fps,
            captureSystemAudio: state.captureSystemAudio,
            showCursor: state.showCursor,
            outputDirectory: configStore.config.save_dir
        )

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                _ = try await self.recorder.start(options: opts)
                self.state.errorMessage = nil
                self.state.isRecording = true
                self.state.isPaused = false
                self.state.elapsedSeconds = 0
                self.borderView.isRecording = true

                // Show compact active recording pill
                if let host = self.controlPanel.contentView {
                    let appKitSel = NSRect(
                        x: self.screenFrame.minX + self.selectionTopLeft.minX,
                        y: self.screenFrame.maxY - self.selectionTopLeft.maxY,
                        width: self.selectionTopLeft.width,
                        height: self.selectionTopLeft.height
                    )
                    self.repositionControlPanel(for: appKitSel, fittingSize: host.fittingSize)
                }
                self.controlPanel.orderFrontRegardless()

                let stateRef = self.state
                self.timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
                    DispatchQueue.main.async {
                        if !stateRef.isPaused {
                            stateRef.elapsedSeconds += 1
                        }
                    }
                }
            } catch {
                self.state.errorMessage = L10n.t("启动录屏失败：\(error.localizedDescription)", "Failed to start recording: \(error.localizedDescription)")
                self.controlPanel.orderFrontRegardless()
            }
        }
    }

    private func togglePause() {
        state.isPaused.toggle()
        recorder.setPaused(state.isPaused)
    }

    func stopAndSave() {
        timer?.invalidate()
        timer = nil
        Task { @MainActor in
            let url = await recorder.stop()
            teardown()
            onFinished(url)
        }
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        if state.isRecording {
            Task { @MainActor in
                _ = await recorder.stop()
                teardown()
                onFinished(nil)
            }
        } else {
            teardown()
            onFinished(nil)
        }
    }

    private func teardown() {
        countdownHUD?.cancel()
        countdownHUD = nil
        if let mon = keyMonitor {
            NSEvent.removeMonitor(mon)
            keyMonitor = nil
        }
        borderPanel.orderOut(nil)
        controlPanel.orderOut(nil)
    }
}
