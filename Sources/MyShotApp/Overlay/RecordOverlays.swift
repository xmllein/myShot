import AppKit
// AVCaptureSession is not marked Sendable, but Apple documents starting and stopping it on a
// background queue, which is what the camera picture-in-picture does.
@preconcurrency import AVFoundation
import CoreGraphics
import Foundation

// MARK: - Keystroke Display Formatter

enum KeystrokeFormatter {
    static func format(
        keyCode: UInt16,
        charactersIgnoringModifiers: String?,
        modifiers: NSEvent.ModifierFlags
    ) -> String? {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("⌃") }
        if modifiers.contains(.option) { parts.append("⌥") }
        if modifiers.contains(.shift) { parts.append("⇧") }
        if modifiers.contains(.command) { parts.append("⌘") }

        let keyLabel: String?
        switch keyCode {
        case 36, 76: keyLabel = "↩"
        case 48: keyLabel = "⇥"
        case 49: keyLabel = "Space"
        case 51: keyLabel = "⌫"
        case 53: keyLabel = "⎋"
        case 117: keyLabel = "⌦"
        case 123: keyLabel = "←"
        case 124: keyLabel = "→"
        case 125: keyLabel = "↓"
        case 126: keyLabel = "↑"
        case 122: keyLabel = "F1"
        case 120: keyLabel = "F2"
        case 99: keyLabel = "F3"
        case 118: keyLabel = "F4"
        case 96: keyLabel = "F5"
        case 97: keyLabel = "F6"
        case 98: keyLabel = "F7"
        case 100: keyLabel = "F8"
        case 101: keyLabel = "F9"
        case 109: keyLabel = "F10"
        case 103: keyLabel = "F11"
        case 111: keyLabel = "F12"
        default:
            if let chars = charactersIgnoringModifiers?.trimmingCharacters(in: .controlCharacters), !chars.isEmpty {
                keyLabel = chars.uppercased()
            } else {
                keyLabel = nil
            }
        }

        guard let label = keyLabel, !label.isEmpty else { return nil }
        parts.append(label)
        return parts.joined(separator: " ")
    }
}

// MARK: - Camera Picture-in-Picture Floating Overlay

private final class CameraPiPContentView: NSView {
    private let previewLayer: AVCaptureVideoPreviewLayer
    private let borderLayer = CAShapeLayer()
    var isCircular: Bool = true {
        didSet { updateMaskAndBorder() }
    }
    var onResize: ((CGFloat) -> Void)?

    init(frame: NSRect, session: AVCaptureSession) {
        self.previewLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false

        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = bounds
        previewLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        // Mirror horizontally for natural webcam feel
        previewLayer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        layer?.addSublayer(previewLayer)

        borderLayer.fillColor = NSColor.clear.cgColor
        borderLayer.strokeColor = NSColor.white.withAlphaComponent(0.92).cgColor
        borderLayer.lineWidth = 3.0
        layer?.addSublayer(borderLayer)

        updateMaskAndBorder()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        borderLayer.frame = bounds
        updateMaskAndBorder()
        CATransaction.commit()
    }

    private func updateMaskAndBorder() {
        let radius = isCircular ? min(bounds.width, bounds.height) * 0.5 : 18.0
        let clipPath = CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        let maskLayer = CAShapeLayer()
        maskLayer.path = clipPath
        previewLayer.mask = maskLayer

        let strokeInset = bounds.insetBy(dx: 1.5, dy: 1.5)
        let strokeRadius = max(0, radius - 1.5)
        borderLayer.path = CGPath(roundedRect: strokeInset, cornerWidth: strokeRadius, cornerHeight: strokeRadius, transform: nil)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            isCircular.toggle()
            return
        }
        window?.performDrag(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.scrollingDeltaY
        guard abs(dy) > 0.2 else { return }
        onResize?(dy)
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let shapeTitle = isCircular
            ? L10n.t("切换为圆角矩形", "Switch to Rounded Rectangle")
            : L10n.t("切换为圆形", "Switch to Circle")
        let item = NSMenuItem(title: shapeTitle, action: #selector(toggleShape), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func toggleShape() {
        isCircular.toggle()
    }
}

final class RecordCameraPiPController {
    private let panel: NSPanel
    private let device: AVCaptureDevice
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "io.myshot.camera.pip")
    private var currentDiameter: CGFloat = 152

    var windowID: CGWindowID {
        CGWindowID(panel.windowNumber)
    }

    /// False once the camera was unplugged or, for an iPhone, went out of reach.
    var isCameraConnected: Bool { device.isConnected }

    private init(panel: NSPanel, device: AVCaptureDevice) {
        self.panel = panel
        self.device = device
    }

    static func create(in appKitSelection: NSRect) async throws -> RecordCameraPiPController {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if !granted {
                throw NSError(domain: "myShot", code: 20, userInfo: [
                    NSLocalizedDescriptionKey: L10n.t("需要摄像头权限，请在系统设置中允许 myShot", "Camera access needed — allow myShot in System Settings")
                ])
            }
        } else if status == .denied || status == .restricted {
            throw NSError(domain: "myShot", code: 21, userInfo: [
                NSLocalizedDescriptionKey: L10n.t("摄像头权限已关闭，请在“系统设置 › 隐私与安全性 › 摄像头”中允许 myShot", "Camera access is off. Allow myShot in System Settings › Privacy & Security › Camera")
            ])
        }

        guard let device = AVCaptureDevice.default(for: .video) else {
            throw NSError(domain: "myShot", code: 22, userInfo: [
                NSLocalizedDescriptionKey: L10n.t("没有找到可用的摄像头", "No camera found")
            ])
        }

        let diameter = min(156.0, max(96.0, min(appKitSelection.width, appKitSelection.height) * 0.28))
        let margin: CGFloat = 16
        let origin = NSPoint(
            x: max(appKitSelection.minX + 6, appKitSelection.maxX - diameter - margin),
            y: min(appKitSelection.maxY - diameter - 6, appKitSelection.minY + margin)
        )

        return try await MainActor.run {
            let panel = NSPanel(
                contentRect: NSRect(origin: origin, size: NSSize(width: diameter, height: diameter)),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.sharingType = .readOnly

            let controller = RecordCameraPiPController(panel: panel, device: device)
            controller.currentDiameter = diameter

            let input = try AVCaptureDeviceInput(device: device)
            controller.session.beginConfiguration()
            controller.session.sessionPreset = .medium
            let canUseCamera = controller.session.canAddInput(input)
            if canUseCamera {
                controller.session.addInput(input)
            }
            controller.session.commitConfiguration()
            // Without its input the camera would be an empty circle in the recording.
            guard canUseCamera else {
                throw NSError(domain: "myShot", code: 23, userInfo: [
                    NSLocalizedDescriptionKey: L10n.t("无法使用这个摄像头", "This camera can’t be used")
                ])
            }

            let contentView = CameraPiPContentView(
                frame: NSRect(origin: .zero, size: NSSize(width: diameter, height: diameter)),
                session: controller.session
            )
            contentView.onResize = { [weak controller] dy in
                controller?.adjustSize(deltaY: dy)
            }
            panel.contentView = contentView
            panel.orderFrontRegardless()

            let capSession = controller.session
            controller.sessionQueue.async {
                capSession.startRunning()
            }
            return controller
        }
    }

    private func adjustSize(deltaY: CGFloat) {
        let next = max(96, min(280, currentDiameter + deltaY * 1.6))
        guard abs(next - currentDiameter) > 0.5 else { return }
        currentDiameter = next
        let old = panel.frame
        let newFrame = NSRect(
            x: old.midX - next * 0.5,
            y: old.midY - next * 0.5,
            width: next,
            height: next
        )
        panel.setFrame(newFrame, display: true)
    }

    func close() {
        sessionQueue.async { [session] in
            if session.isRunning {
                session.stopRunning()
            }
        }
        panel.orderOut(nil)
    }
}

// MARK: - Keystroke & Mouse Click Highlight Overlay

private struct ClickRipple {
    let point: CGPoint
    let isRightClick: Bool
    let startTime: CFTimeInterval
    let duration: CFTimeInterval = 0.45
}

private struct KeyBadge {
    let text: String
    let timestamp: CFTimeInterval
}

private final class InputHighlightView: NSView {
    private var ripples: [ClickRipple] = []
    private var activeKeyBadge: KeyBadge?
    private var animationTimer: Timer?

    func addRipple(at point: CGPoint, isRightClick: Bool) {
        ripples.append(ClickRipple(point: point, isRightClick: isRightClick, startTime: CACurrentMediaTime()))
        ensureTimerRunning()
        needsDisplay = true
    }

    func showKeyBadge(_ text: String) {
        activeKeyBadge = KeyBadge(text: text, timestamp: CACurrentMediaTime())
        ensureTimerRunning()
        needsDisplay = true
    }

    private func ensureTimerRunning() {
        guard animationTimer == nil else { return }
        animationTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func tick() {
        let now = CACurrentMediaTime()
        ripples.removeAll { now - $0.startTime >= $0.duration }
        if let badge = activeKeyBadge, now - badge.timestamp >= 1.45 {
            activeKeyBadge = nil
        }
        needsDisplay = true
        if ripples.isEmpty && activeKeyBadge == nil {
            animationTimer?.invalidate()
            animationTimer = nil
        }
    }

    func stop() {
        animationTimer?.invalidate()
        animationTimer = nil
        ripples.removeAll()
        activeKeyBadge = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        let now = CACurrentMediaTime()

        // 1. Expanding click ripples
        for ripple in ripples {
            let progress = max(0.0, min(1.0, (now - ripple.startTime) / ripple.duration))
            let eased = 1.0 - pow(1.0 - progress, 3.0)
            let alpha = CGFloat(1.0 - progress)
            let radius = CGFloat(10.0 + eased * 24.0)
            let baseColor = ripple.isRightClick ? NSColor.systemOrange : NSColor.systemCyan

            let outerRect = CGRect(
                x: ripple.point.x - radius,
                y: ripple.point.y - radius,
                width: radius * 2,
                height: radius * 2
            )
            ctx.setFillColor(baseColor.withAlphaComponent(alpha * 0.22).cgColor)
            ctx.fillEllipse(in: outerRect)
            ctx.setStrokeColor(baseColor.withAlphaComponent(alpha * 0.92).cgColor)
            ctx.setLineWidth(2.5)
            ctx.strokeEllipse(in: outerRect)

            let innerRadius = max(2.0, CGFloat(8.0 * (1.0 - progress * 0.6)))
            let innerRect = CGRect(
                x: ripple.point.x - innerRadius,
                y: ripple.point.y - innerRadius,
                width: innerRadius * 2,
                height: innerRadius * 2
            )
            ctx.setFillColor(NSColor.white.withAlphaComponent(alpha * 0.85).cgColor)
            ctx.fillEllipse(in: innerRect)
        }

        // 2. Keystroke HUD pill at bottom-center of recording area
        if let badge = activeKeyBadge {
            let elapsed = now - badge.timestamp
            let fadeAlpha: CGFloat
            if elapsed < 1.05 {
                fadeAlpha = 1.0
            } else {
                fadeAlpha = CGFloat(max(0.0, 1.0 - (elapsed - 1.05) / 0.40))
            }
            if fadeAlpha > 0.01 {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 20, weight: .semibold),
                    .foregroundColor: NSColor.white.withAlphaComponent(fadeAlpha)
                ]
                let textSize = (badge.text as NSString).size(withAttributes: attrs)
                let pillW = max(56, textSize.width + 32)
                let pillH = textSize.height + 16
                let pillRect = CGRect(
                    x: (bounds.width - pillW) * 0.5,
                    y: 22,
                    width: pillW,
                    height: pillH
                )

                ctx.saveGState()
                let path = CGPath(roundedRect: pillRect, cornerWidth: 12, cornerHeight: 12, transform: nil)
                ctx.setFillColor(NSColor(white: 0.08, alpha: 0.84 * fadeAlpha).cgColor)
                ctx.addPath(path)
                ctx.fillPath()

                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.24 * fadeAlpha).cgColor)
                ctx.setLineWidth(1.2)
                ctx.addPath(path)
                ctx.strokePath()
                ctx.restoreGState()

                let textOrigin = CGPoint(
                    x: pillRect.midX - textSize.width * 0.5,
                    y: pillRect.midY - textSize.height * 0.5
                )
                (badge.text as NSString).draw(at: textOrigin, withAttributes: attrs)
            }
        }
    }
}

final class RecordInputHighlightController {
    private let panel: NSPanel
    private let highlightView: InputHighlightView
    private let selectionAppKitFrame: NSRect
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    var isPaused: Bool = false

    var windowID: CGWindowID {
        CGWindowID(panel.windowNumber)
    }

    static func hasInputMonitoringPermission() -> Bool {
        #if APP_STORE
        return true
        #else
        return CGPreflightListenEventAccess()
        #endif
    }

    @discardableResult
    static func requestInputMonitoringPermission() -> Bool {
        #if APP_STORE
        return true
        #else
        return CGRequestListenEventAccess()
        #endif
    }

    init(selectionAppKitFrame: NSRect) {
        self.selectionAppKitFrame = selectionAppKitFrame
        let view = InputHighlightView(frame: NSRect(origin: .zero, size: selectionAppKitFrame.size))
        self.highlightView = view

        let panel = NSPanel(
            contentRect: selectionAppKitFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.sharingType = .readOnly
        panel.contentView = view
        self.panel = panel
        panel.orderFrontRegardless()

        startMonitors()
    }

    private func startMonitors() {
        let mouseMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mouseMask) { [weak self] event in
            DispatchQueue.main.async {
                self?.handleMouseEvent(event)
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mouseMask) { [weak self] event in
            self?.handleMouseEvent(event)
            return event
        }

        if AppDistribution.supportsGlobalKeystrokeMonitoring {
            globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                DispatchQueue.main.async {
                    self?.handleKeyEvent(event)
                }
            }
            localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handleKeyEvent(event)
                return event
            }
        }
    }

    private func handleMouseEvent(_ event: NSEvent) {
        guard !isPaused else { return }
        let screenPt = NSEvent.mouseLocation
        guard selectionAppKitFrame.contains(screenPt) else { return }
        let localPt = CGPoint(
            x: screenPt.x - selectionAppKitFrame.minX,
            y: screenPt.y - selectionAppKitFrame.minY
        )
        let isRight = (event.type == .rightMouseDown)
        highlightView.addRipple(at: localPt, isRightClick: isRight)
    }

    private func handleKeyEvent(_ event: NSEvent) {
        guard !isPaused else { return }
        if let label = KeystrokeFormatter.format(
            keyCode: event.keyCode,
            charactersIgnoringModifiers: event.charactersIgnoringModifiers,
            modifiers: event.modifierFlags
        ) {
            highlightView.showKeyBadge(label)
        }
    }

    func close() {
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m) }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m) }
        globalMouseMonitor = nil
        localMouseMonitor = nil
        globalKeyMonitor = nil
        localKeyMonitor = nil
        highlightView.stop()
        panel.orderOut(nil)
    }
}
