import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import SwiftUI

enum ScrollCaptureResult {
    case cancel
    case copy(CGImage, CGFloat)
    case save(CGImage, CGFloat)
    case pin(CGImage, CGFloat)
    case ocr(CGImage, CGFloat)
}

final class ScrollCaptureState: ObservableObject {
    @Published var widthPx: Int = 0
    @Published var heightPx: Int = 0
    @Published var frameCount: Int = 0
    @Published var isAutoScrolling: Bool = false
    @Published var needsAccessibilityHint: Bool = false
    /// The stitched image reached its maximum length; scrolling further adds nothing.
    @Published var reachedMaxLength: Bool = false
    /// The page was scrolled further than can be joined; what comes next is not captured.
    @Published var lostTrack: Bool = false
    /// The screen could not be read several times in a row, so nothing is being captured.
    @Published private(set) var cannotRead: Bool = false
    @Published var previewImage: NSImage?
    /// Said for a moment in place of the size: how to throw the stitched image away, or why
    /// there is nothing to finish with.
    @Published private(set) var note: String?

    private var discardConfirmation = DiscardConfirmation()
    private var noteCount = 0
    private var failedReads = 0

    /// Call for every attempt to read the screen. A single one can fail while displays change.
    func noteRead(succeeded: Bool) {
        failedReads = succeeded ? 0 : failedReads + 1
        let failing = failedReads >= 5
        if cannotRead != failing { cannotRead = failing }
    }

    /// Whether anything was stitched yet; the first screenful alone can be captured again.
    var hasStitched: Bool { frameCount > 1 }

    /// True when there is nothing to lose or the user has just asked twice; otherwise says how to
    /// go on and returns false.
    func confirmsDiscard(_ reason: DiscardReason) -> Bool {
        guard hasStitched, !discardConfirmation.confirms(reason) else {
            note = nil
            return true
        }
        show(note: reason.scrollCaptureMessage)
        return false
    }

    /// Copy, Save, … was chosen before the screen could be read even once.
    func showNothingCapturedNote() {
        show(note: L10n.t("还没有截到画面，请稍等", "Nothing captured yet — wait a moment"))
    }

    /// Auto-Scroll ended by itself because the page no longer moves.
    func showScrollingEndedNote() {
        show(note: hasStitched
             ? L10n.t("页面滚不动了，按 Enter 完成", "The page stopped moving — press Enter to finish")
             : L10n.t("页面没有滚动，请选择能滚动的区域", "Nothing scrolled — select an area that scrolls"))
    }

    private func show(note message: String) {
        note = message
        noteCount += 1
        let current = noteCount
        DispatchQueue.main.asyncAfter(deadline: .now() + DiscardConfirmation.interval) { [weak self] in
            guard let self, self.noteCount == current else { return }
            self.note = nil
        }
    }
}

struct ScrollControlBarView: View {
    @ObservedObject var state: ScrollCaptureState
    let onToggleAutoScroll: () -> Void
    let onOpenAccessibility: () -> Void
    let onOCR: () -> Void
    let onPin: () -> Void
    let onSave: () -> Void
    let onCancel: () -> Void
    let onCopy: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            if state.needsAccessibilityHint {
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.fill")
                        .foregroundStyle(.orange)
                    Text(L10n.t("自动滚动需要辅助功能权限，手动滚动不需要", "Auto-Scroll needs Accessibility permission; manual scrolling doesn’t"))
                        .font(.system(size: 11))
                    Button(L10n.t("允许…", "Allow…"), action: onOpenAccessibility)
                        .controlSize(.mini)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(spacing: 8) {
                // Cancel sits at the far end from Copy, as on the capture toolbar, so a slightly
                // missed click on Copy never throws a long capture away.
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .iconHelp(L10n.t("取消 (Esc)", "Cancel (Esc)"))

                Divider().frame(height: 16)

                HStack(spacing: 5) {
                    // The same symbol as Scrolling Capture on the capture toolbar; a red dot would read as recording.
                    Image(systemName: "arrow.up.and.down.square")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Text(L10n.t("长截图", "Scrolling Capture"))
                        .font(.system(size: 12, weight: .semibold))
                    if let note = state.note {
                        Text(note)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.orange)
                    } else if state.cannotRead {
                        Text(L10n.t("读不到屏幕，请检查屏幕录制权限", "Can’t read the screen — check Screen Recording permission"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.orange)
                    } else if state.reachedMaxLength {
                        Text(L10n.t("已达最大长度，按 Enter 完成", "Maximum length reached — press Enter to finish"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.orange)
                    } else if state.lostTrack {
                        Text(L10n.t("接不上了，请滚回刚才的位置再继续", "Lost the place — scroll back to go on"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.orange)
                    } else {
                        Text(state.frameCount <= 1
                             ? (AppDistribution.supportsAutoScrollCapture
                                ? L10n.t("向下滚动页面，或点击自动滚动", "Scroll down, or click Auto-Scroll")
                                : L10n.t("向下滚动页面开始拼接", "Scroll down to stitch"))
                             : L10n.t("\(state.widthPx)×\(state.heightPx) • \(state.frameCount) 帧", "\(state.widthPx)×\(state.heightPx) • \(state.frameCount) frames"))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                if AppDistribution.supportsAutoScrollCapture {
                    Divider().frame(height: 16)

                    Button(action: onToggleAutoScroll) {
                        Label(
                            state.isAutoScrolling ? L10n.t("停止滚动", "Stop Scrolling") : L10n.t("自动滚动", "Auto-Scroll"),
                            systemImage: state.isAutoScrolling ? "pause.fill" : "play.fill"
                        )
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .controlSize(.small)
                    .help(L10n.t("自动向下滚动（也可手动滚动）", "Auto-scroll down (or scroll manually)"))
                }

                Divider().frame(height: 16)

                Button(action: onOCR) {
                    Image(systemName: "text.viewfinder")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .iconHelp(L10n.t("识别文字 (O)", "Recognize Text (O)"))

                Button(action: onPin) {
                    Image(systemName: "pin")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .iconHelp(L10n.t("贴图 (T)", "Pin (T)"))

                Button(action: onSave) {
                    Image(systemName: "square.and.arrow.down")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .iconHelp(L10n.t("保存长截图 (Space)", "Save Scrolling Capture (Space)"))

                Button(action: onCopy) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                        Text(L10n.t("复制", "Copy")).font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(L10n.t("复制长截图 (Enter)", "Copy Scrolling Capture (Enter)"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
        }
    }
}

struct ScrollPreviewStripView: View {
    @ObservedObject var state: ScrollCaptureState

    var body: some View {
        VStack(spacing: 4) {
            Text(L10n.t("拼接预览", "Stitched Preview"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    if let img = state.previewImage {
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 120)
                            .id("bottom_anchor")
                    }
                }
                .onChange(of: state.frameCount) { _ in
                    proxy.scrollTo("bottom_anchor", anchor: .bottom)
                }
            }
        }
        .padding(8)
        .frame(width: 138)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
    }
}

private final class ScrollBorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()
        // Drawn at outer edge (1.5pt inset inside a -5pt expanded frame => 3.5pt strictly outside capture rect)
        let inset = bounds.insetBy(dx: 1.5, dy: 1.5)
        let path = NSBezierPath(rect: inset)
        NSColor.controlAccentColor.setStroke()
        path.lineWidth = 2.0
        path.setLineDash([7, 4], count: 2, phase: 0)
        path.stroke()
    }
}

final class ScrollCaptureController {
    private let screen: NSScreen
    let displayID: CGDirectDisplayID
    /// The display's CoreGraphics bounds when the capture began.
    let cgBounds: CGRect
    private let selectionTopLeft: CGRect
    private let scaleFactor: CGFloat
    private let config: AppConfigModel
    private let onFinish: (ScrollCaptureResult) -> Void

    private let engine = ScrollStitchEngine()
    private let state = ScrollCaptureState()

    private let borderPanel: NSPanel
    private let controlPanel: NSPanel
    private let previewPanel: NSPanel

    private var captureTask: Task<Void, Never>?
    private var autoScrollTimer: Timer?
    private var unchangedTicks: Int = 0
    private var lostTicks: Int = 0
    private let selectionInScreen: NSRect
    private var stateObserver: AnyCancellable?
    private var keyMonitor: Any?

    init(
        screen: NSScreen,
        displayID: CGDirectDisplayID,
        cgBounds: CGRect,
        selectionTopLeft: CGRect,
        scaleFactor: CGFloat,
        config: AppConfigModel,
        onFinish: @escaping (ScrollCaptureResult) -> Void
    ) {
        self.screen = screen
        self.displayID = displayID
        self.cgBounds = cgBounds
        self.selectionTopLeft = selectionTopLeft
        self.scaleFactor = scaleFactor
        self.config = config
        self.onFinish = onFinish

        // Convert top-left display-local rect to AppKit global coordinates (bottom-left origin)
        let sf = screen.frame
        let appKitSel = NSRect(
            x: sf.minX + selectionTopLeft.minX,
            y: sf.maxY - selectionTopLeft.maxY,
            width: selectionTopLeft.width,
            height: selectionTopLeft.height
        )

        self.selectionInScreen = appKitSel

        // 1. Click-through border indicator strictly OUTSIDE the capture region & invisible to ScreenCaptureKit
        let borderRect = appKitSel.insetBy(dx: -5, dy: -5)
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
        bPanel.contentView = ScrollBorderView(frame: NSRect(origin: .zero, size: borderRect.size))
        self.borderPanel = bPanel

        // 2. Right-side live preview strip (always kept inside screen; excluded from ScreenCaptureKit!)
        let prevH = min(max(240, appKitSel.height * 0.7), sf.height - 110)
        let prevW: CGFloat = 144
        let prevX: CGFloat
        if appKitSel.maxX + 12 + prevW <= sf.maxX - 8 {
            prevX = appKitSel.maxX + 12
        } else if appKitSel.minX - 12 - prevW >= sf.minX + 8 {
            prevX = appKitSel.minX - 12 - prevW
        } else {
            prevX = sf.maxX - prevW - 16
        }
        let prevY = max(sf.minY + 72, min(appKitSel.maxY - prevH, sf.maxY - prevH - 24))
        let pPanel = NSPanel(
            contentRect: NSRect(x: prevX, y: prevY, width: prevW, height: prevH),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        pPanel.level = .screenSaver
        pPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        pPanel.isOpaque = false
        pPanel.backgroundColor = .clear
        pPanel.hasShadow = false
        pPanel.sharingType = .none
        pPanel.contentView = NSHostingView(rootView: ScrollPreviewStripView(state: state))
        self.previewPanel = pPanel

        // 3. Bottom frosted control bar (always visible on screen; excluded from ScreenCaptureKit!)
        let cPanel = NSPanel(
            contentRect: NSRect(x: appKitSel.minX, y: max(sf.minY + 16, appKitSel.minY - 56), width: 540, height: 48),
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

        let barView = ScrollControlBarView(
            state: state,
            onToggleAutoScroll: { [weak self] in self?.toggleAutoScroll() },
            onOpenAccessibility: {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            },
            onOCR: { [weak self] in self?.finish(.ocr) },
            onPin: { [weak self] in self?.finish(.pin) },
            onSave: { [weak self] in self?.finish(.save) },
            onCancel: { [weak self] in self?.requestCancel(.closeButton) },
            onCopy: { [weak self] in self?.finish(.copy) }
        )
        let host = NSHostingView(rootView: barView)
        cPanel.setFrame(Self.controlBarFrame(size: host.fittingSize, selection: appKitSel, screen: sf), display: true)
        cPanel.contentView = host

        borderPanel.orderFrontRegardless()
        previewPanel.orderFrontRegardless()
        controlPanel.orderFrontRegardless()

        // The bar's notes and the permission row need more room than the text it opens with.
        stateObserver = state.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.fitControlPanel() }

        installKeyMonitor()
        startCaptureLoop()
    }

    /// Where a control bar of `size` goes: centered below the selection, or at the bottom of the
    /// screen when there is no room below, and never past the screen's edges.
    static func controlBarFrame(size: CGSize, selection: CGRect, screen: CGRect) -> CGRect {
        let x = max(screen.minX + 12, min(selection.midX - size.width * 0.5, screen.maxX - size.width - 12))
        let below = selection.minY - size.height - 10
        let y = below >= screen.minY + 12 ? below : screen.minY + 20
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Makes room for longer text. The width never shrinks back, so the buttons stay put.
    private func fitControlPanel() {
        guard let host = controlPanel.contentView else { return }
        host.layoutSubtreeIfNeeded()
        let fit = host.fittingSize
        let size = CGSize(width: max(fit.width, controlPanel.frame.width), height: fit.height)
        guard size.width > controlPanel.frame.width + 0.5 || abs(size.height - controlPanel.frame.height) > 0.5 else { return }
        controlPanel.setFrame(
            Self.controlBarFrame(size: size, selection: selectionInScreen, screen: screen.frame),
            display: true
        )
    }

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let action = Self.keyAction(
                event.keyCode,
                characters: event.charactersIgnoringModifiers,
                modifiers: event.modifierFlags,
                isTyping: event.window?.firstResponder is NSText
            ) else { return event }
            // Holding the key is not a second press.
            guard !event.isARepeat else { return nil }
            switch action {
            case .cancel: self.requestCancel(.escape)
            case .finish(let kind): self.finish(kind)
            }
            return nil
        }
    }

    enum KeyAction: Equatable {
        case cancel
        case finish(FinishKind)
    }

    /// What a key pressed in myShot does to the capture; nil leaves it to the window it was pressed
    /// in. Text can be typed in another myShot window meanwhile, and keys held with ⌘, ⌥ or ⌃ are
    /// that window's shortcuts.
    static func keyAction(
        _ keyCode: UInt16,
        characters: String?,
        modifiers: NSEvent.ModifierFlags,
        isTyping: Bool
    ) -> KeyAction? {
        guard !isTyping, modifiers.isDisjoint(with: [.command, .option, .control]) else { return nil }
        switch keyCode {
        case 53: return .cancel
        case 36, 76: return .finish(.copy)
        case 49: return .finish(.save)
        default:
            switch characters?.lowercased() ?? "" {
            case "o": return .finish(.ocr)
            case "t": return .finish(.pin)
            default: return nil
            }
        }
    }

    private func startCaptureLoop() {
        captureTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.captureSingleFrame()
                try? await Task.sleep(nanoseconds: 140_000_000) // ~7 fps sampling
            }
        }
    }

    @MainActor
    private func captureSingleFrame() async {
        let capture = await ScreenCaptureService.captureDisplay(
            screen: screen,
            showCursor: false,
            excludingOwnApp: true
        )
        state.noteRead(succeeded: capture != nil)
        guard let cap = capture else { return }
        let sx = CGFloat(cap.image.width) / max(1.0, cap.logicalWidth)
        let sy = CGFloat(cap.image.height) / max(1.0, cap.logicalHeight)
        let cropRect = CGRect(
            x: selectionTopLeft.minX * sx,
            y: selectionTopLeft.minY * sy,
            width: selectionTopLeft.width * sx,
            height: selectionTopLeft.height * sy
        ).intersection(CGRect(x: 0, y: 0, width: cap.image.width, height: cap.image.height))

        guard !cropRect.isNull, let cropped = cap.image.cropping(to: cropRect) else { return }

        let stitched = engine.appendFrame(cropped)
        updateLostTrack()
        if stitched {
            unchangedTicks = 0
            state.widthPx = engine.widthPx
            state.heightPx = engine.totalHeightPx
            state.frameCount = engine.frameCount
            // The strip shows the image about 120 pt wide, so a small copy is enough.
            if let comp = engine.compositeImage(maxWidth: 240) {
                state.previewImage = NSImage(
                    cgImage: comp,
                    size: NSSize(width: CGFloat(comp.width) / scaleFactor, height: CGFloat(comp.height) / scaleFactor)
                )
            }
        } else if engine.isAtHeightLimit {
            if !state.reachedMaxLength {
                state.reachedMaxLength = true
                stopAutoScroll()
            }
        } else if state.isAutoScrolling {
            unchangedTicks += 1
            if unchangedTicks >= 8 {
                stopAutoScroll()
                // Losing the place has its own message, which says how to go on.
                if !engine.lostTrack { state.showScrollingEndedNote() }
            }
        }
    }

    /// Says so once the page stays out of reach; a single frame can be caught mid-animation.
    private func updateLostTrack() {
        lostTicks = engine.lostTrack ? lostTicks + 1 : 0
        let lost = lostTicks >= 3
        guard state.lostTrack != lost else { return }
        state.lostTrack = lost
        if lost { stopAutoScroll() }
    }

    private func toggleAutoScroll() {
        #if APP_STORE
        return
        #else
        if state.isAutoScrolling {
            stopAutoScroll()
            return
        }
        if !AXIsProcessTrusted() {
            state.needsAccessibilityHint = true
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(opts)
            return
        }
        state.needsAccessibilityHint = false
        state.isAutoScrolling = true
        unchangedTicks = 0

        // Move cursor to center of capture region so scroll wheel events hit the scrollable view
        let targetGlobalCG = CGPoint(
            x: cgBounds.minX + selectionTopLeft.midX,
            y: cgBounds.minY + selectionTopLeft.midY
        )
        CGWarpMouseCursorPosition(targetGlobalCG)

        autoScrollTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { _ in
            if let ev = CGEvent(
                scrollWheelEvent2Source: nil,
                units: .pixel,
                wheelCount: 1,
                wheel1: -36,
                wheel2: 0,
                wheel3: 0
            ) {
                ev.post(tap: .cghidEventTap)
            }
        }
        #endif
    }

    private func stopAutoScroll() {
        autoScrollTimer?.invalidate()
        autoScrollTimer = nil
        state.isAutoScrolling = false
    }

    enum FinishKind { case copy, save, pin, ocr }

    private func finish(_ kind: FinishKind) {
        guard let stitched = engine.compositeImage() else {
            // Closing here would look as if the image had been copied or saved.
            state.showNothingCapturedNote()
            return
        }
        teardown()
        switch kind {
        case .copy: onFinish(.copy(stitched, scaleFactor))
        case .save: onFinish(.save(stitched, scaleFactor))
        case .pin: onFinish(.pin(stitched, scaleFactor))
        case .ocr: onFinish(.ocr(stitched, scaleFactor))
        }
    }

    /// Whether the stitched image may be thrown away: a long page cannot be scrolled again as easily
    /// as an area is selected again, so the first request only says how to go on.
    func confirmsDiscard(_ reason: DiscardReason) -> Bool {
        state.confirmsDiscard(reason)
    }

    private func requestCancel(_ reason: DiscardReason) {
        if confirmsDiscard(reason) { cancel() }
    }

    /// Ends the capture without asking.
    func cancel() {
        teardown()
        onFinish(.cancel)
    }

    private func teardown() {
        stopAutoScroll()
        captureTask?.cancel()
        captureTask = nil
        stateObserver = nil
        if let mon = keyMonitor {
            NSEvent.removeMonitor(mon)
            keyMonitor = nil
        }
        borderPanel.orderOut(nil)
        previewPanel.orderOut(nil)
        controlPanel.orderOut(nil)
    }
}
