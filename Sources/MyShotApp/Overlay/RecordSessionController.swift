import AppKit
import CoreGraphics
import SwiftUI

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
    /// Stopping finished but no file could be written (no frames yet, or the writer failed), or only
    /// one that does not play.
    case failed(UnplayableRecording?)
    /// The system ended the stream; the part recorded until then is in `savedURL` if it could be kept.
    case interrupted(RecordStreamInterruption, savedURL: URL?, unplayable: UnplayableRecording?)
}

/// Weak reference the elapsed-time timer can hold in its @Sendable block. The timer is scheduled
/// and fires on the main run loop, which is the only place the controller is used.
private final class WeakTimerOwner: @unchecked Sendable {
    weak var controller: RecordSessionController?

    init(_ controller: RecordSessionController) {
        self.controller = controller
    }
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
    /// From Start until the recorder has started or failed. Starting takes a moment after the
    /// countdown, and a second Enter in that moment must not start the recorder again.
    private var isStarting = false
    /// Starting the recorder, once the countdown is over; nil before and after.
    private var startTask: Task<Void, Never>?
    private var cameraPipInitAttempt: UUID?
    private var cameraPipController: RecordCameraPiPController?
    private var cameraPipInitTask: Task<Void, Never>?
    private var inputHighlightController: RecordInputHighlightController?

    private var timer: Timer?
    private var stopRequested = false
    /// Set by `cancel()`, so a recorder start that is still in flight is stopped and discarded.
    private var cancelRequested = false
    /// Set when ScreenCaptureKit ends the stream by itself; the recording is then saved as it stands.
    private var interruption: RecordStreamInterruption?
    /// The chosen microphone turned out unusable while the recorder was starting.
    private var chosenMicrophoneNote: MicrophoneChange?
    /// Wall-clock bookkeeping for the elapsed time, so pauses and timer drift do not skew it.
    private var recordingStartedAt: Date?
    private var pausedSince: Date?
    private var pausedDuration: TimeInterval = 0

    /// Elapsed recording seconds while recording (for the menu bar), nil once it ends.
    var onElapsedChange: ((Int?) -> Void)?
    private var keyMonitor: Any?
    /// Held while recording, so a Mac left alone does not turn its display off and end the recording.
    private var sleepPrevention: NSObjectProtocol?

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
            guard let self else { return event }
            let isInOtherWindow = event.window.map { $0 !== self.controlPanel && $0 !== self.borderPanel } ?? false
            guard Self.takesKey(
                event.keyCode,
                isRecording: self.state.isRecording,
                isInOtherWindow: isInOtherWindow,
                isTyping: event.window?.firstResponder is NSText
            ) else { return event }
            if self.state.isRecording {
                // Esc while recording asks before discarding, and a second Esc keeps recording.
                // Once Stop was pressed the recording is being saved and can no longer be discarded.
                guard !self.state.isSaving else { return nil }
                self.state.confirmingDiscard.toggle()
                return nil
            }
            if event.keyCode == 53 { self.cancel() } else { self.startRecording() }
            return nil
        }
    }

    /// Whether a key pressed in myShot is meant for the recording. While recording, a screenshot can
    /// be taken or another myShot window used, and Esc there belongs to that window. The setup bar
    /// is what is being worked on while it shows, so only typing takes Esc and Return from it.
    static func takesKey(_ keyCode: UInt16, isRecording: Bool, isInOtherWindow: Bool, isTyping: Bool) -> Bool {
        switch keyCode {
        case 53: return isRecording ? !isInOtherWindow : !isTyping
        case 36, 76: return !isRecording && !isTyping
        default: return false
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
        // Turning the camera off and on again while it is still starting runs a second setup;
        // the first one must neither keep its camera nor clear the second one's task.
        let attempt = UUID()
        cameraPipInitAttempt = attempt
        cameraPipInitTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.cameraPipInitAttempt == attempt { self.cameraPipInitTask = nil }
            }
            do {
                let pip = try await RecordCameraPiPController.create(in: appKitSel)
                if !Task.isCancelled, self.state.cameraPipEnabled, self.cameraPipController == nil {
                    self.cameraPipController = pip
                    self.state.errorMessage = nil
                } else {
                    pip.close()
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.state.cameraPipEnabled = false
                self.state.errorMessage = error.localizedDescription
                self.repositionControlPanelAsync()
            }
        }
    }

    private func startRecording() {
        guard countdownHUD == nil, !isStarting, !state.isRecording else { return }
        isStarting = true
        // What went wrong before is settled by starting anyway. Not cleared later: a camera that
        // fails while the recorder starts must still be reported.
        state.errorMessage = nil
        // The microphone may have been plugged in or out since the bar opened.
        state.refreshMicDevices()

        // Persist user's chosen recording preferences
        configStore.config.record_format = state.format
        // A GIF at the highest rate it offers leaves a higher stored video rate alone.
        if state.format.supportedFrameRate(configStore.config.record_fps) != state.fps {
            configStore.config.record_fps = state.fps
        }
        configStore.config.record_system_audio = state.captureSystemAudio
        configStore.config.record_microphone = state.captureMicrophone
        configStore.config.record_mic_device_uid = state.selectedMicDeviceUID
        configStore.config.record_camera_pip = state.cameraPipEnabled
        configStore.config.record_input_highlights = state.showInputHighlights
        configStore.config.record_show_cursor = state.showCursor

        // Hide the setup bar during the countdown, centered inside the recording region.
        controlPanel.orderOut(nil)
        guard state.captureMicrophone, state.format != .gif, !ScreenRecorderService.hasMicrophoneAccess else {
            beginCountdown()
            return
        }
        // Asked before the countdown: answered after it, recording would start with the click on
        // "Allow" instead of at 0.
        Task { @MainActor [weak self] in
            do {
                try await ScreenRecorderService.requestMicrophoneAccess()
                guard let self, !self.cancelRequested else { return }
                self.beginCountdown()
            } catch {
                guard let self, !self.cancelRequested else { return }
                self.isStarting = false
                self.reportStartFailure(error)
            }
        }
    }

    private func reportStartFailure(_ error: Error) {
        state.errorMessage = L10n.t("无法开始录屏：\(error.localizedDescription)", "Couldn’t start recording: \(error.localizedDescription)")
        repositionControlPanelAsync()
        controlPanel.orderFrontRegardless()
    }

    private func beginCountdown() {
        let countdown = configStore.config.record_countdown_seconds
        guard countdown > 0 else {
            beginActualRecording()
            return
        }
        let appKitSel = appKitSelectionRect
        countdownHUD = CountdownHUDController(
            seconds: countdown,
            centerIn: appKitSel,
            accentColor: .red,
            subtitle: L10n.t("即将开始录屏", "About to record")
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
        recorder.onMicrophoneChange = { [weak self] change in
            guard let self else { return }
            if case .chosenUnusable = change, !self.state.isRecording {
                // Known while the recorder is still starting: shown once it records.
                self.chosenMicrophoneNote = change
                return
            }
            self.showMicrophoneChange(change)
        }
        chosenMicrophoneNote = nil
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

        startTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.isStarting = false
                self.startTask = nil
            }
            // Ensure any in-flight Camera PiP initialization completes so its windowID is captured in SCContentFilter.
            if self.state.cameraPipEnabled, let initTask = self.cameraPipInitTask {
                await initTask.value
            }
            // Allow WindowServer a brief tick to register newly ordered-front overlay windows for SCShareableContent.
            if createdNewOverlay || self.cameraPipController != nil {
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
            // Cancelled meanwhile: starting the recorder only to discard it could still ask for
            // the microphone.
            guard !self.cancelRequested else { return }
            self.closeCameraIfDisconnected()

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
                preferredMicDeviceUID: self.state.activeMicDeviceUID,
                showCursor: self.state.showCursor,
                includedWindowIDs: includedIDs,
                outputDirectory: self.configStore.config.effectiveRecordSaveDir,
                quality: self.configStore.config.record_quality,
                retina: self.configStore.config.record_retina,
                gifMaxWidth: self.configStore.config.record_gif_max_width
            )

            do {
                _ = try await self.recorder.start(options: opts)
                if self.cancelRequested {
                    // Cancelled while the recorder was starting: discard what it began writing.
                    if let url = await self.recorder.stop() {
                        SecurityScopedFolderAccess.shared.withAccess(toFile: url) {
                            try? FileManager.default.removeItem(at: url)
                        }
                    }
                    return
                }
                self.state.isRecording = true
                self.sleepPrevention = ProcessInfo.processInfo.beginActivity(
                    options: [.userInitiated, .idleDisplaySleepDisabled],
                    reason: "Recording the screen"
                )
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
                if opts.captureMicrophone, opts.format != .gif, opts.preferredMicDeviceUID == nil,
                   self.state.selectedMicDeviceUID != nil, self.state.errorMessage == nil {
                    self.showMicrophoneChange(.chosenMissing(using: self.state.activeMicDisplayName))
                } else if let note = self.chosenMicrophoneNote {
                    self.showMicrophoneChange(note)
                }
                self.chosenMicrophoneNote = nil

                // Scheduled from the main actor, so the timer fires on the main run loop and can
                // update state directly. Timer's block is @Sendable, so the controller is reached
                // through a weak box instead of being captured (#SendableClosureCaptures).
                let owner = WeakTimerOwner(self)
                self.timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
                    owner.controller?.updateElapsed()
                    owner.controller?.closeCameraIfDisconnected()
                }
            } catch {
                self.inputHighlightController?.close()
                self.inputHighlightController = nil
                guard !self.cancelRequested else { return }
                self.reportStartFailure(error)
            }
        }
    }

    /// The recording goes on by itself; the note is there because the voice in it may not.
    private func showMicrophoneChange(_ change: MicrophoneChange) {
        guard state.isRecording, !stopRequested, !cancelRequested else { return }
        let message = change.localizedMessage
        switch change {
        case .switched, .restored, .chosenMissing, .chosenUnusable:
            // Brings the level meter back after `lost`.
            state.captureMicrophone = true
            // The microphone named in the bar.
            state.refreshMicDevices()
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                guard let self, self.state.errorMessage == message else { return }
                self.state.errorMessage = nil
            }
        case .lost:
            // Takes the level meter out of the bar. The saved choice is from the start of recording.
            state.captureMicrophone = false
        }
        state.errorMessage = message
    }

    /// A camera that is unplugged (or an iPhone that leaves) stops sending pictures, and its last
    /// one would stay in the recording until the end.
    private func closeCameraIfDisconnected() {
        guard !stopRequested, !cancelRequested,
              let pip = cameraPipController, !pip.isCameraConnected else { return }
        pip.close()
        cameraPipController = nil
        state.cameraPipEnabled = false
        state.errorMessage = L10n.t(
            "摄像头已断开，录屏继续，但不再有摄像头画面",
            "The camera was disconnected. Recording goes on without it."
        )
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
        state.isSaving = true
        timer?.invalidate()
        timer = nil
        Task { @MainActor in
            let url = await recorder.stop()
            let unplayable = recorder.unplayableRecording
            teardown()
            if let interruption {
                onFinished(.interrupted(interruption, savedURL: url, unplayable: unplayable))
            } else if let url {
                onFinished(.saved(url))
            } else {
                onFinished(.failed(unplayable))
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

    /// How long quitting waits for a recording to be saved. A GIF is only put together at the end,
    /// which can take most of a minute for a long one; a video is finished within seconds.
    static func savingAllowance(for format: RecordFormat) -> TimeInterval {
        format == .gif ? 60 : 10
    }

    var savingAllowance: TimeInterval { Self.savingAllowance(for: state.format) }

    /// Cancels before recording has begun. Returns the start still in progress, if any: once it is
    /// over, the file the recorder had begun is gone from the save folder.
    func cancelSetup() -> Task<Void, Never>? {
        let starting = startTask
        cancel()
        return starting
    }

    func cancel() {
        guard !cancelRequested, !stopRequested else { return }
        cancelRequested = true
        timer?.invalidate()
        timer = nil
        if state.isRecording {
            Task { @MainActor in
                // A cancelled recording must not leave a file behind in the save folder.
                // The recorder has let go of the folder by now, so a sandboxed build needs access again.
                if let url = await recorder.stop() {
                    SecurityScopedFolderAccess.shared.withAccess(toFile: url) {
                        try? FileManager.default.removeItem(at: url)
                    }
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
        if let sleepPrevention {
            ProcessInfo.processInfo.endActivity(sleepPrevention)
            self.sleepPrevention = nil
        }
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
