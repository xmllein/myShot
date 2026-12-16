import AppKit
import CoreGraphics
import SwiftUI

@main
struct MyShotMain {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let configStore = AppConfigStore()
    private let historyStore = ScreenshotHistoryStore()
    private let updateChecker = UpdateCheckerService()
    private var statusItem: NSStatusItem?
    private var hotkeyManager: HotkeyManager?
    private var preferencesWindow: NSWindow?
    private var historyWindow: NSWindow?

    private var activeOverlays: [CaptureOverlayController] = []
    private var activeReEditWindow: HistoryReEditWindowController?
    private var activeCountdown: CountdownHUDController?
    private var activeScrollCapture: ScrollCaptureController?
    private var activeRecordSession: RecordSessionController?
    private var activeOCRWindow: OCRResultWindowController?
    private var pins: [UUID: PinWindowController] = [:]
    private var lastSelection: (displayID: CGDirectDisplayID, rect: CGRect)?
    private var activeBeautifySession: Bool = false
    private var terminationPendingOnRecording = false
    private var activeToast: ToastHUDController?

    /// Distributed notification a newly launched instance posts to ask older instances to quit gracefully.
    private static let quitRequestNotification = Notification.Name("io.myshot.app.requestQuit")
    private static let quitRequestPIDKey = "pid"
    /// Longer than the recording-save grace period in `applicationShouldTerminate`, so an older
    /// instance that is finishing a recording gets to exit before this one gives up.
    private static let olderInstanceQuitTimeout: TimeInterval = 15

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleQuitRequest(_:)),
            name: Self.quitRequestNotification,
            object: Bundle.main.bundleIdentifier,
            suspensionBehavior: .deliverImmediately
        )

        // Single instance: ask older instances to quit through their normal termination path
        // (which saves an in-progress recording) instead of force-killing them.
        let myPID = ProcessInfo.processInfo.processIdentifier
        let olderInstances = Bundle.main.bundleIdentifier.map { bundleID in
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0.processIdentifier != myPID }
        } ?? []
        guard !olderInstances.isEmpty else {
            finishLaunching(reloadSharedState: false)
            return
        }
        DistributedNotificationCenter.default().postNotificationName(
            Self.quitRequestNotification,
            object: Bundle.main.bundleIdentifier,
            userInfo: [Self.quitRequestPIDKey: Int(myPID)],
            deliverImmediately: true
        )
        waitForOlderInstancesToQuit(olderInstances, deadline: Date().addingTimeInterval(Self.olderInstanceQuitTimeout))
    }

    private func waitForOlderInstancesToQuit(_ instances: [NSRunningApplication], deadline: Date) {
        let remaining = instances.filter { !$0.isTerminated }
        if remaining.isEmpty {
            // The older instance may have saved config or history after this one loaded them.
            finishLaunching(reloadSharedState: true)
            return
        }
        guard Date() < deadline else {
            // An older instance did not quit (busy, or a version without quit-request support).
            // Leave it running and exit this one, so there is never more than one menu bar icon.
            NSLog("[myShot] Another myShot instance is still running; exiting this one.")
            NSApp.terminate(nil)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200)) { [weak self] in
            self?.waitForOlderInstancesToQuit(remaining, deadline: deadline)
        }
    }

    @objc private func handleQuitRequest(_ notification: Notification) {
        let senderPID = notification.userInfo?[Self.quitRequestPIDKey] as? Int
        guard senderPID != Int(ProcessInfo.processInfo.processIdentifier) else { return }
        NSApp.terminate(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let rec = activeRecordSession, rec.isCurrentlyRecording else {
            return .terminateNow
        }
        // Save the recording before quitting instead of leaving a truncated file behind.
        terminationPendingOnRecording = true
        rec.stopAndSave()
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            self?.completePendingTermination()
        }
        return .terminateLater
    }

    private func completePendingTermination() {
        guard terminationPendingOnRecording else { return }
        terminationPendingOnRecording = false
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        configStore.flushPendingSave()
        ClipboardService.waitForPendingSaves()
        historyStore.waitForPendingWrites()
    }

    private func finishLaunching(reloadSharedState: Bool) {
        if reloadSharedState {
            configStore.reloadFromDisk()
            historyStore.reloadFromDisk()
        }
        configStore.onLanguageChanged = { [weak self] in
            self?.rebuildMenuBarMenu()
            self?.preferencesWindow?.title = L10n.t("myShot 偏好设置", "myShot Preferences")
            self?.historyWindow?.title = L10n.t("myShot 截图历史画廊", "myShot Screenshot History")
        }
        setupMenuBar()
        setupHotkeys()
        AutomationBridge.shared.register { [weak self] action in
            self?.handleAutomationAction(action)
        }
        updateChecker.startAutomaticChecks(
            config: { [weak self] in self?.configStore.config },
            onUpdateFound: { [weak self] release in
                guard let self else { return }
                // A background check must not pop a modal alert over a capture or a recording.
                guard self.activeOverlays.isEmpty, self.activeRecordSession == nil, self.activeScrollCapture == nil else {
                    NSLog("[myShot] Update \(release.tagName) available; alert skipped while a capture is active.")
                    return
                }
                self.presentUpdateAvailableAlert(release)
            }
        )
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if let action = AutomationRouter.parse(url: url) {
                AutomationBridge.shared.dispatch(action)
            }
        }
    }

    private func handleAutomationAction(_ action: AutomationAction) {
        switch action {
        case let .captureArea(delaySeconds, beautify, ocr):
            if let delaySeconds, delaySeconds > 0 {
                startDelayedCapture(overrideSeconds: delaySeconds, beautifyMode: beautify, ocrMode: ocr)
            } else {
                startCapture(initialSelection: nil, delayMs: 80, ocrMode: ocr, beautifyMode: beautify)
            }
        case .captureLastArea:
            startCapture(initialSelection: lastSelection, delayMs: 80)
        case .captureWindowUnderCursor:
            // Triggered by a URL (another app or a web page) and finishes without any overlay:
            // always confirm visibly that the clipboard was replaced.
            captureWindowUnderCursor(confirmVisibly: true)
        case let .delayedCapture(seconds):
            startDelayedCapture(overrideSeconds: seconds)
        case .captureOCR:
            startCapture(initialSelection: nil, delayMs: 80, ocrMode: true)
        case .toggleRecording:
            toggleOrStartRecording(delayMs: 80)
        case .pinFromClipboard:
            pinFromClipboard()
        case .beautifyClipboard:
            beautifyClipboardImage()
        case .openHistory:
            openHistoryGallery()
        case .openPreferences:
            openPreferences()
        case .openSaveDir:
            openSaveDir()
        case .checkForUpdates:
            menuCheckForUpdates()
        }
    }

    // MARK: - Menu Bar (NSStatusItem)

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = AppBrandIcon.menuBarIcon()
            button.imageScaling = .scaleProportionallyDown
            button.toolTip = "myShot"
        }

        self.statusItem = item
        rebuildMenuBarMenu()
    }

    private func rebuildMenuBarMenu() {
        guard let item = statusItem else { return }
        let menu = NSMenu()

        let prefs = NSMenuItem(title: L10n.t("偏好设置与快速上手…", "Preferences & Quick Start…"), action: #selector(openPreferences), keyEquivalent: ",")
        prefs.target = self
        menu.addItem(prefs)

        let historyItem = NSMenuItem(title: L10n.t("截图历史画廊…", "Screenshot History Gallery…"), action: #selector(openHistoryGallery), keyEquivalent: "h")
        historyItem.keyEquivalentModifierMask = [.option]
        historyItem.target = self
        menu.addItem(historyItem)

        menu.addItem(.separator())

        let capture = NSMenuItem(title: L10n.t("区域 / 窗口截图", "Capture Area / Window"), action: #selector(menuCaptureArea), keyEquivalent: "a")
        capture.keyEquivalentModifierMask = [.option]
        capture.target = self
        menu.addItem(capture)

        let lastArea = NSMenuItem(title: L10n.t("截取上次区域", "Capture Last Area"), action: #selector(menuCaptureLastArea), keyEquivalent: "l")
        lastArea.keyEquivalentModifierMask = [.option]
        lastArea.target = self
        menu.addItem(lastArea)

        let cursorWin = NSMenuItem(title: L10n.t("截取光标下窗口", "Capture Window Under Cursor"), action: #selector(menuCaptureWindowUnderCursor), keyEquivalent: "z")
        cursorWin.keyEquivalentModifierMask = [.option]
        cursorWin.target = self
        menu.addItem(cursorWin)

        let pin = NSMenuItem(title: L10n.t("从剪贴板贴图", "Pin from Clipboard"), action: #selector(menuPinFromClipboard), keyEquivalent: "s")
        pin.keyEquivalentModifierMask = [.option]
        pin.target = self
        menu.addItem(pin)

        let delayed = NSMenuItem(title: L10n.t("延时倒计时截图", "Delayed Capture"), action: #selector(menuDelayedCapture), keyEquivalent: "d")
        delayed.keyEquivalentModifierMask = [.option]
        delayed.target = self
        menu.addItem(delayed)

        let ocrItem = NSMenuItem(title: L10n.t("离线 OCR 文字识别", "Offline OCR Text Recognition"), action: #selector(menuCaptureOCR), keyEquivalent: "o")
        ocrItem.keyEquivalentModifierMask = [.option]
        ocrItem.target = self
        menu.addItem(ocrItem)

        let recordItem = NSMenuItem(title: L10n.t("屏幕录制 / GIF", "Screen Recording / GIF"), action: #selector(menuRecordScreen), keyEquivalent: "w")
        recordItem.keyEquivalentModifierMask = [.option]
        recordItem.target = self
        menu.addItem(recordItem)

        menu.addItem(.separator())

        let openDir = NSMenuItem(title: L10n.t("打开保存目录", "Open Save Folder"), action: #selector(openSaveDir), keyEquivalent: "")
        openDir.target = self
        menu.addItem(openDir)

        let perm = NSMenuItem(title: L10n.t("录屏权限设置…", "Screen Recording Privacy…"), action: #selector(openScreenPermissionSettings), keyEquivalent: "")
        perm.target = self
        menu.addItem(perm)

        let checkUpdates = NSMenuItem(title: L10n.t("检查更新…", "Check for Updates…"), action: #selector(menuCheckForUpdates), keyEquivalent: "")
        checkUpdates.target = self
        menu.addItem(checkUpdates)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: L10n.t("退出 myShot", "Quit myShot"), action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
    }

    private func setupHotkeys() {
        let manager = HotkeyManager { [weak self] action in
            guard let self else { return }
            switch action {
            case .captureArea:
                self.startCapture(initialSelection: nil, delayMs: 0)
            case .captureLastArea:
                self.startCapture(initialSelection: self.lastSelection, delayMs: 0)
            case .captureWindowUnderCursor:
                self.captureWindowUnderCursor()
            case .pinFromClipboard:
                self.pinFromClipboard()
            case .captureDelayed:
                self.startDelayedCapture()
            case .captureOCR:
                self.startCapture(initialSelection: nil, delayMs: 0, ocrMode: true)
            case .captureRecord:
                self.toggleOrStartRecording(delayMs: 0)
            case .openHistory:
                self.openHistoryGallery()
            }
        }
        manager.registerAll(from: configStore.config.hotkeys)
        self.hotkeyManager = manager
    }

    // MARK: - Preferences Window

    @objc func openPreferences() {
        configStore.refreshPermission()
        if let win = preferencesWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = PreferencesView(
            store: configStore,
            historyStore: historyStore,
            updateChecker: updateChecker,
            onOpenScreenPermission: { [weak self] in self?.openScreenPermissionSettings() },
            onCheckForUpdates: { [weak self] in
                guard let self else { return }
                self.updateChecker.checkForUpdates(manual: true)
            },
            onTriggerCapture: { [weak self] in
                self?.preferencesWindow?.orderOut(nil)
                self?.startCapture(initialSelection: nil, delayMs: 120)
            },
            onTriggerBeautifyCapture: { [weak self] in
                self?.preferencesWindow?.orderOut(nil)
                self?.startCapture(initialSelection: nil, delayMs: 120, beautifyMode: true)
            },
            onBeautifyClipboard: { [weak self] in
                self?.beautifyClipboardImage()
            },
            onTriggerOCR: { [weak self] in
                self?.preferencesWindow?.orderOut(nil)
                self?.startCapture(initialSelection: nil, delayMs: 120, ocrMode: true)
            },
            onTriggerRecord: { [weak self] in
                self?.preferencesWindow?.orderOut(nil)
                self?.toggleOrStartRecording(delayMs: 120)
            },
            onTriggerPin: { [weak self] in
                self?.pinFromClipboard()
            },
            onTriggerDelayed: { [weak self] in
                self?.startDelayedCapture()
            },
            onOpenSaveDir: { [weak self] in
                self?.openSaveDir()
            },
            onCopyHistoryItem: { [weak self] item in self?.copyHistoryItem(item) },
            onReEditHistoryItem: { [weak self] item in self?.reEditHistoryItem(item) },
            onRePinHistoryItem: { [weak self] item in self?.rePinHistoryItem(item) },
            onSaveOrRevealHistoryItem: { [weak self] item in self?.saveOrRevealHistoryItem(item) }
        )

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 840, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("myShot 偏好设置", "myShot Preferences")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.toolbarStyle = .unified
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        win.contentView = NSHostingView(rootView: rootView)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.preferencesWindow = win
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }

    // MARK: - Screenshot History Gallery & Re-Edit

    @objc func openHistoryGallery() {
        if let win = historyWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = HistoryGalleryView(
            historyStore: historyStore,
            configStore: configStore,
            onCopy: { [weak self] item in self?.copyHistoryItem(item) },
            onReEdit: { [weak self] item in self?.reEditHistoryItem(item) },
            onRePin: { [weak self] item in self?.rePinHistoryItem(item) },
            onSaveOrReveal: { [weak self] item in self?.saveOrRevealHistoryItem(item) }
        )
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("myShot 截图历史画廊", "myShot Screenshot History")
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        win.contentView = NSHostingView(rootView: view)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.historyWindow = win
    }

    private func recordToHistoryIfEnabled(
        image: CGImage,
        rawImage: CGImage? = nil,
        annotations: [AnnotationItem] = [],
        scaleFactor: CGFloat,
        actionKind: HistoryActionKind,
        sourceAppName: String? = nil,
        savedFilePath: String? = nil
    ) {
        guard configStore.config.history_enabled else { return }
        historyStore.record(
            image: image,
            rawImage: rawImage,
            annotations: annotations,
            scaleFactor: scaleFactor,
            actionKind: actionKind,
            sourceAppName: sourceAppName,
            savedFilePath: savedFilePath,
            maxItems: configStore.config.history_max_items
        )
    }

    private func copyHistoryItem(_ item: ScreenshotHistoryItem) {
        guard let cg = historyStore.loadImage(for: item) else { return }
        ClipboardService.copyImage(cg, scaleFactor: CGFloat(item.scaleFactor))
        configStore.statusMessage = L10n.t(
            "已从历史记录复制截图 (\(item.dimensionText))",
            "Copied screenshot from history (\(item.dimensionText))"
        )
    }

    private func rePinHistoryItem(_ item: ScreenshotHistoryItem) {
        guard let cg = historyStore.loadImage(for: item) else { return }
        spawnPin(cgImage: cg, targetDisplayID: nil)
        configStore.statusMessage = L10n.t(
            "已从历史记录重新贴图 (\(item.dimensionText))",
            "Re-pinned screenshot from history (\(item.dimensionText))"
        )
    }

    private func saveOrRevealHistoryItem(_ item: ScreenshotHistoryItem) {
        if let path = item.savedFilePath, FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            return
        }
        guard let cg = historyStore.loadImage(for: item) else { return }
        saveImageToConfiguredFolder(cg, appName: item.sourceAppName) { [weak self] url in
            guard let self, let url else { return }
            configStore.statusMessage = L10n.t(
                "已导出到 \(url.lastPathComponent)",
                "Exported to \(url.lastPathComponent)"
            )
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    /// Encodes and writes on a background queue; `completion` runs on the main queue.
    private func saveImageToConfiguredFolder(_ image: CGImage, appName: String?, completion: @escaping (URL?) -> Void) {
        let config = configStore.config
        ClipboardService.saveImageInBackground(
            image,
            directory: config.save_dir,
            format: config.default_format,
            filenameTemplate: config.filename_template,
            appName: appName,
            completion: completion
        )
    }

    private func reEditHistoryItem(_ item: ScreenshotHistoryItem) {
        guard let rawImg = historyStore.loadRawOrFinalImage(for: item) else { return }
        activeReEditWindow?.close()
        historyWindow?.orderOut(nil)
        preferencesWindow?.orderOut(nil)
        activeReEditWindow = HistoryReEditWindowController(
            rawImage: rawImg,
            annotations: item.annotations,
            scaleFactor: CGFloat(item.scaleFactor),
            config: configStore.config,
            onFinish: { [weak self] result in
                self?.handleOverlayResult(result)
            },
            onClose: { [weak self] in
                self?.activeReEditWindow = nil
            }
        )
    }

    // MARK: - Menu Actions

    @objc private func menuCaptureArea() {
        startCapture(initialSelection: nil, delayMs: 180)
    }

    @objc private func menuCaptureLastArea() {
        startCapture(initialSelection: lastSelection, delayMs: 180)
    }

    @objc private func menuCaptureWindowUnderCursor() {
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(180)) {
            self.captureWindowUnderCursor()
        }
    }

    @objc private func menuPinFromClipboard() {
        pinFromClipboard()
    }

    @objc private func menuDelayedCapture() {
        startDelayedCapture()
    }

    @objc private func menuCaptureOCR() {
        startCapture(initialSelection: nil, delayMs: 180, ocrMode: true)
    }

    @objc private func menuRecordScreen() {
        toggleOrStartRecording(delayMs: 180)
    }

    private func toggleOrStartRecording(delayMs: Int) {
        if let rec = activeRecordSession {
            if rec.isCurrentlyRecording {
                rec.stopAndSave()
            } else {
                rec.cancel()
            }
            return
        }
        startCapture(initialSelection: nil, delayMs: delayMs, ocrMode: false, recordMode: true)
    }

    @objc private func openSaveDir() {
        let url = URL(fileURLWithPath: configStore.config.save_dir, isDirectory: true)
        NSWorkspace.shared.open(url)
    }

    @objc private func openScreenPermissionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Core Capture / Pin / Countdown Flows

    private func ensurePermissionOrPrompt() -> Bool {
        if ScreenCaptureService.hasPermission() {
            configStore.hasScreenPermission = true
            return true
        }
        configStore.hasScreenPermission = false
        configStore.statusMessage = L10n.t("缺少录屏权限，请授权后重启 myShot", "Screen Recording permission required — grant access and relaunch myShot")
        ScreenCaptureService.requestPermission()
        return false
    }

    private func closeAllOverlays() {
        for ov in activeOverlays {
            ov.close()
        }
        activeOverlays.removeAll()
    }

    private func startCapture(
        initialSelection: (displayID: CGDirectDisplayID, rect: CGRect)?,
        delayMs: Int,
        ocrMode: Bool = false,
        recordMode: Bool = false,
        beautifyMode: Bool = false
    ) {
        guard ensurePermissionOrPrompt() else { return }
        closeAllOverlays()
        activeBeautifySession = beautifyMode
        activeScrollCapture?.cancel()
        activeScrollCapture = nil
        activeRecordSession?.cancel()
        activeRecordSession = nil
        preferencesWindow?.orderOut(nil)

        let cursorDisplayID = ScreenCaptureService.screenUnderCursor().map { ScreenCaptureService.displayID(for: $0) }
            ?? CGMainDisplayID()

        let runCapture: () -> Void = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let showCursor = self.configStore.config.capture_cursor
                let captures = await ScreenCaptureService.captureAllDisplays(showCursor: showCursor)
                guard !captures.isEmpty else {
                    self.configStore.statusMessage = L10n.t("截屏失败，请检查录屏权限", "Capture failed — please verify Screen Recording permission")
                    return
                }

                let preferredKeyID = initialSelection?.displayID ?? cursorDisplayID
                var controllers: [CaptureOverlayController] = []

                for capture in captures {
                    let windows = ScreenCaptureService.listVisibleWindows(displayBounds: capture.cgBounds)
                    let initRect = (initialSelection?.displayID == capture.displayID) ? initialSelection?.rect : nil
                    let controller = CaptureOverlayController(
                        capture: capture,
                        windows: windows,
                        config: self.configStore.config,
                        initialSelection: initRect,
                        ocrMode: ocrMode,
                        recordMode: recordMode,
                        beautifyMode: beautifyMode,
                        onSelectionStarted: { [weak self] activeID in
                            guard let self else { return }
                            for other in self.activeOverlays where other.displayID != activeID {
                                other.clearSelection()
                            }
                        }
                    ) { [weak self] result in
                        self?.handleOverlayResult(result)
                    }
                    controllers.append(controller)
                }

                self.activeOverlays = controllers
                for controller in controllers {
                    controller.show(makeKey: controller.displayID == preferredKeyID)
                }
                NSApp.activate(ignoringOtherApps: true)
            }
        }

        if delayMs > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delayMs), execute: runCapture)
        } else {
            runCapture()
        }
    }

    private func handleOverlayResult(_ result: CaptureOverlayResult) {
        closeAllOverlays()
        let wasBeautifySession = activeBeautifySession
        activeBeautifySession = false
        switch result {
        case .cancel:
            configStore.statusMessage = L10n.t("已取消截图", "Capture cancelled")
        case let .copy(payload):
            lastSelection = (payload.displayID, payload.selection)
            if wasBeautifySession {
                deliverBeautifiedOutput(
                    payload.image,
                    scaleFactor: payload.scaleFactor,
                    rawImage: payload.rawCroppedImage,
                    annotations: payload.annotationsLocal,
                    sourceAppName: payload.sourceAppName
                )
            } else {
                ClipboardService.copyImage(payload.image, scaleFactor: payload.scaleFactor)
                recordToHistoryIfEnabled(
                    image: payload.image,
                    rawImage: payload.rawCroppedImage,
                    annotations: payload.annotationsLocal,
                    scaleFactor: payload.scaleFactor,
                    actionKind: .copy,
                    sourceAppName: payload.sourceAppName
                )
                configStore.statusMessage = L10n.t(
                    "已复制 \(payload.image.width)×\(payload.image.height) 高清截图到剪贴板",
                    "Copied \(payload.image.width)×\(payload.image.height) Retina screenshot to clipboard"
                )
            }
        case let .pin(payload):
            lastSelection = (payload.displayID, payload.selection)
            spawnPin(cgImage: payload.image, targetDisplayID: payload.displayID)
            recordToHistoryIfEnabled(
                image: payload.image,
                rawImage: payload.rawCroppedImage,
                annotations: payload.annotationsLocal,
                scaleFactor: payload.scaleFactor,
                actionKind: .pin,
                sourceAppName: payload.sourceAppName
            )
            configStore.statusMessage = L10n.t(
                "已创建悬浮贴图 (\(payload.image.width)×\(payload.image.height))",
                "Pinned floating screenshot (\(payload.image.width)×\(payload.image.height))"
            )
        case let .save(payload):
            lastSelection = (payload.displayID, payload.selection)
            saveImageToConfiguredFolder(payload.image, appName: payload.sourceAppName) { [weak self] url in
                guard let self else { return }
                guard let url else {
                    configStore.statusMessage = L10n.t("保存文件失败", "Failed to save file")
                    return
                }
                if configStore.config.copy_to_clipboard_after_save {
                    ClipboardService.copyImage(payload.image, scaleFactor: payload.scaleFactor)
                }
                recordToHistoryIfEnabled(
                    image: payload.image,
                    rawImage: payload.rawCroppedImage,
                    annotations: payload.annotationsLocal,
                    scaleFactor: payload.scaleFactor,
                    actionKind: .save,
                    sourceAppName: payload.sourceAppName,
                    savedFilePath: url.path
                )
                configStore.statusMessage = L10n.t(
                    "已保存到 \(url.lastPathComponent)",
                    "Saved to \(url.lastPathComponent)"
                )
            }
        case let .ocr(img):
            presentOCR(for: img)
        case let .startScrollCapture(sel, displayID, scaleFactor):
            startScrollCapture(selectionTopLeft: sel, displayID: displayID, scaleFactor: scaleFactor)
        case let .startRecord(sel, displayID, scaleFactor):
            startRecordSession(selectionTopLeft: sel, displayID: displayID, scaleFactor: scaleFactor)
        case let .copyColor(colorStr):
            ClipboardService.copyText(colorStr)
            configStore.statusMessage = L10n.t("已复制色值 \(colorStr)", "Copied color \(colorStr)")
        case let .copyBarcode(payload):
            ClipboardService.copyText(payload)
            configStore.statusMessage = L10n.t("已复制二维码 / 条形码内容", "Copied QR / barcode payload")
        case let .openBarcodeURL(url):
            NSWorkspace.shared.open(url)
            configStore.statusMessage = L10n.t("已打开链接：\(url.absoluteString)", "Opened link: \(url.absoluteString)")
        }
    }

    private func presentOCR(for cgImage: CGImage) {
        activeOCRWindow?.close()
        configStore.statusMessage = L10n.t("正在离线 OCR 识别文字…", "Running offline OCR…")
        activeOCRWindow = OCRResultWindowController(cgImage: cgImage) { [weak self] in
            self?.activeOCRWindow = nil
        }
    }

    private func startRecordSession(selectionTopLeft: CGRect, displayID: CGDirectDisplayID, scaleFactor: CGFloat) {
        guard let screen = NSScreen.screens.first(where: { ScreenCaptureService.displayID(for: $0) == displayID })
                ?? ScreenCaptureService.screenUnderCursor() else {
            return
        }
        configStore.statusMessage = L10n.t(
            "录屏就绪：可先选 MP4/MOV/GIF、帧率与系统内音，再开始录制",
            "Recorder ready: choose MP4/MOV/GIF, FPS, and system audio before starting"
        )
        activeRecordSession = RecordSessionController(
            screen: screen,
            displayID: displayID,
            selectionTopLeft: selectionTopLeft,
            scaleFactor: scaleFactor,
            configStore: configStore
        ) { [weak self] savedURL in
            guard let self else { return }
            self.activeRecordSession = nil
            if self.terminationPendingOnRecording {
                self.completePendingTermination()
                return
            }
            if let url = savedURL {
                self.configStore.statusMessage = L10n.t(
                    "录屏已保存：\(url.lastPathComponent)",
                    "Recording saved: \(url.lastPathComponent)"
                )
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } else {
                self.configStore.statusMessage = L10n.t("已取消录屏", "Recording cancelled")
            }
        }
    }

    private func startScrollCapture(selectionTopLeft: CGRect, displayID: CGDirectDisplayID, scaleFactor: CGFloat) {
        guard let screen = NSScreen.screens.first(where: { ScreenCaptureService.displayID(for: $0) == displayID })
                ?? ScreenCaptureService.screenUnderCursor() else {
            return
        }
        let cgBounds = CGDisplayBounds(displayID)
        configStore.statusMessage = L10n.t(
            "长截图进行中：请向下滚动页面或点击自动滚轮",
            "Scrolling capture active: scroll down or click Auto-Scroll"
        )

        activeScrollCapture = ScrollCaptureController(
            screen: screen,
            displayID: displayID,
            cgBounds: cgBounds,
            selectionTopLeft: selectionTopLeft,
            scaleFactor: scaleFactor,
            config: configStore.config
        ) { [weak self] result in
            guard let self else { return }
            self.activeScrollCapture = nil
            switch result {
            case .cancel:
                self.configStore.statusMessage = L10n.t("已取消长截图", "Scrolling capture cancelled")
            case let .copy(img, sf):
                ClipboardService.copyImage(img, scaleFactor: sf)
                self.recordToHistoryIfEnabled(image: img, scaleFactor: sf, actionKind: .scroll, sourceAppName: "ScrollCapture")
                self.configStore.statusMessage = L10n.t(
                    "已复制长截图 (\(img.width)×\(img.height)) 到剪贴板",
                    "Copied stitched screenshot (\(img.width)×\(img.height)) to clipboard"
                )
            case let .save(img, sf):
                self.saveImageToConfiguredFolder(img, appName: "ScrollCapture") { [weak self] url in
                    guard let self else { return }
                    guard let url else {
                        self.configStore.statusMessage = L10n.t("保存长截图失败", "Failed to save stitched screenshot")
                        return
                    }
                    if self.configStore.config.copy_to_clipboard_after_save {
                        ClipboardService.copyImage(img, scaleFactor: sf)
                    }
                    self.recordToHistoryIfEnabled(image: img, scaleFactor: sf, actionKind: .scroll, sourceAppName: "ScrollCapture", savedFilePath: url.path)
                    self.configStore.statusMessage = L10n.t(
                        "长截图已保存到 \(url.lastPathComponent)",
                        "Stitched screenshot saved to \(url.lastPathComponent)"
                    )
                }
            case let .pin(img, sf):
                self.spawnPin(cgImage: img, targetDisplayID: displayID)
                self.recordToHistoryIfEnabled(image: img, scaleFactor: sf, actionKind: .scroll, sourceAppName: "ScrollCapture")
                self.configStore.statusMessage = L10n.t(
                    "已贴图长截图 (\(img.width)×\(img.height))",
                    "Pinned stitched screenshot (\(img.width)×\(img.height))"
                )
            case let .ocr(img):
                self.presentOCR(for: img)
            }
        }
    }

    private func captureWindowUnderCursor(confirmVisibly: Bool = false) {
        guard ensurePermissionOrPrompt() else { return }
        preferencesWindow?.orderOut(nil)

        let cursor = ScreenCaptureService.currentCursorTopLeft()
        Task { @MainActor in
            let showCursor = self.configStore.config.capture_cursor
            guard let capture = await ScreenCaptureService.captureDisplayUnderCursor(showCursor: showCursor) else {
                self.configStore.statusMessage = L10n.t("光标下窗口截图失败", "Failed to capture window under cursor")
                return
            }
            let displayBounds = capture.cgBounds
            let localCursor = CGPoint(x: cursor.x - displayBounds.origin.x, y: cursor.y - displayBounds.origin.y)
            let windows = ScreenCaptureService.listVisibleWindows(displayBounds: displayBounds)
            guard let target = windows.first(where: { $0.rectTopLeft.contains(localCursor) }) else {
                // Fall back to interactive overlay over empty desktop
                self.startCapture(initialSelection: nil, delayMs: 0)
                return
            }

            let sel = target.rectTopLeft
            self.lastSelection = (capture.displayID, sel)
            let geometry = CaptureGeometry(
                image: capture.image,
                logicalSize: CGSize(width: capture.logicalWidth, height: capture.logicalHeight)
            )
            let cropPx = geometry.pixelRect(for: sel)
            if let exported = ImageExportEngine.renderExport(
                source: capture.image,
                cropPx: cropPx,
                annotations: [],
                scale: Float(geometry.averageScale),
                config: self.configStore.config
            ) {
                ClipboardService.copyImage(exported, scaleFactor: capture.scaleFactor)
                let name = target.title.isEmpty ? target.appName : target.title
                self.recordToHistoryIfEnabled(
                    image: exported,
                    rawImage: capture.image.cropping(to: cropPx),
                    scaleFactor: capture.scaleFactor,
                    actionKind: .window,
                    sourceAppName: target.appName
                )
                self.configStore.statusMessage = L10n.t(
                    "已截取窗口「\(name)」(\(exported.width)×\(exported.height))",
                    "Captured window \"\(name)\" (\(exported.width)×\(exported.height))"
                )
                if confirmVisibly {
                    self.activeToast?.close()
                    self.activeToast = ToastHUDController(message: L10n.t(
                        "已将窗口「\(name)」截图复制到剪贴板",
                        "Copied window \"\(name)\" to the clipboard"
                    ))
                }
            }
        }
    }

    private func deliverBeautifiedOutput(
        _ img: CGImage,
        scaleFactor: CGFloat,
        rawImage: CGImage? = nil,
        annotations: [AnnotationItem] = [],
        sourceAppName: String? = nil
    ) {
        let mode = configStore.config.beautify_output_mode
        switch mode {
        case .clipboard:
            ClipboardService.copyImage(img, scaleFactor: scaleFactor)
            recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName)
            configStore.statusMessage = L10n.t(
                "已复制带壳截图 (\(img.width)×\(img.height)) 到剪贴板",
                "Copied framed mockup (\(img.width)×\(img.height)) to clipboard"
            )
        case .localFile:
            saveImageToConfiguredFolder(img, appName: sourceAppName) { [weak self] url in
                guard let self else { return }
                guard let url else {
                    configStore.statusMessage = L10n.t("保存带壳截图失败", "Failed to save framed mockup")
                    return
                }
                recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName, savedFilePath: url.path)
                configStore.statusMessage = L10n.t(
                    "带壳截图已保存到 \(url.lastPathComponent)",
                    "Framed mockup saved to \(url.lastPathComponent)"
                )
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        case .both:
            ClipboardService.copyImage(img, scaleFactor: scaleFactor)
            saveImageToConfiguredFolder(img, appName: sourceAppName) { [weak self] url in
                guard let self else { return }
                guard let url else {
                    recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName)
                    configStore.statusMessage = L10n.t(
                        "已复制带壳截图到剪贴板（保存本地失败）",
                        "Copied framed mockup (local save failed)"
                    )
                    return
                }
                recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName, savedFilePath: url.path)
                configStore.statusMessage = L10n.t(
                    "带壳截图已保存并复制：\(url.lastPathComponent)",
                    "Framed mockup saved & copied: \(url.lastPathComponent)"
                )
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
    }

    private func beautifyClipboardImage() {
        guard let cg = ClipboardService.readImage() else {
            configStore.statusMessage = L10n.t("剪贴板中没有图片，请先截图或复制一张图片", "No image in clipboard — capture or copy an image first")
            return
        }
        let scale = ScreenCaptureService.screenUnderCursor()?.backingScaleFactor ?? 2.0
        guard let framed = ImageExportEngine.applyBeautifyFrame(
            image: cg,
            scale: scale,
            preset: configStore.config.beautify_preset,
            paddingLogical: CGFloat(configStore.config.beautify_padding_px),
            frameStyle: configStore.config.beautify_frame_style,
            cornerRadiusLogical: CGFloat(max(12, configStore.config.corner_radius_px))
        ) else {
            configStore.statusMessage = L10n.t("生成带壳截图失败", "Failed to render device mockup")
            return
        }
        deliverBeautifiedOutput(framed, scaleFactor: scale)
    }

    private func pinFromClipboard() {
        guard let cg = ClipboardService.readImage() else {
            configStore.statusMessage = L10n.t("剪贴板中没有图片，请先截图或复制一张图片", "No image in clipboard — capture or copy an image first")
            return
        }
        spawnPin(cgImage: cg, targetDisplayID: nil)
        configStore.statusMessage = L10n.t("已从剪贴板创建悬浮贴图", "Pinned image from clipboard")
    }

    private func spawnPin(cgImage: CGImage, targetDisplayID: CGDirectDisplayID?) {
        let controller = PinWindowController(
            cgImage: cgImage,
            targetDisplayID: targetDisplayID,
            defaultOpacity: configStore.config.pin_default_opacity
        ) { [weak self] closedID in
            self?.pins.removeValue(forKey: closedID)
        }
        pins[controller.id] = controller
    }

    private func startDelayedCapture(
        overrideSeconds: Int? = nil,
        beautifyMode: Bool = false,
        ocrMode: Bool = false
    ) {
        guard ensurePermissionOrPrompt() else { return }
        preferencesWindow?.orderOut(nil)
        activeCountdown?.cancel()

        let secs = max(1, overrideSeconds ?? Int(configStore.config.delay_seconds))
        configStore.statusMessage = L10n.t("\(secs) 秒后开始截图…", "Capturing in \(secs)s…")
        activeCountdown = CountdownHUDController(
            seconds: secs,
            subtitle: L10n.t("即将截图", "Capturing")
        ) { [weak self] in
            self?.activeCountdown = nil
            self?.startCapture(initialSelection: nil, delayMs: 0, ocrMode: ocrMode, beautifyMode: beautifyMode)
        }
    }

    @objc private func menuCheckForUpdates() {
        configStore.statusMessage = L10n.t("正在检查 GitHub Releases 更新…", "Checking GitHub Releases for updates…")
        updateChecker.checkForUpdates(manual: true) { [weak self] status in
            guard let self else { return }
            switch status {
            case .updateAvailable(let info):
                self.presentUpdateAvailableAlert(info)
            case .upToDate(let current):
                let alert = NSAlert()
                alert.alertStyle = .informational
                alert.messageText = L10n.t("当前已是最新版本", "You’re Up to Date")
                alert.informativeText = L10n.t(
                    "myShot v\(current) 已是 GitHub Releases 上的最新版本。",
                    "myShot v\(current) is the latest release on GitHub."
                )
                alert.addButton(withTitle: L10n.t("好", "OK"))
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            case .failed(let message):
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = L10n.t("检查更新失败", "Update Check Failed")
                alert.informativeText = message
                alert.addButton(withTitle: L10n.t("前往 GitHub Releases", "Open GitHub Releases"))
                alert.addButton(withTitle: L10n.t("关闭", "Close"))
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn {
                    self.updateChecker.openReleasesPage()
                }
            case .idle, .checking:
                break
            }
        }
    }

    private func presentUpdateAvailableAlert(_ info: GitHubReleaseInfo) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.t("发现新版本：\(info.tagName)", "New Version Available: \(info.tagName)")
        let notesPreview = info.releaseNotes
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(360)
        let current = updateChecker.currentVersionString
        let baseText = L10n.t(
            "当前版本：v\(current) → 最新版本：\(info.tagName)",
            "Current: v\(current) → Latest: \(info.tagName)"
        )
        alert.informativeText = notesPreview.isEmpty ? baseText : "\(baseText)\n\n\(notesPreview)"
        alert.addButton(withTitle: L10n.t("下载新版本", "Download Update"))
        alert.addButton(withTitle: L10n.t("跳过此版本", "Skip This Version"))
        alert.addButton(withTitle: L10n.t("稍后", "Later"))
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            updateChecker.openDownloadPage(for: info)
        } else if response == .alertSecondButtonReturn {
            configStore.config.skipped_update_version = info.tagName
        }
    }
}
