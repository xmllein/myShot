import AppKit
import CoreGraphics
import SwiftUI
import UniformTypeIdentifiers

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

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let configStore = AppConfigStore()
    /// Images it does not list are dealt with in `finishLaunching`: until older instances have
    /// quit, one may be a capture they are about to list.
    private let historyStore = ScreenshotHistoryStore(settlesImages: false)
    private let updateChecker = UpdateCheckerService()
    private var statusItem: NSStatusItem?
    private var recordMenuItem: NSMenuItem?
    private var delayedCaptureMenuItem: NSMenuItem?
    private var closePinsMenuItem: NSMenuItem?
    private var reopenPinMenuItem: NSMenuItem?
    /// The pin closed last, or all of them after *Close All Pins*, for *Reopen Closed Pin*.
    private var lastClosedPins: [ClosedPin] = []
    private var recentMenuItem: NSMenuItem?
    private var hotkeyManager: HotkeyManager?
    private var preferencesWindow: NSWindow?
    private var historyWindow: NSWindow?

    private var activeOverlays: [CaptureOverlayController] = []
    /// Open editor windows: the latest, and earlier ones that still hold unsaved changes.
    private var editorWindows: [HistoryReEditWindowController] = []
    private var activeCountdown: CountdownHUDController?
    /// Between asking for a capture and its overlays opening (the screen is being read).
    private var isCaptureStarting = false
    /// Counts captures started, so one still reading the screen gives way to a later one.
    private var captureAttempt = 0
    /// A window is being captured; pressing the hotkey again meanwhile would copy it twice.
    private var isCapturingWindow = false
    private var activeScrollCapture: ScrollCaptureController?
    private var activeRecordSession: RecordSessionController?
    private var activeOCRWindow: OCRResultWindowController?
    private var pins: [UUID: PinWindowController] = [:]
    private var lastSelection: (displayID: CGDirectDisplayID, rect: CGRect)?
    private var activeBeautifySession: Bool = false
    /// What quitting still waits for; empty unless the user asked to quit.
    private enum TerminationWait { case recording, trimming }
    private var terminationWaits: Set<TerminationWait> = []
    /// "Open Image…" was chosen: its panel is open, or opens once nothing is being captured.
    private var isOpeningImage = false
    /// The question whether to quit is open; asking to quit again meanwhile changes nothing.
    private var isAskingToQuit = false
    private var activeToast: ToastHUDController?
    private var activeThumbnail: CaptureThumbnailController?
    /// The windows trimming finished recordings, one per recording.
    private var trimWindows: [RecordingTrimWindowController] = []
    private var welcomeWindow: WelcomeWindowController?

    /// Distributed notification a newly launched instance posts to ask older instances to quit gracefully.
    private static let quitRequestNotification = Notification.Name("io.myshot.app.requestQuit")
    private static let quitRequestPIDKey = "pid"
    /// Longer than the recording-save grace period in `applicationShouldTerminate`, so an older
    /// instance that is finishing a recording gets to exit before this one gives up.
    private static let olderInstanceQuitTimeout: TimeInterval = RecordSessionController.savingAllowance(for: .gif) + 5

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleQuitRequest(_:)),
            name: Self.quitRequestNotification,
            object: nil,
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
        // In App Sandbox, DistributedNotificationCenter drops notifications with a non-nil userInfo.
        // Encode "<bundleID>:<pid>" in `object` and pass `userInfo: nil` so relaunch works both
        // inside and outside App Sandbox.
        let bundleID = Bundle.main.bundleIdentifier ?? "io.myshot.app"
        DistributedNotificationCenter.default().postNotificationName(
            Self.quitRequestNotification,
            object: "\(bundleID):\(myPID)",
            userInfo: nil,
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
        let bundleID = Bundle.main.bundleIdentifier ?? "io.myshot.app"
        let senderPID: Int?
        if let object = notification.object as? String {
            if object == bundleID {
                senderPID = notification.userInfo?[Self.quitRequestPIDKey] as? Int
            } else if object.hasPrefix("\(bundleID):") {
                senderPID = Int(object.dropFirst(bundleID.count + 1))
            } else {
                return
            }
        } else {
            return
        }
        guard senderPID != Int(ProcessInfo.processInfo.processIdentifier) else { return }
        NSApp.terminate(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard terminationWaits.isEmpty else { return .terminateLater }
        guard confirmsQuitting() else { return .terminateCancel }
        waitForTrimmedRecordings()
        if let rec = activeRecordSession {
            waitForRecording(rec)
        }
        return terminationWaits.isEmpty ? .terminateNow : .terminateLater
    }

    private func waitForRecording(_ rec: RecordSessionController) {
        let allowance = rec.savingAllowance
        if rec.isCurrentlyRecording {
            // Save the recording before quitting instead of leaving a truncated file behind.
            terminationWaits.insert(.recording)
            rec.stopAndSave()
        } else {
            // One that is just starting may have begun its file already: let it be removed.
            guard let starting = rec.cancelSetup() else { return }
            terminationWaits.insert(.recording)
            Task { @MainActor [weak self] in
                await starting.value
                self?.finishTerminationWait(.recording)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + allowance) { [weak self] in
            self?.finishTerminationWait(.recording)
        }
    }

    /// A trimmed recording still being written would be lost, and its hidden unfinished file would
    /// stay in the save folder. One that takes too long is given up; the original is untouched.
    private func waitForTrimmedRecordings() {
        guard trimWindows.contains(where: \.isExporting) else { return }
        terminationWaits.insert(.trimming)
        showFeedback(L10n.t("正在保存剪辑，完成后退出", "Saving the trimmed recording, then quitting"), force: true)
        let limit = RecordingTrimWindowController.quitAllowance
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) { [weak self] in
            guard let self, self.terminationWaits.contains(.trimming) else { return }
            self.trimWindows.forEach { $0.cancelExport() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + limit + 5) { [weak self] in
            self?.finishTerminationWait(.trimming)
        }
    }

    /// Whether quitting may go ahead: asks first when it would lose annotations, a scrolling
    /// capture, or edits in a window that is still open.
    private func confirmsQuitting() -> Bool {
        guard !isAskingToQuit, mayDiscardOpenCapture(for: .quit) else { return false }
        let editors = editorWindows.filter(\.hasUnsavedEdits)
        let texts = OCRResultWindowController.withUncopiedEdits
        guard !editors.isEmpty || !texts.isEmpty else { return true }

        // Nothing is lost with these, and they would cover the question.
        closeAllOverlays()
        activeScrollCapture?.cancel()
        isAskingToQuit = true
        defer { isAskingToQuit = false }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.t("退出会丢失未保存的修改", "Quitting Loses Unsaved Changes")
        var lines: [String] = []
        if !editors.isEmpty {
            lines.append(L10n.t(
                "\(editors.count) 个编辑窗口有未保存的标注。",
                editors.count == 1 ? "1 editor window has unsaved annotations." : "\(editors.count) editor windows have unsaved annotations."
            ))
        }
        if !texts.isEmpty {
            lines.append(L10n.t(
                "\(texts.count) 个识别文字窗口有改过但没复制的文字。",
                texts.count == 1 ? "1 Recognize Text window has edits that were not copied." : "\(texts.count) Recognize Text windows have edits that were not copied."
            ))
        }
        alert.informativeText = lines.joined(separator: "\n")
        alert.addButton(withTitle: L10n.t("取消", "Cancel")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L10n.t("放弃修改并退出", "Discard and Quit")).hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn { return true }
        editors.forEach { $0.bringToFront() }
        texts.forEach { $0.bringToFront() }
        return false
    }

    private func finishTerminationWait(_ wait: TerminationWait) {
        guard terminationWaits.remove(wait) != nil, terminationWaits.isEmpty else { return }
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        // In this order: a finished save adds its capture to history.
        ClipboardService.waitForPendingSaves()
        historyStore.waitForPendingWrites()
        configStore.flushPendingSave()
    }

    private func finishLaunching(reloadSharedState: Bool) {
        if reloadSharedState {
            configStore.reloadFromDisk()
            historyStore.reloadFromDisk()
        } else {
            historyStore.settleUnlistedImages()
        }
        historyStore.onProblem = { [weak self] message in
            self?.showFeedback(message, isError: true)
        }
        configStore.onProblem = { [weak self] message in
            self?.showFeedback(message, isError: true)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        configStore.onLanguageChanged = { [weak self] in
            self?.setupMainMenu()
            self?.rebuildMenuBarMenu()
            self?.preferencesWindow?.title = L10n.t("myShot 设置", "myShot Settings")
            self?.historyWindow?.title = L10n.t("myShot 截图历史", "myShot Screenshot History")
        }
        setupMainMenu()
        setupMenuBar()
        setupHotkeys()
        AutomationBridge.shared.register { [weak self] action in
            self?.handleAutomationAction(action)
        }
        if AppDistribution.supportsInAppUpdateChecks {
            updateChecker.startAutomaticChecks(
                config: { [weak self] in self?.configStore.config },
                onUpdateFound: { [weak self] release in
                    // A background check must not pop a modal alert over a capture or a recording.
                    self?.presentWhenIdle(retryAfter: 30) { [weak self] in
                        self?.presentUpdateAvailableAlert(release)
                    }
                }
            )
        }
        if !configStore.config.onboarding_completed {
            showWelcome()
        }
    }

    /// The welcome window: shown on first launch, and when a capture needs a permission myShot lacks.
    private func showWelcome() {
        if let welcomeWindow {
            welcomeWindow.show()
            return
        }
        let controller = WelcomeWindowController(
            hotkeys: configStore.config.hotkeys,
            onOpenPermissionSettings: { [weak self] in self?.openScreenPermissionSettings() },
            onRelaunch: { [weak self] in self?.relaunch() },
            onTryCapture: { [weak self] in
                self?.startCapture(initialSelection: nil, delayMs: 250)
            },
            onFinished: { [weak self] in
                guard let self else { return }
                self.welcomeWindow = nil
                if !self.configStore.config.onboarding_completed {
                    self.configStore.config.onboarding_completed = true
                }
            }
        )
        welcomeWindow = controller
        controller.show()
    }

    /// macOS applies a new Screen Recording permission only to a freshly started process. The new
    /// instance asks this one to quit through the normal path (see `applicationDidFinishLaunching`).
    private func relaunch() {
        configStore.saveToDisk()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration, completionHandler: nil)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // An image opened with myShot from Finder (Open With, or dropped on its icon) opens in the
        // editor; with several, the first one does.
        if let imageURL = urls.first(where: ImageFileLoader.isImageFile) {
            if let activity = longCaptureActivity {
                let name = imageURL.lastPathComponent
                showFeedback(L10n.t(
                    "\(activity.zh)结束后打开 \(name)",
                    "\(name) opens once \(activity.en) ends"
                ), force: true, aboveCapture: true)
            }
            presentWhenIdle(retryAfter: 1) { [weak self] in
                self?.openImageFile(imageURL)
            }
        }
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
            captureLastArea(delayMs: 80)
        case .captureWindowUnderCursor:
            // Triggered by a URL (another app or a web page) and finishes without any overlay:
            // always confirm visibly that the clipboard was replaced.
            captureWindowUnderCursor(confirmVisibly: true)
        case .captureFullScreen:
            captureFullScreen(delayMs: 80)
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
        case let .openPreferences(tab):
            if let tab, let category = PrefCategory.fromAutomationTab(tab) {
                configStore.requestedPreferencesCategory = category
            }
            openPreferences()
        case .openSaveDir:
            openSaveDir()
        case .checkForUpdates:
            if AppDistribution.supportsInAppUpdateChecks {
                menuCheckForUpdates()
            }
        }
    }

    // MARK: - Main Menu (never visible)

    /// An accessory app shows no menu bar, but AppKit still routes ⌘C / ⌘V / ⌘X / ⌘A / ⌘Z and ⌘W
    /// through `NSApp.mainMenu`. Without it those shortcuts do nothing in text fields (OCR result,
    /// annotation text, Preferences, history search) and windows cannot be closed from the keyboard.
    /// The capture canvas and pins claim their own ⌘Z / ⌘C / ⌘S first in `performKeyEquivalent`,
    /// so this menu only serves text fields and ordinary windows.
    /// There is deliberately no Quit item: ⌘Q must not end a capture or a recording by accident.
    private func setupMainMenu() {
        let mainMenu = NSMenu()

        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            item.submenu = menu
            mainMenu.addItem(item)
            return menu
        }

        func add(
            _ menu: NSMenu,
            _ title: String,
            _ action: Selector,
            _ key: String,
            _ modifiers: NSEvent.ModifierFlags = .command,
            target: AnyObject? = nil
        ) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            item.target = target
            menu.addItem(item)
        }

        // AppKit treats the first submenu as the application menu.
        let appMenu = submenu("myShot")
        add(appMenu, L10n.t("设置…", "Settings…"), #selector(openPreferences), ",", target: self)

        let editMenu = submenu(L10n.t("编辑", "Edit"))
        add(editMenu, L10n.t("撤销", "Undo"), Selector(("undo:")), "z")
        add(editMenu, L10n.t("重做", "Redo"), Selector(("redo:")), "z", [.command, .shift])
        editMenu.addItem(.separator())
        add(editMenu, L10n.t("剪切", "Cut"), #selector(NSText.cut(_:)), "x")
        add(editMenu, L10n.t("复制", "Copy"), #selector(NSText.copy(_:)), "c")
        add(editMenu, L10n.t("粘贴", "Paste"), #selector(NSText.paste(_:)), "v")
        add(editMenu, L10n.t("全选", "Select All"), #selector(NSText.selectAll(_:)), "a")

        let windowMenu = submenu(L10n.t("窗口", "Window"))
        add(windowMenu, L10n.t("关闭", "Close"), #selector(NSWindow.performClose(_:)), "w")
        add(windowMenu, L10n.t("最小化", "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m")

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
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
        applyMenuBarIconVisibility()
        configStore.onMenuBarIconVisibilityChanged = { [weak self] in
            self?.applyMenuBarIconVisibility()
        }
    }

    /// The icon can be hidden in Settings; it still shows while recording, where it is the timer
    /// and the way to stop.
    private func applyMenuBarIconVisibility() {
        let recording = activeRecordSession?.isCurrentlyRecording == true
        statusItem?.isVisible = !configStore.config.hide_menu_bar_icon || recording
    }

    /// Opening myShot again (Finder, Spotlight) while it runs shows Settings, the way back when
    /// the menu bar icon is hidden. Pins count as visible windows, so `flag` is not consulted.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openPreferences()
        return false
    }

    private func rebuildMenuBarMenu() {
        guard let item = statusItem else { return }
        let menu = NSMenu()
        let hotkeys = configStore.config.hotkeys

        @discardableResult
        func add(_ zh: String, _ en: String, _ action: Selector, hotkey: String? = nil) -> NSMenuItem {
            let menuItem = NSMenuItem(title: L10n.t(zh, en), action: action, keyEquivalent: "")
            if let hotkey, let equivalent = HotkeyDisplay.menuKeyEquivalent(hotkey) {
                menuItem.keyEquivalent = equivalent.key
                menuItem.keyEquivalentModifierMask = equivalent.modifiers
            }
            menuItem.target = self
            menu.addItem(menuItem)
            return menuItem
        }

        // Actions first, then places, then the app itself (Settings, updates, Quit) at the bottom,
        // the order macOS menu bar extras usually follow.
        add("截图", "Capture", #selector(menuCaptureArea), hotkey: hotkeys.capture_area)
        add("截取上次区域", "Capture Last Area", #selector(menuCaptureLastArea), hotkey: hotkeys.capture_last_area)
        add("截取光标下窗口", "Capture Window Under Cursor", #selector(menuCaptureWindowUnderCursor), hotkey: hotkeys.capture_window_under_cursor)
        add("全屏截图", "Capture Full Screen", #selector(menuCaptureFullScreen), hotkey: hotkeys.capture_full_screen)
        delayedCaptureMenuItem = add("延时截图", "Delayed Capture", #selector(menuDelayedCapture), hotkey: hotkeys.capture_delayed)
        add("长截图", "Scrolling Capture", #selector(menuScrollCapture), hotkey: hotkeys.scroll_capture)

        menu.addItem(.separator())

        add("识别文字", "Recognize Text", #selector(menuCaptureOCR), hotkey: hotkeys.capture_ocr)
        recordMenuItem = add("开始录屏", "Start Recording", #selector(menuRecordScreen), hotkey: hotkeys.capture_record)
        add("从剪贴板贴图", "Pin from Clipboard", #selector(menuPinFromClipboard), hotkey: hotkeys.pin_from_clipboard)
        add("给剪贴板图片加壳", "Frame Clipboard Image", #selector(menuBeautifyClipboard), hotkey: hotkeys.frame_clipboard)
        add("打开图片…", "Open Image…", #selector(menuOpenImage))
        closePinsMenuItem = add("关闭全部贴图", "Close All Pins", #selector(closeAllPins))
        reopenPinMenuItem = add("重新打开关闭的贴图", "Reopen Closed Pin", #selector(reopenLastClosedPins))

        menu.addItem(.separator())

        let recent = NSMenuItem(title: L10n.t("最近截图", "Recent Captures"), action: nil, keyEquivalent: "")
        recent.submenu = NSMenu()
        menu.addItem(recent)
        recentMenuItem = recent
        add("截图历史", "History", #selector(openHistoryGallery), hotkey: hotkeys.open_history)
        add("打开保存文件夹", "Open Save Folder", #selector(openSaveDir))

        menu.addItem(.separator())

        let prefs = NSMenuItem(title: L10n.t("设置…", "Settings…"), action: #selector(openPreferences), keyEquivalent: ",")
        prefs.target = self
        menu.addItem(prefs)
        if AppDistribution.supportsInAppUpdateChecks {
            add("检查更新…", "Check for Updates…", #selector(menuCheckForUpdates))
        }
        let quit = NSMenuItem(title: L10n.t("退出", "Quit"), action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        menu.delegate = self
        item.menu = menu
        refreshDynamicMenuItems()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshDynamicMenuItems()
    }

    /// Items whose text or visibility follows what is going on right now.
    private func refreshDynamicMenuItems() {
        let recording = activeRecordSession?.isCurrentlyRecording == true
        recordMenuItem?.title = recording
            ? L10n.t("停止录屏", "Stop Recording")
            : L10n.t("开始录屏", "Start Recording")
        delayedCaptureMenuItem?.title = activeCountdown != nil
            ? L10n.t("取消延时截图", "Cancel Delayed Capture")
            : L10n.t("延时截图", "Delayed Capture")
        closePinsMenuItem?.isHidden = pins.isEmpty
        closePinsMenuItem?.title = L10n.t("关闭全部贴图（\(pins.count)）", "Close All Pins (\(pins.count))")
        reopenPinMenuItem?.isHidden = lastClosedPins.isEmpty
        reopenPinMenuItem?.title = lastClosedPins.count > 1
            ? L10n.t("重新打开关闭的贴图（\(lastClosedPins.count)）", "Reopen Closed Pins (\(lastClosedPins.count))")
            : L10n.t("重新打开关闭的贴图", "Reopen Closed Pin")
        refreshRecentCapturesMenu()
    }

    /// The last few history entries: click copies one, ⌥-click pins it.
    private func refreshRecentCapturesMenu() {
        guard let recentMenuItem, let submenu = recentMenuItem.submenu else { return }
        let items = Array(historyStore.items.prefix(Self.recentMenuCount))
        recentMenuItem.isHidden = items.isEmpty || !configStore.config.history_enabled
        submenu.removeAllItems()
        guard !recentMenuItem.isHidden else { return }

        let header = NSMenuItem(title: L10n.t("点击复制，按住 ⌥ 点击贴图", "Click to copy, ⌥-click to pin"), action: nil, keyEquivalent: "")
        header.isEnabled = false
        submenu.addItem(header)
        let isEnglish = configStore.isEnglish
        for entry in items {
            let title = "\(entry.displaySourceName(isEnglish: isEnglish))  ·  \(HistoryDateText.string(for: entry.createdAt, isEnglish: isEnglish))"
            let copyItem = NSMenuItem(title: title, action: #selector(menuCopyRecent(_:)), keyEquivalent: "")
            copyItem.target = self
            copyItem.representedObject = entry.id
            copyItem.toolTip = entry.note.isEmpty ? entry.dimensionText : "\(entry.dimensionText) — \(entry.note)"
            submenu.addItem(copyItem)
            setRecentThumbnail(on: copyItem, for: entry)

            let pinItem = NSMenuItem(title: L10n.t("贴图：", "Pin: ") + title, action: #selector(menuPinRecent(_:)), keyEquivalent: "")
            pinItem.target = self
            pinItem.representedObject = entry.id
            pinItem.isAlternate = true
            pinItem.keyEquivalentModifierMask = .option
            submenu.addItem(pinItem)
            setRecentThumbnail(on: pinItem, for: entry)
        }
        submenu.addItem(.separator())
        let all = NSMenuItem(title: L10n.t("显示全部…", "Show All…"), action: #selector(openHistoryGallery), keyEquivalent: "")
        all.target = self
        submenu.addItem(all)
    }

    private static let recentMenuCount = 6

    /// A small thumbnail beside a recent capture; loaded in the background the first time.
    private func setRecentThumbnail(on menuItem: NSMenuItem, for entry: ScreenshotHistoryItem) {
        func apply(_ image: NSImage?) {
            guard let image, image.size.height > 0 else { return }
            let height: CGFloat = 28
            let width = min(56, max(16, height * image.size.width / image.size.height))
            let sized = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
                image.draw(in: rect)
                return true
            }
            menuItem.image = sized
        }
        if let cached = historyStore.cachedThumbnail(for: entry) {
            apply(cached)
        } else {
            historyStore.loadThumbnail(for: entry) { image in apply(image) }
        }
    }

    @objc private func menuCopyRecent(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let entry = historyStore.items.first(where: { $0.id == id }) else { return }
        copyHistoryItem(entry)
    }

    @objc private func menuPinRecent(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let entry = historyStore.items.first(where: { $0.id == id }) else { return }
        rePinHistoryItem(entry)
    }

    /// While recording, the menu bar shows a red dot and the elapsed time instead of the app icon,
    /// so the recording is visible (and stoppable from the menu) even when its control bar is not.
    private func updateStatusItemForRecording(elapsedSeconds: Int?) {
        guard let item = statusItem, let button = item.button else { return }
        item.isVisible = !configStore.config.hide_menu_bar_icon || elapsedSeconds != nil
        if let seconds = elapsedSeconds {
            item.length = NSStatusItem.variableLength
            button.image = NSImage(
                systemSymbolName: "record.circle.fill",
                accessibilityDescription: L10n.t("正在录屏", "Recording")
            )
            button.contentTintColor = .systemRed
            button.imagePosition = .imageLeading
            button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.title = " " + RecordElapsedTime.string(seconds: seconds, padsMinutes: false)
            button.toolTip = L10n.t("正在录屏，可在此菜单中停止", "Recording — stop it from this menu")
        } else {
            item.length = NSStatusItem.squareLength
            button.image = AppBrandIcon.menuBarIcon()
            button.contentTintColor = nil
            button.imagePosition = .imageOnly
            button.title = ""
            button.toolTip = "myShot"
        }
    }

    private func setupHotkeys() {
        let manager = HotkeyManager { [weak self] action in
            guard let self else { return }
            switch action {
            case .captureArea:
                self.startCapture(initialSelection: nil, delayMs: 0)
            case .captureLastArea:
                self.captureLastArea(delayMs: 0)
            case .captureWindowUnderCursor:
                self.captureWindowUnderCursor()
            case .pinFromClipboard:
                self.pinFromClipboard()
            case .captureDelayed:
                self.startOrCancelDelayedCapture()
            case .captureOCR:
                self.startCapture(initialSelection: nil, delayMs: 0, ocrMode: true)
            case .captureRecord:
                self.toggleOrStartRecording(delayMs: 0)
            case .openHistory:
                self.openHistoryGallery()
            case .scrollCapture:
                self.startCapture(initialSelection: nil, delayMs: 0, scrollMode: true)
            case .frameClipboard:
                self.beautifyClipboardImage()
            case .captureFullScreen:
                self.captureFullScreen(delayMs: 0)
            }
        }
        self.hotkeyManager = manager
        applyHotkeys()

        configStore.onHotkeysChanged = { [weak self] in
            self?.applyHotkeys()
            self?.rebuildMenuBarMenu()
        }
        configStore.onHotkeyRecordingChanged = { [weak self] isRecording in
            guard let self else { return }
            if isRecording {
                self.hotkeyManager?.unregisterAll()
            } else {
                self.applyHotkeys()
            }
        }
    }

    private func applyHotkeys() {
        guard let manager = hotkeyManager else { return }
        configStore.failedHotkeys = manager.registerAll(from: configStore.config.hotkeys)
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
            onOpenHistory: { [weak self] in self?.openHistoryGallery() },
            onShowWelcome: { [weak self] in self?.showWelcome() },
            onRelaunch: { [weak self] in self?.relaunch() }
        )

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 840, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("myShot 设置", "myShot Settings")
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
        // Hosts the Quick Look panel for Space-to-preview in the gallery.
        let win = QuickLookHostWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("myShot 截图历史", "myShot Screenshot History")
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        win.contentView = NSHostingView(rootView: view)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.historyWindow = win
    }

    /// - Returns: the way to note later on that this capture was saved, from its thumbnail.
    @discardableResult
    private func recordToHistoryIfEnabled(
        image: CGImage,
        rawImage: CGImage? = nil,
        annotations: [AnnotationItem] = [],
        scaleFactor: CGFloat,
        actionKind: HistoryActionKind,
        sourceAppName: String? = nil,
        savedFilePath: String? = nil
    ) -> HistoryEntryLink {
        let link = HistoryEntryLink(store: historyStore)
        guard configStore.config.history_enabled else { return link }
        historyStore.record(
            image: image,
            rawImage: rawImage,
            annotations: annotations,
            scaleFactor: scaleFactor,
            actionKind: actionKind,
            sourceAppName: sourceAppName,
            savedFilePath: savedFilePath,
            maxItems: configStore.config.history_max_items,
            completion: { link.recorded($0) }
        )
        return link
    }

    /// The history image, or nil after telling the user its file is gone (deleted or damaged
    /// outside myShot), so a history action never silently does nothing.
    private func loadHistoryImage(_ item: ScreenshotHistoryItem) -> CGImage? {
        let image = historyStore.loadImage(for: item)
        if image == nil { showHistoryImageMissing() }
        return image
    }

    private func showHistoryImageMissing() {
        showFeedback(L10n.t(
            "找不到这张截图的图片文件，可能已被删除",
            "This capture’s image file is missing; it may have been deleted"
        ), isError: true)
    }

    /// Said instead of a confirmation, so a paste of what was copied before is no surprise.
    private func showCopyFailed() {
        showFeedback(L10n.t("没能复制到剪贴板", "Couldn’t copy to the clipboard"), isError: true)
    }

    private func copyHistoryItem(_ item: ScreenshotHistoryItem) {
        guard let cg = loadHistoryImage(item) else { return }
        guard ClipboardService.copyImage(cg, scaleFactor: CGFloat(item.scaleFactor)) else {
            showCopyFailed()
            return
        }
        showFeedback(L10n.t(
            "已从历史记录复制截图（\(item.dimensionText)）",
            "Copied screenshot from history (\(item.dimensionText))"
        ))
    }

    private func rePinHistoryItem(_ item: ScreenshotHistoryItem) {
        guard let cg = loadHistoryImage(item) else { return }
        spawnPin(cgImage: cg, targetDisplayID: nil, pixelsPerPoint: CGFloat(item.scaleFactor))
    }

    private func revealInFinder(_ url: URL) {
        SecurityScopedFolderAccess.shared.withAccess(toFile: url) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    private func openFileInWorkspace(_ url: URL) {
        SecurityScopedFolderAccess.shared.withAccess(toFile: url) {
            _ = NSWorkspace.shared.open(url)
        }
    }

    private func saveOrRevealHistoryItem(_ item: ScreenshotHistoryItem) {
        if let path = item.savedFilePath {
            let fileURL = URL(fileURLWithPath: path)
            let exists = SecurityScopedFolderAccess.shared.withAccess(toFile: fileURL) {
                FileManager.default.fileExists(atPath: path)
            }
            if exists {
                revealInFinder(fileURL)
                return
            }
        }
        guard let cg = loadHistoryImage(item) else { return }
        saveImageToConfiguredFolder(cg, appName: item.sourceAppName, scaleFactor: CGFloat(item.scaleFactor)) { [weak self] url in
            guard let self else { return }
            guard let url else {
                showFeedback(saveFailedMessage(), isError: true)
                return
            }
            self.historyStore.markSaved(id: item.id, path: url.path)
            self.revealInFinder(url)
        }
    }

    /// Every save ends the same way: a confirmation, plus Finder when the user turned that on.
    private func confirmSaved(_ url: URL, message: String) {
        showFeedback(message)
        if configStore.config.reveal_after_save {
            revealInFinder(url)
        }
    }

    /// Names the save folder, which is usually why saving fails (removed drive, no write access).
    /// - Parameters:
    ///   - copiedInstead: whether copying it instead worked; nil when that was not tried.
    ///   - folderURL: the folder that could not be written; the save folder when nil.
    private func saveFailedMessage(copiedInstead: Bool? = nil, folderURL: URL? = nil) -> String {
        let folder = (folderURL ?? URL(fileURLWithPath: configStore.config.save_dir)).lastPathComponent
        switch copiedInstead {
        case true?:
            return L10n.t(
                "无法保存到「\(folder)」，已改为复制到剪贴板",
                "Couldn’t save to “\(folder)”, so it was copied to the clipboard instead"
            )
        case false?:
            return L10n.t(
                "无法保存到「\(folder)」，也没能复制到剪贴板",
                "Couldn’t save to “\(folder)” or copy to the clipboard"
            )
        case nil:
            return L10n.t("无法保存到「\(folder)」", "Couldn’t save to “\(folder)”")
        }
    }

    /// What follows a capture being saved (to the save folder, or with Save As): copy it if asked,
    /// keep it in history, and confirm. A failed save copies the capture instead, since the
    /// overlay is already closed and it would otherwise be lost.
    /// - Parameters:
    ///   - failedFolder: the folder named if the save failed; the save folder when nil.
    ///   - pinAnchor: the area of the screen it was taken from, to pin it there; nil from the editor.
    private func finishSavedCapture(
        _ payload: CaptureExportPayload,
        savedURL url: URL?,
        failedFolder: URL?,
        pinAnchor: (displayID: CGDirectDisplayID, rect: CGRect)?
    ) {
        guard let url else {
            let copied = ClipboardService.copyImage(payload.image, scaleFactor: payload.scaleFactor)
            recordToHistoryIfEnabled(
                image: payload.image,
                rawImage: payload.rawCroppedImage,
                annotations: payload.annotationsLocal,
                scaleFactor: payload.scaleFactor,
                actionKind: .copy,
                sourceAppName: payload.sourceAppName
            )
            showFeedback(saveFailedMessage(copiedInstead: copied, folderURL: failedFolder), isError: true)
            return
        }
        let copyFailed = configStore.config.copy_to_clipboard_after_save
            && !ClipboardService.copyImage(payload.image, scaleFactor: payload.scaleFactor)
        let historyEntry = recordToHistoryIfEnabled(
            image: payload.image,
            rawImage: payload.rawCroppedImage,
            annotations: payload.annotationsLocal,
            scaleFactor: payload.scaleFactor,
            actionKind: .save,
            sourceAppName: payload.sourceAppName,
            savedFilePath: url.path
        )
        showCaptureThumbnail(
            payload.image,
            scaleFactor: payload.scaleFactor,
            message: L10n.t("已保存到 \(url.lastPathComponent)", "Saved to \(url.lastPathComponent)"),
            savedURL: url,
            editable: payload.rawCroppedImage.map { (rawImage: $0, annotations: payload.annotationsLocal) },
            pinAnchor: pinAnchor,
            sourceAppName: payload.sourceAppName,
            historyEntry: historyEntry
        )
        if copyFailed { showCopyFailed() }
        if configStore.config.reveal_after_save {
            revealInFinder(url)
        }
    }

    /// Encodes and writes on a background queue; `completion` runs on the main queue.
    /// - Parameter scaleFactor: pixels per point, written into the file as its resolution.
    private func saveImageToConfiguredFolder(
        _ image: CGImage,
        appName: String?,
        scaleFactor: CGFloat = 1,
        completion: @escaping (URL?) -> Void
    ) {
        let config = configStore.config
        ClipboardService.saveImageInBackground(
            image,
            directory: config.save_dir,
            format: config.default_format,
            filenameTemplate: config.filename_template,
            appName: appName,
            lossyQuality: config.lossy_quality,
            scaleFactor: scaleFactor,
            completion: completion
        )
    }

    private func reEditHistoryItem(_ item: ScreenshotHistoryItem) {
        guard let editable = historyStore.loadEditable(for: item) else {
            showHistoryImageMissing()
            return
        }
        // Without the original (redacted captures keep none) this is the finished image. Scrolling
        // captures and recognized text are stored as they were taken.
        let hasOriginal = item.rawImageFileName.map {
            FileManager.default.fileExists(atPath: historyStore.directoryURL.appendingPathComponent($0).path)
        } ?? false
        openEditor(
            rawImage: editable.image,
            annotations: editable.annotations,
            scaleFactor: CGFloat(item.scaleFactor),
            isFinished: !hasOriginal && item.actionKind != .scroll && item.actionKind != .ocr
        )
        if editable.annotations.count < item.annotations.count {
            showFeedback(L10n.t(
                "找不到未标注的原图，已有的标注不能再单独修改",
                "The original without annotations is missing, so the ones already there can’t be changed"
            ), isError: true)
        }
    }

    /// After a capture is copied or saved: a thumbnail in the corner that can be dragged into
    /// another app, edited again, pinned, or shown in Finder. It replaces the plain confirmation,
    /// so it follows the same setting ("Show a confirmation when done"); with the thumbnail
    /// turned off, the plain confirmation shows instead.
    /// - Parameters:
    ///   - editable: the unannotated image and its annotations, when the capture can be edited again.
    ///   - historyEntry: the capture in history, which learns about a file saved from the thumbnail.
    private func showCaptureThumbnail(
        _ image: CGImage,
        scaleFactor: CGFloat,
        message: String,
        savedURL: URL?,
        editable: (rawImage: CGImage, annotations: [AnnotationItem])?,
        pinAnchor: (displayID: CGDirectDisplayID, rect: CGRect)?,
        sourceAppName: String?,
        historyEntry: HistoryEntryLink
    ) {
        activeThumbnail?.close()
        activeThumbnail = nil
        guard configStore.config.show_action_feedback else { return }
        guard configStore.config.show_capture_thumbnail else {
            showFeedback(message)
            return
        }
        activeToast?.close()
        activeToast = nil
        activeThumbnail = CaptureThumbnailController(
            image: image,
            scaleFactor: scaleFactor,
            message: message,
            savedURL: savedURL,
            onEdit: editable.map { edit -> () -> Void in
                { [weak self] in
                    self?.openEditor(rawImage: edit.rawImage, annotations: edit.annotations, scaleFactor: scaleFactor)
                }
            },
            onPin: { [weak self] in
                self?.spawnPin(
                    cgImage: image,
                    targetDisplayID: pinAnchor?.displayID,
                    anchorRectTopLeft: pinAnchor?.rect,
                    pixelsPerPoint: scaleFactor
                )
            },
            corner: configStore.config.thumbnail_corner,
            visibleDuration: TimeInterval(configStore.config.thumbnail_duration_seconds),
            onRevealOrSave: { [weak self] in
                guard let self else { return }
                if let savedURL {
                    let exists = SecurityScopedFolderAccess.shared.withAccess(toFile: savedURL) {
                        FileManager.default.fileExists(atPath: savedURL.path)
                    }
                    if exists {
                        self.revealInFinder(savedURL)
                        return
                    }
                }
                self.saveImageToConfiguredFolder(image, appName: sourceAppName, scaleFactor: scaleFactor) { [weak self] url in
                    guard let self else { return }
                    guard let url else {
                        self.showFeedback(self.saveFailedMessage(), isError: true)
                        return
                    }
                    historyEntry.saved(to: url.path)
                    self.revealInFinder(url)
                }
            }
        )
    }

    /// A finished recording, like a capture: drag the file out, play it, or show it in Finder.
    /// Follows the same setting as a capture's ("Show a confirmation when done").
    private func showRecordingThumbnail(_ poster: CGImage, url: URL, message: String) {
        activeThumbnail?.close()
        activeThumbnail = nil
        guard configStore.config.show_action_feedback else { return }
        guard configStore.config.show_capture_thumbnail else {
            showFeedback(message)
            return
        }
        activeToast?.close()
        activeToast = nil
        activeThumbnail = CaptureThumbnailController(
            image: poster,
            scaleFactor: 1,
            message: message,
            savedURL: url,
            onEdit: nil,
            onPin: nil,
            onOpen: { [weak self] in self?.openFileInWorkspace(url) },
            onTrim: RecordingTrimWindowController.canTrim(url)
                ? { [weak self] in self?.trimRecording(at: url) }
                : nil,
            corner: configStore.config.thumbnail_corner,
            visibleDuration: TimeInterval(configStore.config.thumbnail_duration_seconds),
            onRevealOrSave: { [weak self] in self?.revealInFinder(url) }
        )
    }

    /// Opens the trimming window for a finished recording; a trimmed recording gets a new thumbnail.
    private func trimRecording(at url: URL) {
        if let open = trimWindows.first(where: { $0.url == url }) {
            open.bringToFront()
            return
        }
        let controller = RecordingTrimWindowController(url: url) { [weak self] outcome in
            guard let self else { return }
            self.trimWindows.removeAll { $0.url == url }
            if self.terminationWaits.contains(.trimming) {
                if !self.trimWindows.contains(where: \.isExporting) { self.finishTerminationWait(.trimming) }
                return
            }
            switch outcome {
            case let .trimmed(trimmedURL, originalInTrash):
                let message = originalInTrash
                    ? L10n.t(
                        "已剪辑 \(trimmedURL.lastPathComponent)，原文件在废纸篓",
                        "Trimmed \(trimmedURL.lastPathComponent); the original is in the Trash"
                    )
                    : L10n.t("已剪辑 \(trimmedURL.lastPathComponent)", "Trimmed \(trimmedURL.lastPathComponent)")
                Task { @MainActor [weak self] in
                    let poster = await RecordingPoster.image(for: trimmedURL)
                    guard let self else { return }
                    if let poster {
                        self.showRecordingThumbnail(poster, url: trimmedURL, message: message)
                    } else {
                        self.showFeedback(message)
                    }
                }
            case .cancelled:
                break
            case let .failed(reason):
                self.showFeedback(reason, isError: true)
            }
        }
        controller.show(cascadedBy: trimWindows.count)
        trimWindows.append(controller)
    }

    /// - Parameter title: the window's title; the file's name for an image opened from a file.
    private func openEditor(rawImage: CGImage, annotations: [AnnotationItem], scaleFactor: CGFloat, title: String? = nil, isFinished: Bool = false) {
        // The previous image makes room for this one, unless that would lose changes made to it.
        let kept = editorWindows.filter(\.hasUnsavedEdits)
        for editor in editorWindows where !kept.contains(where: { $0 === editor }) {
            editor.close()
        }
        historyWindow?.orderOut(nil)
        preferencesWindow?.orderOut(nil)
        let editor = HistoryReEditWindowController(
            rawImage: rawImage,
            annotations: annotations,
            scaleFactor: scaleFactor,
            config: configStore.config,
            title: title,
            isFinished: isFinished,
            onFinish: { [weak self] result in
                self?.handleOverlayResult(result, fromEditor: true)
            },
            onClose: { [weak self] closed in
                self?.editorWindows.removeAll { $0 === closed }
            }
        )
        editor.cascade(by: kept.count)
        editorWindows = kept + [editor]
        if !kept.isEmpty {
            showFeedback(L10n.t(
                "之前那张还有未保存的修改，它的窗口仍然开着",
                "The previous image has unsaved changes, so its window is still open"
            ))
        }
    }

    // MARK: - Menu Actions

    /// The system screenshot sound, loaded the first time it is needed.
    private lazy var captureSound: NSSound? = {
        let systemSound = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        return NSSound(contentsOfFile: systemSound, byReference: true) ?? NSSound(named: "Pop")
    }()

    private func playCaptureSoundIfEnabled() {
        guard configStore.config.play_capture_sound, let sound = captureSound else { return }
        sound.stop()
        sound.play()
    }

    @objc private func menuCaptureArea() {
        startCapture(initialSelection: nil, delayMs: 180)
    }

    @objc private func menuCaptureLastArea() {
        captureLastArea(delayMs: 180)
    }

    /// Opens a capture with the last area already selected, or says why nothing is selected.
    private func captureLastArea(delayMs: Int) {
        guard let area = lastSelection else {
            startCapture(initialSelection: nil, delayMs: delayMs, note: L10n.t(
                "还没有上次区域，请先框选",
                "No last area yet. Select one"
            ))
            return
        }
        // An empty list means the displays could not be read right now, not that they are gone.
        let displays = ScreenCaptureService.activeDisplayBounds()
        guard displays.isEmpty || DisplayLayout.shows(area.rect, onDisplay: area.displayID, current: displays) else {
            startCapture(initialSelection: nil, delayMs: delayMs, note: L10n.t(
                "上次区域所在的显示器已断开或变小，请重新框选",
                "The display with the last area is gone or smaller now. Select again"
            ))
            return
        }
        startCapture(initialSelection: area, delayMs: delayMs)
    }

    @objc private func menuCaptureFullScreen() {
        captureFullScreen(delayMs: 180)
    }

    /// Opens the capture overlay with the whole display under the pointer already selected,
    /// ready to annotate, or to finish at once with Enter, Space, or T.
    private func captureFullScreen(delayMs: Int) {
        guard let screen = ScreenCaptureService.screenUnderCursor() ?? NSScreen.main else { return }
        let displayID = ScreenCaptureService.displayID(for: screen)
        startCapture(
            initialSelection: (displayID: displayID, rect: CGRect(origin: .zero, size: screen.frame.size)),
            delayMs: delayMs
        )
    }

    @objc private func menuCaptureWindowUnderCursor() {
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(180)) {
            self.captureWindowUnderCursor()
        }
    }

    @objc private func menuPinFromClipboard() {
        pinFromClipboard()
    }

    /// Chooses an image file and opens it in the editor, to annotate it and then copy, save, or
    /// pin it (T), as with a capture.
    @objc private func menuOpenImage() {
        // Chosen again while its panel is open or still to come: once is enough.
        if isOpeningImage, modalWindowBlocksCapture() { return }
        if let activity = longCaptureActivity {
            showFeedback(L10n.t(
                "\(activity.zh)结束后再选图片",
                "Choose the image once \(activity.en) ends"
            ), force: true, aboveCapture: true)
        }
        guard !isOpeningImage else { return }
        isOpeningImage = true
        // Waits for a capture to end: the panel would open under its overlay, out of reach.
        presentWhenIdle(retryAfter: 1) { [weak self] in
            guard let self else { return }
            defer { self.isOpeningImage = false }
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false
            panel.allowedContentTypes = [.image]
            panel.prompt = L10n.t("打开", "Open")
            panel.message = L10n.t("选一张图片来标注、复制、保存或贴图", "Choose an image to annotate, copy, save, or pin")
            NSApp.activate(ignoringOtherApps: true)
            guard panel.runModal() == .OK, let url = panel.url else { return }
            self.openImageFile(url)
        }
    }

    private func openImageFile(_ url: URL) {
        guard let loaded = ImageFileLoader.load(url) else {
            showFeedback(L10n.t("无法打开 \(url.lastPathComponent)：不是可读的图片", "Couldn’t open \(url.lastPathComponent): not a readable image"), isError: true)
            return
        }
        openEditor(rawImage: loaded.image, annotations: [], scaleFactor: loaded.pixelsPerPoint, title: url.lastPathComponent)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func menuDelayedCapture() {
        startOrCancelDelayedCapture()
    }

    @objc private func menuScrollCapture() {
        startCapture(initialSelection: nil, delayMs: 80, scrollMode: true)
    }

    @objc private func menuBeautifyClipboard() {
        beautifyClipboardImage()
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
        let dirPath = configStore.config.save_dir
        let url = URL(fileURLWithPath: dirPath, isDirectory: true)
        let opened = SecurityScopedFolderAccess.shared.withAccess(toDirectory: dirPath) {
            // A folder that was deleted (or never written to) is created, as the next save would.
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return NSWorkspace.shared.open(url)
        }
        if !opened {
            showFeedback(L10n.t(
                "无法打开保存文件夹「\(url.lastPathComponent)」",
                "Couldn’t open the save folder “\(url.lastPathComponent)”"
            ), isError: true)
        }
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
        // The welcome window walks through granting it and reopening myShot, which macOS requires.
        showWelcome()
        return false
    }

    /// Records `message` for the Preferences status bar and, unless the user turned confirmations
    /// off, shows it as a short click-through HUD: copy, save and color pick otherwise finish with
    /// no visible sign. Failures are always shown; `force` shows a confirmation regardless.
    /// With `aboveCapture` it is also seen while a capture covers the screen.
    private func showFeedback(_ message: String, isError: Bool = false, force: Bool = false, aboveCapture: Bool = false) {
        guard isError || force || configStore.config.show_action_feedback else { return }
        activeToast?.close()
        activeToast = ToastHUDController(
            message: message,
            symbol: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
            duration: isError || aboveCapture ? 3.0 : 1.6,
            aboveCapture: aboveCapture
        )
    }

    /// A display was unplugged, resized, or rearranged. Captures laid out for the old geometry are
    /// closed instead of being left on the wrong screen or at the wrong size. A recording in progress
    /// is left alone: if its display goes away, the recorder saves it and reports the interruption.
    @objc private func handleScreenParametersChanged(_ notification: Notification) {
        let current = ScreenCaptureService.activeDisplayBounds()
        // An empty list means the display list could not be read right now; do not act on it.
        guard !current.isEmpty else { return }
        func hasChanged(_ displayID: CGDirectDisplayID, _ bounds: CGRect) -> Bool {
            !DisplayLayout.changedDisplays(expected: [displayID: bounds], current: current).isEmpty
        }

        let affectedOverlays = activeOverlays.filter { hasChanged($0.displayID, $0.cgBounds) }
        if !affectedOverlays.isEmpty {
            if affectedOverlays.count == activeOverlays.count || affectedOverlays.contains(where: \.hasSelection) {
                handleOverlayResult(.cancel)
                showFeedback(L10n.t(
                    "显示器布局已变化，已取消截图，请重新截图",
                    "The display layout changed, so the capture was cancelled. Please capture again."
                ), isError: true)
            } else {
                // Nothing selected there: drop only those screens and keep the selection elsewhere.
                for overlay in affectedOverlays {
                    overlay.close()
                }
                activeOverlays.removeAll { overlay in affectedOverlays.contains { $0 === overlay } }
            }
        }

        if let scroll = activeScrollCapture, hasChanged(scroll.displayID, scroll.cgBounds) {
            scroll.cancel()
            showFeedback(L10n.t(
                "显示器布局已变化，已取消长截图，请重新开始",
                "The display layout changed, so the scrolling capture was cancelled. Please start again."
            ), isError: true)
        }

        if let rec = activeRecordSession, !rec.isCurrentlyRecording, hasChanged(rec.displayID, rec.displayBounds) {
            rec.cancel()
            showFeedback(L10n.t(
                "显示器布局已变化，已取消录屏设置，请重新选择区域",
                "The display layout changed, so recording setup was cancelled. Please select the area again."
            ), isError: true)
        }
    }

    /// Whether the open capture may make way: closes one whose annotations or stitched image the user
    /// has agreed to lose, or says on it what would be lost and returns false.
    private func mayDiscardOpenCapture(for reason: DiscardReason) -> Bool {
        if let annotated = activeOverlays.first(where: \.hasAnnotations) {
            guard annotated.confirmsDiscard(reason) else { return false }
            closeAllOverlays()
        }
        if let scroll = activeScrollCapture {
            guard scroll.confirmsDiscard(reason) else { return false }
            scroll.cancel()
        }
        return true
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
        scrollMode: Bool = false,
        beautifyMode: Bool = false,
        note: String? = nil
    ) {
        guard !modalWindowBlocksCapture() else { return }
        guard ensurePermissionOrPrompt() else { return }
        guard mayDiscardOpenCapture(for: .newCapture) else { return }
        // A delayed capture still counting down would otherwise end this one when it reaches 0.
        activeCountdown?.cancel()
        activeCountdown = nil
        closeAllOverlays()
        activeThumbnail?.close()
        activeThumbnail = nil
        activeBeautifySession = beautifyMode
        activeScrollCapture?.cancel()
        activeScrollCapture = nil
        // A recording in progress keeps running: a screenshot taken meanwhile must not end it.
        // Only a recording that is still being set up is dropped.
        if let rec = activeRecordSession, !rec.isCurrentlyRecording {
            rec.cancel()
            activeRecordSession = nil
        }
        preferencesWindow?.orderOut(nil)

        let cursorDisplayID = ScreenCaptureService.screenUnderCursor().map { ScreenCaptureService.displayID(for: $0) }
            ?? CGMainDisplayID()

        isCaptureStarting = true
        captureAttempt += 1
        let attempt = captureAttempt
        let runCapture: () -> Void = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                // Started again meanwhile (the hotkey pressed twice): only the last one opens.
                guard attempt == self.captureAttempt else { return }
                defer {
                    if attempt == self.captureAttempt { self.isCaptureStarting = false }
                }
                let showCursor = self.configStore.config.capture_cursor
                let captures = await ScreenCaptureService.captureAllDisplays(
                    showCursor: showCursor,
                    hidesDesktopIcons: self.configStore.config.hide_desktop_icons
                )
                guard attempt == self.captureAttempt else { return }
                guard !captures.isEmpty else {
                    self.showFeedback(L10n.t("截图失败，请检查屏幕录制权限", "Capture failed — check Screen Recording permission"), isError: true)
                    return
                }

                // An alert or panel opened while the screen was read (none can be open earlier:
                // see the check above) would be covered and unanswerable under the overlays.
                guard !self.modalWindowBlocksCapture() else { return }

                // One of the overlays must get the keys, whatever happened to the displays meanwhile.
                let preferredKeyID = DisplayLayout.keyDisplay(
                    selected: initialSelection?.displayID,
                    pointer: cursorDisplayID,
                    captured: captures.map(\.displayID)
                )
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
                        scrollMode: scrollMode,
                        beautifyMode: beautifyMode,
                        onBeautifyChoice: { [weak self] frame, preset in
                            guard let self else { return }
                            self.configStore.config.beautify_frame_style = frame
                            self.configStore.config.beautify_preset = preset
                        },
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
                if controllers.count > 1 {
                    for controller in controllers {
                        controller.selectionElsewhere = { [weak self, weak controller] in
                            self?.activeOverlays.first { $0 !== controller && $0.hasSelection }
                        }
                    }
                }
                for controller in controllers {
                    controller.show(makeKey: controller.displayID == preferredKeyID)
                }
                NSApp.activate(ignoringOtherApps: true)
                if let note { self.showFeedback(note, isError: true, aboveCapture: true) }
            }
        }

        if delayMs > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delayMs), execute: runCapture)
        } else {
            runCapture()
        }
    }

    /// - Parameter fromEditor: the result comes from the editor window, whose selection is in that
    ///   window's coordinates: it is no area of the screen to capture again or to open a pin over.
    private func handleOverlayResult(_ result: CaptureOverlayResult, fromEditor: Bool = false) {
        closeAllOverlays()
        /// Where on screen the capture was taken, remembered for *Capture Last Area*.
        func rememberArea(of payload: CaptureExportPayload) -> (displayID: CGDirectDisplayID, rect: CGRect)? {
            guard !fromEditor else { return nil }
            let area = (displayID: payload.displayID, rect: payload.selection)
            lastSelection = area
            return area
        }
        switch result {
        case .copy, .pin, .save, .saveAs:
            playCaptureSoundIfEnabled()
        default:
            break
        }
        let wasBeautifySession = activeBeautifySession
        activeBeautifySession = false
        switch result {
        case .cancel:
            break
        case let .copy(payload):
            let area = rememberArea(of: payload)
            // Copy only copies, in a Capture with Frame session too: the frame is already in the
            // image. "Framed clipboard images go to" is for Frame Clipboard Image, which has no
            // Copy or Save of its own.
            let copied = ClipboardService.copyImage(payload.image, scaleFactor: payload.scaleFactor)
            let historyEntry = recordToHistoryIfEnabled(
                image: payload.image,
                rawImage: payload.rawCroppedImage,
                annotations: payload.annotationsLocal,
                scaleFactor: payload.scaleFactor,
                actionKind: wasBeautifySession ? .beautify : .copy,
                sourceAppName: payload.sourceAppName
            )
            showCaptureThumbnail(
                payload.image,
                scaleFactor: payload.scaleFactor,
                message: copied
                    ? L10n.t(
                        "已复制（\(payload.image.width)×\(payload.image.height)）",
                        "Copied (\(payload.image.width)×\(payload.image.height))"
                    )
                    : L10n.t("没有复制", "Not copied"),
                savedURL: nil,
                editable: payload.rawCroppedImage.map { (rawImage: $0, annotations: payload.annotationsLocal) },
                pinAnchor: area,
                sourceAppName: payload.sourceAppName,
                historyEntry: historyEntry
            )
            if !copied { showCopyFailed() }
        case let .pin(payload):
            let area = rememberArea(of: payload)
            spawnPin(
                cgImage: payload.image,
                targetDisplayID: payload.displayID,
                anchorRectTopLeft: area?.rect,
                pixelsPerPoint: payload.scaleFactor
            )
            recordToHistoryIfEnabled(
                image: payload.image,
                rawImage: payload.rawCroppedImage,
                annotations: payload.annotationsLocal,
                scaleFactor: payload.scaleFactor,
                actionKind: .pin,
                sourceAppName: payload.sourceAppName
            )
        case let .save(payload):
            let area = rememberArea(of: payload)
            saveImageToConfiguredFolder(payload.image, appName: payload.sourceAppName, scaleFactor: payload.scaleFactor) { [weak self] url in
                self?.finishSavedCapture(payload, savedURL: url, failedFolder: nil, pinAnchor: area)
            }
        case let .saveAs(payload, url):
            let area = rememberArea(of: payload)
            ClipboardService.writeImageInBackground(
                payload.image,
                to: url,
                fallbackFormat: configStore.config.default_format,
                lossyQuality: configStore.config.lossy_quality,
                scaleFactor: payload.scaleFactor
            ) { [weak self] ok in
                self?.finishSavedCapture(payload, savedURL: ok ? url : nil, failedFolder: url.deletingLastPathComponent(), pinAnchor: area)
            }
        case let .ocr(img, scaleFactor):
            presentOCR(for: img) { [weak self] text in
                self?.recordOCRToHistory(image: img, scaleFactor: scaleFactor, text: text)
            }
        case let .startScrollCapture(sel, displayID, scaleFactor):
            startScrollCapture(selectionTopLeft: sel, displayID: displayID, scaleFactor: scaleFactor)
        case let .startRecord(sel, displayID, scaleFactor):
            if activeRecordSession?.isCurrentlyRecording == true {
                showFeedback(L10n.t("正在录屏，先停止当前录屏", "Already recording — stop it first"), isError: true)
                return
            }
            startRecordSession(selectionTopLeft: sel, displayID: displayID, scaleFactor: scaleFactor)
        case let .copyBarcode(payload):
            guard ClipboardService.copyText(payload) else {
                showCopyFailed()
                return
            }
            showFeedback(L10n.t("已复制二维码 / 条形码内容", "Copied QR / barcode content"))
        case let .openBarcodeURL(url):
            NSWorkspace.shared.open(url)
        }
    }

    /// - Parameter onRecognized: keeps the text in history; nil when the image is there already
    ///   (a pin's image).
    private func presentOCR(for cgImage: CGImage, onRecognized: ((String) -> Void)?) {
        activeOCRWindow?.close()
        activeOCRWindow = OCRResultWindowController(cgImage: cgImage, onRecognized: onRecognized) { [weak self] in
            self?.activeOCRWindow = nil
        }
    }

    /// Recognized text as the note of a history entry: one line, cut to 500 characters; nil when
    /// there is none.
    private static func historyNote(fromRecognized text: String) -> String? {
        let oneLine = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return oneLine.isEmpty ? nil : String(oneLine.prefix(500))
    }

    /// Keeps the image text was read from, with the text as its note so a search finds it.
    private func recordOCRToHistory(image: CGImage, scaleFactor: CGFloat, text: String) {
        guard let note = Self.historyNote(fromRecognized: text), configStore.config.history_enabled else { return }
        historyStore.record(
            image: image,
            scaleFactor: scaleFactor,
            actionKind: .ocr,
            note: note,
            maxItems: configStore.config.history_max_items
        )
    }

    private func startRecordSession(selectionTopLeft: CGRect, displayID: CGDirectDisplayID, scaleFactor: CGFloat) {
        guard let screen = NSScreen.screens.first(where: { ScreenCaptureService.displayID(for: $0) == displayID })
                ?? ScreenCaptureService.screenUnderCursor() else {
            return
        }
        activeRecordSession = RecordSessionController(
            screen: screen,
            displayID: displayID,
            selectionTopLeft: selectionTopLeft,
            scaleFactor: scaleFactor,
            configStore: configStore
        ) { [weak self] outcome in
            guard let self else { return }
            self.activeRecordSession = nil
            self.updateStatusItemForRecording(elapsedSeconds: nil)
            if self.terminationWaits.contains(.recording) {
                self.finishTerminationWait(.recording)
                return
            }
            switch outcome {
            case let .saved(url):
                let message = L10n.t(
                    "录屏已保存：\(url.lastPathComponent)",
                    "Recording saved: \(url.lastPathComponent)"
                )
                if self.configStore.config.reveal_after_save {
                    self.revealInFinder(url)
                }
                guard self.configStore.config.show_action_feedback else { break }
                Task { @MainActor [weak self] in
                    let poster = await RecordingPoster.image(for: url)
                    guard let self else { return }
                    if let poster {
                        self.showRecordingThumbnail(poster, url: url, message: message)
                    } else {
                        self.showFeedback(message)
                    }
                }
            case .cancelled:
                break
            case let .failed(unplayable):
                let message = L10n.t("录屏未能保存", "The recording could not be saved")
                self.showFeedback([message, unplayable?.note].compactMap { $0 }.joined(separator: "\n"), isError: true)
            case let .interrupted(reason, savedURL, unplayable):
                let message: String
                if let url = savedURL {
                    message = L10n.t(
                        "录屏已中断：\(reason.localizedReason)\n已保存录到的部分：\(url.lastPathComponent)",
                        "Recording interrupted: \(reason.localizedReason)\nSaved what was recorded: \(url.lastPathComponent)"
                    )
                } else if let unplayable {
                    message = L10n.t(
                        "录屏已中断：\(reason.localizedReason)",
                        "Recording interrupted: \(reason.localizedReason)"
                    ) + "\n" + unplayable.note
                } else {
                    message = L10n.t(
                        "录屏已中断：\(reason.localizedReason)\n没有可保存的内容",
                        "Recording interrupted: \(reason.localizedReason)\nNothing was recorded to save."
                    )
                }
                // Always shown, even with confirmations turned off: the user did not stop this recording.
                self.showFeedback(message, isError: true)
                if let url = savedURL, self.configStore.config.reveal_after_save {
                    self.revealInFinder(url)
                }
            }
        }
        activeRecordSession?.onElapsedChange = { [weak self] seconds in
            self?.updateStatusItemForRecording(elapsedSeconds: seconds)
        }
    }

    private func startScrollCapture(selectionTopLeft: CGRect, displayID: CGDirectDisplayID, scaleFactor: CGFloat) {
        guard let screen = NSScreen.screens.first(where: { ScreenCaptureService.displayID(for: $0) == displayID })
                ?? ScreenCaptureService.screenUnderCursor() else {
            return
        }
        let cgBounds = CGDisplayBounds(displayID)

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
                break
            case let .copy(img, sf):
                let copied = ClipboardService.copyImage(img, scaleFactor: sf)
                let historyEntry = self.recordToHistoryIfEnabled(image: img, scaleFactor: sf, actionKind: .scroll, sourceAppName: "ScrollCapture")
                self.showCaptureThumbnail(
                    img,
                    scaleFactor: sf,
                    message: copied
                        ? L10n.t(
                            "已复制长截图（\(img.width)×\(img.height)）",
                            "Copied scrolling capture (\(img.width)×\(img.height))"
                        )
                        : L10n.t("没有复制", "Not copied"),
                    savedURL: nil,
                    editable: (rawImage: img, annotations: []),
                    pinAnchor: nil,
                    sourceAppName: "ScrollCapture",
                    historyEntry: historyEntry
                )
                if !copied { self.showCopyFailed() }
            case let .save(img, sf):
                self.saveImageToConfiguredFolder(img, appName: "ScrollCapture", scaleFactor: sf) { [weak self] url in
                    guard let self else { return }
                    guard let url else {
                        // Stitching cannot be repeated, so copy the result rather than lose it.
                        let copied = ClipboardService.copyImage(img, scaleFactor: sf)
                        self.recordToHistoryIfEnabled(image: img, scaleFactor: sf, actionKind: .scroll, sourceAppName: "ScrollCapture")
                        self.showFeedback(self.saveFailedMessage(copiedInstead: copied), isError: true)
                        return
                    }
                    let copyFailed = self.configStore.config.copy_to_clipboard_after_save
                        && !ClipboardService.copyImage(img, scaleFactor: sf)
                    let historyEntry = self.recordToHistoryIfEnabled(image: img, scaleFactor: sf, actionKind: .scroll, sourceAppName: "ScrollCapture", savedFilePath: url.path)
                    self.showCaptureThumbnail(
                        img,
                        scaleFactor: sf,
                        message: L10n.t(
                            "长截图已保存：\(url.lastPathComponent)",
                            "Scrolling capture saved: \(url.lastPathComponent)"
                        ),
                        savedURL: url,
                        editable: (rawImage: img, annotations: []),
                        pinAnchor: nil,
                        sourceAppName: "ScrollCapture",
                        historyEntry: historyEntry
                    )
                    if copyFailed { self.showCopyFailed() }
                    if self.configStore.config.reveal_after_save {
                        self.revealInFinder(url)
                    }
                }
            case let .pin(img, sf):
                self.spawnPin(cgImage: img, targetDisplayID: displayID, anchorRectTopLeft: selectionTopLeft, pixelsPerPoint: sf)
                self.recordToHistoryIfEnabled(image: img, scaleFactor: sf, actionKind: .scroll, sourceAppName: "ScrollCapture")
            case let .ocr(img, sf):
                // Stitching cannot be repeated: the image goes to history even if no text is found.
                let historyEntry = self.recordToHistoryIfEnabled(image: img, scaleFactor: sf, actionKind: .scroll, sourceAppName: "ScrollCapture")
                self.presentOCR(for: img) { text in
                    if let note = Self.historyNote(fromRecognized: text) {
                        historyEntry.recognized(note)
                    }
                }
            }
        }
    }

    private func captureWindowUnderCursor(confirmVisibly: Bool = false) {
        guard !isCapturingWindow else { return }
        guard ensurePermissionOrPrompt() else { return }
        // An open capture covers the screen, so it would be what is captured. It makes room, as for
        // any other capture, unless that would lose annotations.
        if let annotated = activeOverlays.first(where: \.hasAnnotations) {
            annotated.showAnnotationsKeepSelectionWarning()
            return
        }
        let closesOverlays = !activeOverlays.isEmpty
        closeAllOverlays()
        activeBeautifySession = false
        // One still reading the screen must not open over this either.
        captureAttempt += 1
        isCaptureStarting = false
        preferencesWindow?.orderOut(nil)

        isCapturingWindow = true
        let cursor = ScreenCaptureService.currentCursorTopLeft()
        Task { @MainActor in
            defer { self.isCapturingWindow = false }
            if closesOverlays {
                // The overlays leave the screen a moment after they are closed.
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
            let showCursor = self.configStore.config.capture_cursor
            guard let capture = await ScreenCaptureService.captureDisplayUnderCursor(
                showCursor: showCursor,
                hidesDesktopIcons: self.configStore.config.hide_desktop_icons
            ) else {
                self.showFeedback(L10n.t("截取窗口失败", "Failed to capture window"), isError: true)
                return
            }
            let displayBounds = capture.cgBounds
            let localCursor = CGPoint(x: cursor.x - displayBounds.origin.x, y: cursor.y - displayBounds.origin.y)
            // One that fills the screen counts here: skipping it would capture a window hidden behind it.
            let windows = ScreenCaptureService.listVisibleWindows(displayBounds: displayBounds, includesFullScreen: true)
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
            let windowMask = await ScreenCaptureService.windowShapeMask(for: target, scale: geometry.averageScale)
            if let exported = ImageExportEngine.renderExport(
                source: capture.image,
                cropPx: cropPx,
                annotations: [],
                scale: Float(geometry.averageScale),
                config: self.configStore.config,
                isWindowCapture: true,
                windowMask: windowMask
            ) {
                let copied = ClipboardService.copyImage(exported, scaleFactor: capture.scaleFactor)
                self.playCaptureSoundIfEnabled()
                let name = target.title.isEmpty ? target.appName : target.title
                self.recordToHistoryIfEnabled(
                    image: exported,
                    rawImage: capture.image.cropping(to: cropPx),
                    scaleFactor: capture.scaleFactor,
                    actionKind: .window,
                    sourceAppName: target.appName
                )
                guard copied else {
                    self.showCopyFailed()
                    return
                }
                // A URL-triggered capture finishes without any overlay, so it always confirms
                // visibly that the clipboard was replaced, whatever the feedback setting.
                self.showFeedback(L10n.t(
                    "已复制「\(name)」（\(exported.width)×\(exported.height)）",
                    "Copied “\(name)” (\(exported.width)×\(exported.height))"
                ), force: confirmVisibly)
            } else {
                self.showFeedback(L10n.t("截取窗口失败", "Failed to capture window"), isError: true)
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
            let copied = ClipboardService.copyImage(img, scaleFactor: scaleFactor)
            recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName)
            guard copied else {
                showCopyFailed()
                return
            }
            showFeedback(L10n.t(
                "已复制带壳截图（\(img.width)×\(img.height)）",
                "Copied framed capture (\(img.width)×\(img.height))"
            ))
        case .localFile:
            saveImageToConfiguredFolder(img, appName: sourceAppName, scaleFactor: scaleFactor) { [weak self] url in
                guard let self else { return }
                guard let url else {
                    let copied = ClipboardService.copyImage(img, scaleFactor: scaleFactor)
                    recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName)
                    showFeedback(saveFailedMessage(copiedInstead: copied), isError: true)
                    return
                }
                recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName, savedFilePath: url.path)
                confirmSaved(url, message: L10n.t(
                    "带壳截图已保存：\(url.lastPathComponent)",
                    "Framed capture saved: \(url.lastPathComponent)"
                ))
            }
        case .both:
            let copied = ClipboardService.copyImage(img, scaleFactor: scaleFactor)
            saveImageToConfiguredFolder(img, appName: sourceAppName, scaleFactor: scaleFactor) { [weak self] url in
                guard let self else { return }
                guard let url else {
                    recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName)
                    showFeedback(saveFailedMessage(copiedInstead: copied), isError: true)
                    return
                }
                recordToHistoryIfEnabled(image: img, rawImage: rawImage, annotations: annotations, scaleFactor: scaleFactor, actionKind: .beautify, sourceAppName: sourceAppName, savedFilePath: url.path)
                confirmSaved(url, message: copied
                    ? L10n.t(
                        "带壳截图已保存并复制：\(url.lastPathComponent)",
                        "Framed capture saved & copied: \(url.lastPathComponent)"
                    )
                    : L10n.t(
                        "带壳截图已保存：\(url.lastPathComponent)",
                        "Framed capture saved: \(url.lastPathComponent)"
                    ))
                if !copied { showCopyFailed() }
            }
        }
    }

    private func beautifyClipboardImage() {
        guard let clipboard = ClipboardService.readImage() else {
            showFeedback(L10n.t("剪贴板里没有图片", "No image on the clipboard"), isError: true)
            return
        }
        // A capture's own scale: padding and corners would otherwise be half as large around a
        // Retina capture framed on another display.
        let scale = clipboard.captureScale ?? ScreenCaptureService.screenUnderCursor()?.backingScaleFactor ?? 2.0
        guard let framed = ImageExportEngine.applyBeautifyFrame(
            image: clipboard.image,
            scale: scale,
            preset: configStore.config.beautify_preset,
            paddingLogical: CGFloat(configStore.config.beautify_padding_px),
            frameStyle: configStore.config.beautify_frame_style,
            cornerRadiusLogical: CGFloat(max(12, configStore.config.corner_radius_px))
        ) else {
            showFeedback(L10n.t("生成带壳截图失败", "Failed to create framed capture"), isError: true)
            return
        }
        deliverBeautifiedOutput(framed, scaleFactor: scale)
    }

    private func pinFromClipboard() {
        guard let clipboard = ClipboardService.readImage() else {
            showFeedback(L10n.t("剪贴板里没有图片", "No image on the clipboard"), isError: true)
            return
        }
        spawnPin(cgImage: clipboard.image, targetDisplayID: nil, pixelsPerPoint: clipboard.captureScale)
    }

    /// - Parameter pixelsPerPoint: the image's scale when it is known and may differ from the
    ///   display it opens on; otherwise the display's own scale is used.
    private func spawnPin(
        cgImage: CGImage,
        targetDisplayID: CGDirectDisplayID?,
        anchorRectTopLeft: CGRect? = nil,
        pixelsPerPoint: CGFloat? = nil
    ) {
        let controller = PinWindowController(
            cgImage: cgImage,
            targetDisplayID: targetDisplayID,
            anchorRectTopLeft: anchorRectTopLeft,
            pixelsPerPoint: pixelsPerPoint,
            defaultOpacity: configStore.config.pin_default_opacity,
            annotationDefaults: AnnotationDefaults(config: configStore.config),
            hiddenTools: configStore.config.hiddenAnnotationTools,
            barAppearance: configStore.config.floating_bar_appearance,
            onSave: { [weak self] image, scaleFactor in
                self?.saveImageToConfiguredFolder(image, appName: "Pin", scaleFactor: scaleFactor) { [weak self] url in
                    guard let self else { return }
                    guard let url else {
                        // The pin stays open, so nothing is lost; say where saving failed.
                        self.showFeedback(self.saveFailedMessage(), isError: true)
                        return
                    }
                    self.confirmSaved(url, message: L10n.t("已保存到 \(url.lastPathComponent)", "Saved to \(url.lastPathComponent)"))
                }
            },
            onCopied: { [weak self] copied in
                guard copied else {
                    self?.showCopyFailed()
                    return
                }
                self?.showFeedback(L10n.t("已复制贴图", "Copied pin"))
            },
            onRecognizeText: { [weak self] image in
                self?.presentOCR(for: image, onRecognized: nil)
            },
            onEditInEditor: { [weak self] image, annotations, scaleFactor in
                self?.openEditor(rawImage: image, annotations: annotations, scaleFactor: scaleFactor)
            },
            onCloseAll: { [weak self] in
                self?.closeAllPins()
            },
            doubleClickCloses: configStore.config.pin_double_click_closes
        ) { [weak self] closedID in
            guard let self, let closed = self.pins.removeValue(forKey: closedID) else { return }
            // A pin closed by a stray double-click or Esc can be brought back from the menu bar menu.
            self.lastClosedPins = [closed.reopenSnapshot()].compactMap { $0 }
        }
        pins[controller.id] = controller
        showPinHintIfNeeded()
    }

    /// The first pins say where their controls are: most of them are keys or the right-click menu.
    private func showPinHintIfNeeded() {
        let key = "pinHintShownCount"
        let shown = UserDefaults.standard.integer(forKey: key)
        guard shown < 2, configStore.config.show_action_feedback else { return }
        UserDefaults.standard.set(shown + 1, forKey: key)
        activeToast?.close()
        activeToast = ToastHUDController(
            message: L10n.t(
                "贴图：滚轮缩放 · A 标注 · ⌥ 拖出图片 · 右键查看更多 · Esc 关闭",
                "Pin: scroll to zoom · A to annotate · ⌥-drag the image out · right-click for more · Esc closes"
            ),
            symbol: "lightbulb.fill",
            duration: 5
        )
    }

    /// Opens the pin closed last again (all of them after *Close All Pins*), where it was, with
    /// its annotations drawn into the image.
    @objc private func reopenLastClosedPins() {
        let closed = lastClosedPins
        lastClosedPins = []
        for pin in closed {
            spawnPin(
                cgImage: pin.image,
                targetDisplayID: pin.displayID,
                anchorRectTopLeft: pin.rectTopLeft,
                pixelsPerPoint: pin.pixelsPerPoint
            )
        }
    }

    @objc private func closeAllPins() {
        let open = Array(pins.values)
        guard !open.isEmpty else { return }
        pins.removeAll()
        for pin in open {
            pin.close()
        }
        lastClosedPins = open.compactMap { $0.reopenSnapshot() }
    }

    /// The hotkey and the menu item start the countdown, and end it when pressed again.
    private func startOrCancelDelayedCapture() {
        guard let countdown = activeCountdown else {
            startDelayedCapture()
            return
        }
        countdown.cancel()
        activeCountdown = nil
        showFeedback(L10n.t("已取消延时截图", "Delayed capture canceled"))
    }

    private func startDelayedCapture(
        overrideSeconds: Int? = nil,
        beautifyMode: Bool = false,
        ocrMode: Bool = false
    ) {
        guard !modalWindowBlocksCapture() else { return }
        guard ensurePermissionOrPrompt() else { return }
        // Asked now rather than at 0, when the moment to capture would be missed.
        guard mayDiscardOpenCapture(for: .newCapture) else { return }
        preferencesWindow?.orderOut(nil)
        activeCountdown?.cancel()
        // A capture still reading the screen would open during the countdown and be closed at 0.
        captureAttempt += 1
        isCaptureStarting = false

        let secs = max(1, overrideSeconds ?? Int(configStore.config.delay_seconds))
        activeCountdown = CountdownHUDController(
            seconds: secs,
            subtitle: L10n.t("即将截图", "About to capture"),
            hint: CountdownHUDController.cancelHint(
                hotkey: configStore.config.hotkeys.capture_delayed,
                hidesMenuBarIcon: configStore.config.hide_menu_bar_icon
            )
        ) { [weak self] in
            self?.activeCountdown = nil
            self?.startCapture(initialSelection: nil, delayMs: 0, ocrMode: ocrMode, beautifyMode: beautifyMode)
        }
    }

    /// The result of a check asked for from the menu waits, like a background one, until nothing
    /// is being captured: the network takes a moment, and a capture started meanwhile would cover
    /// the alert and get no clicks or keys until it was answered.
    @objc private func menuCheckForUpdates() {
        updateChecker.checkForUpdates(manual: true) { [weak self] status in
            guard let self else { return }
            // During a recording, which can take an hour, the result is said at once. Only an update
            // also gets its alert afterwards, for the buttons in it.
            if let activity = self.longCaptureActivity {
                switch status {
                case .updateAvailable(let info):
                    self.showFeedback(L10n.t(
                        "发现新版本 \(info.tagName)，\(activity.zh)结束后可以下载",
                        "\(info.tagName) is available. You can download it once \(activity.en) ends"
                    ), force: true, aboveCapture: true)
                case .upToDate:
                    self.showFeedback(L10n.t("当前已是最新版本", "You’re up to date"), force: true, aboveCapture: true)
                    return
                case .failed(let message):
                    self.showFeedback(L10n.t("检查更新失败：\(message)", "Update check failed: \(message)"), isError: true, aboveCapture: true)
                    return
                case .idle, .checking:
                    break
                }
            }
            switch status {
            case .updateAvailable(let info):
                self.presentWhenIdle(retryAfter: 1) { [weak self] in
                    self?.presentUpdateAvailableAlert(info)
                }
            case .upToDate(let current):
                self.presentWhenIdle(retryAfter: 1) {
                    let alert = NSAlert()
                    alert.alertStyle = .informational
                    alert.messageText = L10n.t("当前已是最新版本", "You’re Up to Date")
                    alert.informativeText = L10n.t(
                        "当前版本 v\(current)",
                        "Current version: v\(current)"
                    )
                    alert.addButton(withTitle: L10n.t("好", "OK"))
                    NSApp.activate(ignoringOtherApps: true)
                    alert.runModal()
                }
            case .failed(let message):
                self.presentWhenIdle(retryAfter: 1) { [weak self] in
                    let alert = NSAlert()
                    alert.alertStyle = .warning
                    alert.messageText = L10n.t("检查更新失败", "Update Check Failed")
                    alert.informativeText = message
                    alert.addButton(withTitle: L10n.t("前往下载页", "Open Download Page"))
                    alert.addButton(withTitle: L10n.t("关闭", "Close"))
                    NSApp.activate(ignoringOtherApps: true)
                    if alert.runModal() == .alertFirstButtonReturn {
                        self?.updateChecker.openReleasesPage()
                    }
                }
            case .idle, .checking:
                break
            }
        }
    }

    /// Whether a capture, a countdown to one, a recording, or a scrolling capture is under way,
    /// or about to show its overlays. These sit at screen-saver level, above any alert.
    private var isCaptureBusy: Bool {
        isCaptureStarting
            || activeCountdown != nil
            || !activeOverlays.isEmpty
            || activeRecordSession != nil
            || activeScrollCapture != nil
    }

    /// What is being captured, if it can go on for long enough that something waiting for it looks
    /// as if it had been ignored. An open overlay is left out: it is answered in a moment.
    private var longCaptureActivity: (zh: String, en: String)? {
        if activeRecordSession != nil { return ("录屏", "the recording") }
        if activeScrollCapture != nil { return ("长截图", "the scrolling capture") }
        if activeCountdown != nil { return ("延时截图", "the delayed capture") }
        return nil
    }

    /// Runs `present` (which shows a modal alert) once nothing is being captured and no other
    /// modal window is open, checking again every `retryAfter` seconds until then. Waiting
    /// instead of dropping it: a background check is not repeated for a day.
    private func presentWhenIdle(retryAfter: TimeInterval, _ present: @escaping () -> Void) {
        guard !isCaptureBusy, NSApp.modalWindow == nil else {
            DispatchQueue.main.asyncAfter(deadline: .now() + retryAfter) { [weak self] in
                self?.presentWhenIdle(retryAfter: retryAfter, present)
            }
            return
        }
        present()
    }

    /// A capture opened while an app-modal window (an alert, a save or open panel) waits for an
    /// answer would cover that window and get no clicks or keys until it was answered, so the
    /// screen would look frozen. The modal window is brought forward instead, with a beep.
    private func modalWindowBlocksCapture() -> Bool {
        guard let modal = NSApp.modalWindow else { return false }
        NSApp.activate(ignoringOtherApps: true)
        modal.makeKeyAndOrderFront(nil)
        NSSound.beep()
        return true
    }

    private func presentUpdateAvailableAlert(_ info: GitHubReleaseInfo) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.t("发现新版本 \(info.tagName)", "Update Available: \(info.tagName)")
        let current = updateChecker.currentVersionString
        alert.informativeText = L10n.t(
            "当前 v\(current)，最新 \(info.tagName)",
            "Current v\(current), latest \(info.tagName)"
        )
        let notes = ReleaseNotesText.plain(info.releaseNotes)
        if !notes.isEmpty {
            alert.accessoryView = releaseNotesView(notes)
        }
        alert.addButton(withTitle: L10n.t("下载", "Download"))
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

    /// The whole release notes, scrollable, instead of a cut-off preview in the alert's text.
    private func releaseNotesView(_ notes: String) -> NSView {
        let size = NSSize(width: 380, height: 180)
        let scroll = NSScrollView(frame: NSRect(origin: .zero, size: size))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.autohidesScrollers = true
        let textView = NSTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.string = notes
        scroll.documentView = textView
        return scroll
    }
}
